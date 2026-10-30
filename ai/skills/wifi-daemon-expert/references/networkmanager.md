# NetworkManager Reference

NM is a connection **policy and state engine**. It does not implement 802.11 — it drives
wpa_supplicant over D-Bus for authentication and runs its own DHCP client for IP. Remembering that
division of labor is what makes NM bugs tractable.

## Table of contents

1. [Architecture](#architecture)
2. [Connection profiles (keyfile)](#connection-profiles-keyfile)
3. [nmcli recipes](#nmcli-recipes)
4. [Device management and ownership](#device-management-and-ownership)
5. [Hotspot / AP mode](#hotspot--ap-mode)
6. [Logging and debugging](#logging-and-debugging)
7. [Dispatcher scripts](#dispatcher-scripts)
8. [Failure modes](#failure-modes)

---

## Architecture

```
nmcli / GUI ──D-Bus──> NetworkManager ──D-Bus──> wpa_supplicant ──nl80211──> driver
                             │
                             ├─> internal DHCP client (default) or dhclient
                             ├─> resolv.conf / systemd-resolved
                             └─> dispatcher scripts (/etc/NetworkManager/dispatcher.d/)
```

- NM starts `wpa_supplicant -u` (D-Bus mode) on demand, typically via
  `wpa_supplicant.service` or D-Bus activation. That supplicant has **no config file networks** —
  NM pushes network settings over D-Bus per connection. This is why editing
  `/etc/wpa_supplicant.conf` has no effect on an NM-managed machine.
- NM device states: `unmanaged → unavailable → disconnected → prepare → config → need-auth →
  ip-config → ip-check → secondaries → activated`, with `deactivating`/`failed`. `nmcli device
  monitor` and `nmcli monitor` stream these transitions.
- Profiles are **connections**; a device can have many profiles, one active.

---

## Connection profiles (keyfile)

Stored in `/etc/NetworkManager/system-connections/<name>.nmconnection`, mode `0600` (NM refuses
world-readable profiles containing secrets). Format is documented in `man nm-settings-keyfile`.

### WPA2-PSK client, DHCP

```ini
[connection]
id=MyAP
uuid=<generate with uuidgen>
type=wifi
interface-name=wlan0
autoconnect=true
autoconnect-priority=10

[wifi]
mode=infrastructure
ssid=MyAP

[wifi-security]
key-mgmt=wpa-psk
psk=SuperSecret123

[ipv4]
method=auto

[ipv6]
method=auto
```

### WPA3-SAE

```ini
[wifi-security]
key-mgmt=sae
psk=SuperSecret123
pmf=3            # 1=default 2=disable 3=optional... see note
```

`802-11-wireless-security.pmf`: `0` default, `1` disable, `2` optional, `3` required. SAE needs
`2` or `3`. Getting this wrong against a PMF-required AP produces a silent association failure.

### 802.1X EAP-PEAP

```ini
[wifi-security]
key-mgmt=wpa-eap

[802-1x]
eap=peap;
identity=alice@corp.example
password=...
ca-cert=/etc/ssl/certs/corp-ca.pem
phase2-auth=mschapv2
domain-suffix-match=radius.corp.example
```

### Static IP

```ini
[ipv4]
method=manual
addresses=192.168.1.50/24
gateway=192.168.1.1
dns=192.168.1.1;8.8.8.8;
```

After hand-editing a keyfile: `nmcli connection reload` (NM does *not* always inotify-pick it up),
then `nmcli connection up <id>`.

Secret storage: `psk-flags`/`password-flags` control whether the secret lives in the file (`0`),
in an agent (`1`), is not required (`4`), or must always be asked (`2`). On headless/embedded
systems use flag `0` — flag `1` on a machine with no secret agent means the connection hangs
forever in `need-auth`, which is a very confusing failure.

---

## nmcli recipes

```bash
nmcli device status
nmcli device wifi list --rescan yes
nmcli device wifi connect "MyAP" password "SuperSecret123" ifname wlan0
nmcli device wifi connect "MyAP" password "..." hidden yes

nmcli connection show                       # all profiles
nmcli connection show --active
nmcli connection show "MyAP"                # full property dump — the go-to inspection command
nmcli -s connection show "MyAP" | grep psk  # -s reveals secrets

nmcli connection add type wifi ifname wlan0 con-name MyAP ssid MyAP \
  wifi-sec.key-mgmt wpa-psk wifi-sec.psk "SuperSecret123"

nmcli connection modify MyAP ipv4.method manual \
  ipv4.addresses 192.168.1.50/24 ipv4.gateway 192.168.1.1 ipv4.dns 1.1.1.1
nmcli connection modify MyAP connection.autoconnect yes connection.autoconnect-priority 20
nmcli connection modify MyAP 802-11-wireless.powersave 2   # 2=disable powersave

nmcli connection up MyAP / down MyAP
nmcli connection reload
nmcli device disconnect wlan0
nmcli radio wifi off/on

nmcli monitor                # global event stream
nmcli device monitor wlan0   # per-device state transitions
nmcli general logging level TRACE domains WIFI,SUPPLICANT,DEVICE,IP4
```

For scripting, prefer the terse mode — it is stable across versions and safe to parse:

```bash
nmcli -t -f NAME,DEVICE,STATE connection show --active
nmcli -t -f DEVICE,STATE,CONNECTION device status
nmcli -t -f SSID,SIGNAL,SECURITY device wifi list
```

`nmcli -w <sec>` sets the blocking timeout; without it, `nmcli connection up` can return before the
link is really usable, which breaks provisioning scripts.

---

## Device management and ownership

This is the single most common source of "hostapd won't start" on desktop and embedded images.

```bash
nmcli device status                         # look for 'unmanaged'
nmcli device set wlan0 managed no           # runtime only, lost on NM restart
```

Persistent:

```ini
# /etc/NetworkManager/conf.d/99-unmanaged-wlan0.conf
[keyfile]
unmanaged-devices=interface-name:wlan0
```

or by MAC: `unmanaged-devices=mac:aa:bb:cc:dd:ee:ff`, or several separated by `;`.

Also relevant: `[main] plugins=keyfile`, and `[device] wifi.scan-rand-mac-address=no`
(MAC randomization breaks MAC-based ACLs and some DHCP reservations — a frequent
"why does my device get a new IP every boot" cause).

If NM must coexist with a manually-run wpa_supplicant, set
`/etc/NetworkManager/conf.d/*.conf` → `[main] ... ` unmanaged rules for that interface. Two
supplicants on one netdev never works; one will silently lose.

---

## Hotspot / AP mode

```bash
nmcli device wifi hotspot ifname wlan0 con-name Hotspot ssid MyHotspot \
  band bg channel 6 password "SuperSecret123"
```

NM's hotspot uses wpa_supplicant's AP mode (not hostapd) plus its internal `shared` IPv4 method
(dnsmasq for DHCP/DNS + nftables/iptables NAT). Limits: no multi-BSS, limited WPA3 support
depending on version, and `ipv4.method=shared` requires NM's dnsmasq to be present. For anything
production-grade on embedded, run hostapd directly and mark the interface unmanaged.

Profile equivalent:

```ini
[wifi]
mode=ap
ssid=MyHotspot
band=bg
channel=6

[wifi-security]
key-mgmt=wpa-psk
psk=SuperSecret123

[ipv4]
method=shared
```

---

## Logging and debugging

```bash
# Raise log level at runtime (no restart)
nmcli general logging level TRACE domains WIFI,WIFI_SCAN,SUPPLICANT,DEVICE,IP4,DHCP4

journalctl -u NetworkManager -f
journalctl -u NetworkManager --since "10 min ago" -o short-precise
journalctl -u wpa_supplicant -f           # the other half of the story

nmcli general logging                     # show current level/domains
```

Persistent level: `/etc/NetworkManager/conf.d/logging.conf` →
```ini
[logging]
level=DEBUG
domains=WIFI,SUPPLICANT,DEVICE
```

**Read both journals together.** NM logs the policy decision ("activating connection MyAP"), the
supplicant logs the 802.11 reality ("4-Way Handshake failed"). Either alone is half a picture; see
`log-analysis.md` for correlation technique.

---

## Dispatcher scripts

`/etc/NetworkManager/dispatcher.d/<NN>-name`, executable, root-owned, **not** world-writable (NM
silently skips scripts with wrong permissions — check this first when a dispatcher "doesn't run").

Called as `script <interface> <action>` where action ∈ `up`, `down`, `pre-up`, `pre-down`,
`vpn-up`, `dhcp4-change`, `connectivity-change`, `hostname`. Environment carries
`CONNECTION_ID`, `CONNECTION_UUID`, `DEVICE_IFACE`, `IP4_ADDRESS_0`, etc.

```bash
#!/bin/sh
IFACE="$1"; ACTION="$2"
[ "$IFACE" = wlan0 ] || exit 0
case "$ACTION" in
  up)   logger -t wifi-hook "wlan0 up on $CONNECTION_ID ip=$IP4_ADDRESS_0" ;;
  down) logger -t wifi-hook "wlan0 down" ;;
esac
```

`pre-up`/`pre-down` block activation until the script returns — keep them fast or the connection
times out.

---

## Failure modes

| Symptom | Cause |
|---|---|
| Device shows `unmanaged` | An `unmanaged-devices` rule, or `NM_CONTROLLED=no`, or the device is owned by another daemon. Expected when you deliberately run hostapd. |
| Device stuck `unavailable` | rfkill soft/hard block, interface down, or driver not ready. `rfkill list`, `ip link`. |
| Stuck in `need-auth` / repeatedly prompting | Wrong secret, or `psk-flags=1` with no secret agent (headless). Set flags to 0 and store the secret in the profile. |
| `activating` → `failed` after ~30–60 s | Usually the supplicant side failed; read `journalctl -u wpa_supplicant`. Often WRONG_KEY, PMF mismatch, or assoc reject. |
| Connects then drops every few minutes | Powersave (`802-11-wireless.powersave 2` to disable), MAC randomization + DHCP reservation mismatch, or AP-side idle timeout. |
| Hand-edited keyfile ignored | Wrong permissions (must be 0600) or no `nmcli connection reload`. NM also refuses profiles with an invalid/missing `uuid`. |
| Two profiles fight for the interface | Both `autoconnect=true` for the same SSID/device; set distinct `autoconnect-priority` or disable one. |
| `nmcli` works but boot-time connection fails | `NetworkManager-wait-online.service` ordering, or the profile binds to a MAC that changed. Prefer `interface-name=` over `mac-address=` on embedded. |
| No internet but IP assigned | DNS: check `resolvectl status`, `ipv4.ignore-auto-dns`, and whether another connection has a better default route metric (`ipv4.route-metric`). |
| NM keeps overwriting `/etc/resolv.conf` | `[main] dns=none` plus your own file, or switch to `dns=systemd-resolved`. |
