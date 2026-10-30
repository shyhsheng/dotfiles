# Coding, Automation, and Patching

Programming against these daemons, and modifying their C sources.

## Table of contents

1. [Choosing an interface: ctrl socket vs D-Bus](#choosing-an-interface-ctrl-socket-vs-d-bus)
2. [wpa_ctrl — the C API](#wpa_ctrl--the-c-api)
3. [Control-socket automation from shell](#control-socket-automation-from-shell)
4. [Python: wpa_supplicant over D-Bus](#python-wpa_supplicant-over-d-bus)
5. [Python: NetworkManager over D-Bus](#python-networkmanager-over-d-bus)
6. [Building hostapd / wpa_supplicant from source](#building-hostapd--wpa_supplicant-from-source)
7. [Writing patches](#writing-patches)
8. [Yocto integration](#yocto-integration)
9. [OpenWrt / QSDK integration](#openwrt--qsdk-integration)

---

## Choosing an interface: ctrl socket vs D-Bus

| | UNIX ctrl socket (`wpa_ctrl`) | D-Bus |
|---|---|---|
| Availability | Always (if `ctrl_interface` set) | Needs `-u` and `CONFIG_CTRL_IFACE_DBUS_NEW=y` |
| Footprint | Tiny, no dependencies | Requires a D-Bus daemon |
| Typing | Text commands + text events | Introspectable objects, typed properties, signals |
| Best for | Embedded C, shell scripts, minimal rootfs | Desktop, anything already using NM/GLib |

On embedded Yocto/OpenWrt, prefer the ctrl socket — it works when D-Bus isn't in the image. If NM
is present, talk to **NM**, not to the supplicant directly; poking the supplicant behind NM's back
causes state divergence and NM will reassert its own configuration.

---

## wpa_ctrl — the C API

`wpa_ctrl.c/h` ships in the wpa_supplicant source (`src/common/wpa_ctrl.h`) and is the same API for
hostapd. Two connections is the standard pattern: one for commands, one attached for events —
mixing them means unsolicited events corrupt your command replies.

```c
#include <stdio.h>
#include <string.h>
#include "wpa_ctrl.h"

int main(void) {
    struct wpa_ctrl *cmd = wpa_ctrl_open("/run/wpa_supplicant/wlan0");
    struct wpa_ctrl *ev  = wpa_ctrl_open("/run/wpa_supplicant/wlan0");
    if (!cmd || !ev) return 1;

    if (wpa_ctrl_attach(ev) != 0) return 1;   /* subscribe to unsolicited events */

    char buf[4096];
    size_t len = sizeof(buf) - 1;
    if (wpa_ctrl_request(cmd, "STATUS", 6, buf, &len, NULL) == 0) {
        buf[len] = '\0';
        printf("%s", buf);                    /* key=value lines */
    }

    while (wpa_ctrl_pending(ev) >= 0) {
        if (wpa_ctrl_pending(ev) > 0) {
            len = sizeof(buf) - 1;
            if (wpa_ctrl_recv(ev, buf, &len) == 0) {
                buf[len] = '\0';
                /* e.g. "<3>CTRL-EVENT-CONNECTED - Connection to aa:bb:.. completed" */
                if (strstr(buf, WPA_EVENT_CONNECTED)) puts("link up");
                if (strstr(buf, WPA_EVENT_DISCONNECTED)) puts("link down");
            }
        }
        /* integrate wpa_ctrl_get_fd(ev) into your poll/select loop instead of spinning */
    }

    wpa_ctrl_detach(ev);
    wpa_ctrl_close(ev);
    wpa_ctrl_close(cmd);
    return 0;
}
```

Build: `cc app.c wpa_ctrl.c os_unix.c -o app -I<wpa_supplicant_src>/src/common -I<src>/src/utils`
(hostapd's copy works identically; define `CONFIG_CTRL_IFACE_UNIX`).

Practical notes:
- `wpa_ctrl_request` replies are plain text: `OK\n`, `FAIL\n`, or a payload. Check for `FAIL` —
  the return value only covers transport errors.
- Event lines are prefixed with a priority in angle brackets (`<3>`). Strip it before matching.
- Use `wpa_ctrl_get_fd()` with `poll()`; busy-waiting on `wpa_ctrl_pending()` burns CPU on
  battery-powered devices.
- The client socket is created in `/tmp` by default — on a read-only rootfs set
  `CONFIG_CTRL_IFACE_CLIENT_DIR`.

---

## Control-socket automation from shell

`wpa_cli`/`hostapd_cli` action scripts are the low-effort way to react to events:

```bash
# wpa_cli -i wlan0 -a /etc/wpa_action.sh -B
#!/bin/sh
IFACE="$1"; EVENT="$2"
case "$EVENT" in
  CONNECTED)    udhcpc -i "$IFACE" ;;
  DISCONNECTED) ip addr flush dev "$IFACE" ;;
esac
```

```bash
# hostapd_cli -i wlan0 -a /etc/ap_action.sh -B
#!/bin/sh
case "$2" in
  AP-STA-CONNECTED)    logger -t ap "join $3" ;;
  AP-STA-DISCONNECTED) logger -t ap "leave $3" ;;
esac
```

Robustness rules for provisioning scripts: always pass `-i <iface>`, never parse human-readable
output when a terse form exists (`nmcli -t -f ...`), and poll `wpa_cli status | grep wpa_state` with
a timeout rather than `sleep`-ing a fixed amount — connect time varies by an order of magnitude
between scan-cached and cold connects.

---

## Python: wpa_supplicant over D-Bus

Requires the supplicant to run with `-u`. Interface names: `fi.w1.wpa_supplicant1`.

```python
import dbus

bus = dbus.SystemBus()
root = bus.get_object("fi.w1.wpa_supplicant1", "/fi/w1/wpa_supplicant1")
wpas = dbus.Interface(root, "fi.w1.wpa_supplicant1")

path = wpas.GetInterface("wlan0")          # or CreateInterface({...})
iface_obj = bus.get_object("fi.w1.wpa_supplicant1", path)
iface = dbus.Interface(iface_obj, "fi.w1.wpa_supplicant1.Interface")
props = dbus.Interface(iface_obj, dbus.PROPERTIES_IFACE)

print(props.Get("fi.w1.wpa_supplicant1.Interface", "State"))

net = iface.AddNetwork({
    "ssid": "MyAP",
    "psk": "SuperSecret123",
    "key_mgmt": "WPA-PSK",
})
iface.SelectNetwork(net)

# events
iface_obj.connect_to_signal("PropertiesChanged", lambda p: print(dict(p)))
```

Signals worth subscribing to: `PropertiesChanged` (carries `State`), `ScanDone`, `BSSAdded`,
`NetworkSelected`. Run a GLib main loop (`dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)`)
or signals never fire — a classic silent-failure in scripts.

---

## Python: NetworkManager over D-Bus

Prefer this over raw D-Bus dicts if GObject introspection is available:

```python
import gi
gi.require_version("NM", "1.0")
from gi.repository import NM, GLib

client = NM.Client.new(None)
for dev in client.get_devices():
    print(dev.get_iface(), dev.get_device_type(), dev.get_state())

for conn in client.get_connections():
    s = conn.get_setting_wireless()
    if s:
        print(conn.get_id(), NM.utils_ssid_to_utf8(s.get_ssid().get_data()))
```

Creating a Wi-Fi profile:

```python
conn = NM.SimpleConnection.new()
s_con = NM.SettingConnection.new()
s_con.set_property(NM.SETTING_CONNECTION_ID, "MyAP")
s_con.set_property(NM.SETTING_CONNECTION_TYPE, "802-11-wireless")
s_con.set_property(NM.SETTING_CONNECTION_INTERFACE_NAME, "wlan0")

s_wifi = NM.SettingWireless.new()
s_wifi.set_property(NM.SETTING_WIRELESS_SSID, GLib.Bytes.new(b"MyAP"))
s_wifi.set_property(NM.SETTING_WIRELESS_MODE, "infrastructure")

s_sec = NM.SettingWirelessSecurity.new()
s_sec.set_property(NM.SETTING_WIRELESS_SECURITY_KEY_MGMT, "wpa-psk")
s_sec.set_property(NM.SETTING_WIRELESS_SECURITY_PSK, "SuperSecret123")

for s in (s_con, s_wifi, s_sec, NM.SettingIP4Config.new()):
    conn.add_setting(s)
conn.get_setting_ip4_config().set_property(NM.SETTING_IP_CONFIG_METHOD, "auto")

client.add_connection_async(conn, True, None, lambda c, r, d: print(c.add_connection_finish(r)), None)
GLib.MainLoop().run()
```

If introspection isn't available (minimal image), fall back to
`org.freedesktop.NetworkManager` raw D-Bus with `AddConnection`/`ActivateConnection`, or just shell
out to `nmcli -t`. For one-shot provisioning, `nmcli` is usually the right engineering tradeoff.

---

## Building hostapd / wpa_supplicant from source

Both live in one tree (`git://w1.fi/hostap.git`). There is **no autotools/cmake** — features are
selected in a `.config` file copied from `defconfig`.

```bash
git clone git://w1.fi/hostap.git && cd hostap/hostapd
cp defconfig .config
# enable what you need, e.g.:
#   CONFIG_DRIVER_NL80211=y
#   CONFIG_SAE=y
#   CONFIG_OWE=y
#   CONFIG_IEEE80211R_AP=y
#   CONFIG_ACS=y
#   CONFIG_WPS=y
make -j"$(nproc)"

# cross-compile
make CC="${CROSS_COMPILE}gcc" CFLAGS="--sysroot=$SDKTARGETSYSROOT" \
     LIBS="--sysroot=$SDKTARGETSYSROOT" -j"$(nproc)"
```

Dependencies: libnl-3 (`libnl-3.0`, `libnl-genl-3.0`) and OpenSSL (or wolfSSL/mbedTLS with the
corresponding `CONFIG_TLS=`). `CONFIG_LIBNL32=y` is needed for libnl 3.2+.

The key insight for support work: **"unknown configuration item" almost always means the feature
wasn't compiled in**, not that the user typed it wrong. Verify with
`strings $(which hostapd) | grep -i sae` or by checking the build's `.config`, before debugging the
config file further.

---

## Writing patches

Upstream style (`hostap` follows the Linux kernel conventions closely):

- Patches via `git format-patch`, `Signed-off-by:` required, subject prefixed by area:
  `hostapd: ...`, `wpa_supplicant: ...`, `nl80211: ...`, `SAE: ...`.
- Code style: Linux kernel style, tabs, 80 columns, `os_malloc`/`os_free`/`os_memcpy` instead of
  libc directly (the OS abstraction layer in `src/utils/os.h` exists for non-POSIX ports — using
  libc directly will be rejected and breaks some targets).
- Logging: `wpa_printf(MSG_DEBUG, "...")`, `wpa_msg(ctx, MSG_INFO, ...)` for ctrl-iface-visible
  events, `wpa_hexdump()` / `wpa_hexdump_key()` (the `_key` variant is suppressed unless `-K`).
- New config options: add parsing in `hostapd/config_file.c` (or
  `wpa_supplicant/config.c` + the `ssid_fields` table) **and** the struct field in
  `src/ap/ap_config.h` / `wpa_supplicant/config_ssid.h`, **and** document in
  `hostapd/hostapd.conf` / `wpa_supplicant/wpa_supplicant.conf`. Missing the parser table entry is
  why a new option silently does nothing.
- New ctrl-iface commands: `hostapd/ctrl_iface.c` / `wpa_supplicant/ctrl_iface.c`, plus the
  `*_cli.c` completion table if you want tab-completion.

Where things live:

| Path | Contents |
|---|---|
| `src/ap/` | AP-side state machines: `ieee802_11.c` (mgmt frames), `wpa_auth.c` (4-way, authenticator), `sta_info.c`, `hostapd.c` |
| `wpa_supplicant/` | STA logic: `wpa_supplicant.c`, `sme.c` (auth/assoc), `events.c`, `scan.c`, `bss.c` |
| `src/rsn_supp/` | Supplicant-side key management (`wpa.c` = 4-way handshake) |
| `src/common/` | Shared: `ieee802_11_defs.h` (**status/reason code enums**), `sae.c`, `wpa_ctrl.c` |
| `src/drivers/` | `driver_nl80211*.c` — the nl80211 glue |
| `src/eap_peer/`, `src/eap_server/` | EAP methods |

When adding debug to chase a bug, `src/rsn_supp/wpa.c` (STA 4-way) and `src/ap/wpa_auth.c`
(AP 4-way) are the highest-yield places; `src/drivers/driver_nl80211.c` is where to look when the
question is "what did we actually ask the kernel to do".

---

## Yocto integration

```
recipes-connectivity/hostapd/hostapd_%.bbappend
├── FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
├── SRC_URI += "file://hostapd.conf file://0001-my-fix.patch"
└── do_install:append() { install -m 600 ${WORKDIR}/hostapd.conf ${D}${sysconfdir}/hostapd.conf; }
```

```bitbake
# enabling a compile-time feature
SRC_URI += "file://0002-defconfig-enable-sae.patch"
# or, if the recipe ships defconfig as a file:
do_configure:append() {
    echo "CONFIG_SAE=y" >> ${B}/.config
    echo "CONFIG_OWE=y" >> ${B}/.config
}
```

Gotchas specific to this stack:
- `hostapd.service`/`wpa_supplicant@.service` paths differ between recipes; always
  `systemctl cat` before assuming a config path.
- Configs with secrets must be mode 0600 and owned by root, or wpa_supplicant/NM may refuse them.
- If NetworkManager is also in the image, the hostapd interface must be marked unmanaged —
  ship a `/etc/NetworkManager/conf.d/` snippet from the same recipe, otherwise the AP works on the
  dev board and fails on the production image.
- `PACKAGECONFIG` may gate openssl vs wolfssl; a TLS backend switch changes which EAP methods work.

## OpenWrt / QSDK integration

- Package sources: `package/network/services/hostapd/` upstream; `qca/feeds/qca/net/qca-hostap/`
  in QSDK. Patches go in `patches/` and are applied by quilt in build order.
  ```bash
  make package/qca-hostap/{clean,prepare} V=s QUILT=1
  cd build_dir/target-*/qca-hostap*/hostapd-*/
  quilt new 900-my-fix.patch && quilt add src/ap/hostapd.c
  # edit, then
  quilt refresh
  make package/qca-hostap/update V=s
  make package/qca-hostap/compile V=s
  ```
- Runtime configs are generated from UCI by netifd — see `hostapd.md` § OpenWrt. If a new hostapd
  option must be settable from UCI, extend `/lib/netifd/wireless/mac80211.sh` and
  `/lib/netifd/hostapd.sh` in the `hostapd-common` package.
- Feature flags come from the package's `Makefile` (`CONFIG_PACKAGE_hostapd_*`) and the generated
  `.config`, not from the source `defconfig` — editing the latter in the build dir gets overwritten.
