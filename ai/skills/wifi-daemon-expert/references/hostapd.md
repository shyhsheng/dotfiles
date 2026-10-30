# hostapd Reference

AP-side daemon. Turns a wireless netdev into an access point via nl80211.

## Table of contents

1. [Minimal working configs](#minimal-working-configs)
2. [Config keys that matter](#config-keys-that-matter)
3. [Security modes](#security-modes)
4. [Multi-BSS, VLAN, ACL](#multi-bss-vlan-acl)
5. [hostapd_cli](#hostapd_cli)
6. [Failure modes](#failure-modes)
7. [OpenWrt/QSDK and Yocto specifics](#openwrtqsdk-and-yocto-specifics)

---

## Minimal working configs

### WPA2-PSK, 2.4 GHz, 802.11n

```conf
interface=wlan0
driver=nl80211
ssid=MyAP
country_code=TW
hw_mode=g
channel=6
ieee80211d=1
ieee80211n=1
wmm_enabled=1

auth_algs=1
wpa=2
wpa_key_mgmt=WPA-PSK
wpa_passphrase=SuperSecret123
rsn_pairwise=CCMP
```

### WPA3-SAE only, 5 GHz, 802.11ac

```conf
interface=wlan0
driver=nl80211
ssid=MyAP6
country_code=TW
hw_mode=a
channel=36
ieee80211d=1
ieee80211h=1
ieee80211n=1
ieee80211ac=1
vht_oper_chwidth=1
vht_oper_centr_freq_seg0_idx=42
wmm_enabled=1

auth_algs=1
wpa=2
wpa_key_mgmt=SAE
rsn_pairwise=CCMP
sae_password=SuperSecret123
ieee80211w=2          # PMF required — mandatory for SAE
```

### WPA2/WPA3 transition mode

```conf
wpa=2
wpa_key_mgmt=WPA-PSK WPA-PSK-SHA256 SAE
rsn_pairwise=CCMP
wpa_passphrase=SuperSecret123
sae_password=SuperSecret123
ieee80211w=1          # PMF optional — required for transition mode
sae_require_mfp=1
```

Why `ieee80211w` differs: SAE mandates PMF. Pure-SAE needs `2` (required); transition mode must
accept legacy WPA2 clients that cannot do PMF, so it uses `1` (capable) plus `sae_require_mfp=1`
to still force PMF on the SAE-capable ones.

---

## Config keys that matter

| Key | Notes |
|---|---|
| `interface` | Must be an existing netdev in a mode the driver supports as AP. Check `iw phy` → "Supported interface modes". |
| `driver` | Almost always `nl80211`. `wired`, `none` exist for 802.1X-only setups. |
| `ctrl_interface` | Needed for `hostapd_cli`. Typically `/var/run/hostapd`. Without it, no runtime control at all. |
| `country_code` + `ieee80211d` | Gate channel availability and TX power. A channel rejection is usually this, not the driver. |
| `ieee80211h` | DFS support. Required for DFS channels in ETS regions; startup will pause for CAC (60s, or 600s on weather-radar channels) before beacons appear. Not a hang. |
| `hw_mode` | `g` (2.4 GHz), `a` (5/6 GHz), `b`, `ad`. Mismatch with `channel` is a common config error. |
| `channel=0` | ACS (automatic channel selection). Requires driver ACS support or `acs_num_scans`; fails on drivers without survey data. |
| `ieee80211n/ac/ax/be` | Enable PHY generations. Enabling one the driver doesn't advertise makes hostapd refuse to start. |
| `ht_capab` / `vht_capab` | Must be a **subset** of what the driver advertises. Copying a config between chips is the classic source of "Could not set channel / unsupported capab". |
| `macaddr_acl`, `accept_mac_file`, `deny_mac_file` | MAC filtering. Not security, but useful for testing. |
| `ap_isolate` | Blocks STA-to-STA bridging at the AP. |
| `bridge` | Adds the AP netdev to a bridge. If unset and you expected L2 bridging, clients associate but get no DHCP — a very common "it connects but no internet" cause. |
| `logger_syslog` / `logger_stdout` + `_level` | Control log verbosity persistently (`0`=verbose … `4`=none). |

---

## Security modes

| Mode | `wpa` | `wpa_key_mgmt` | `ieee80211w` | Credential key |
|---|---|---|---|---|
| Open | (omit) | — | 0 | — |
| OWE (enhanced open) | 2 | `OWE` | 2 | — |
| WPA2-PSK | 2 | `WPA-PSK` | 0/1 | `wpa_passphrase` or `wpa_psk` |
| WPA2-Enterprise | 2 | `WPA-EAP` | 0/1 | RADIUS server config |
| WPA3-SAE | 2 | `SAE` | 2 | `sae_password` |
| WPA3-Enterprise | 2 | `WPA-EAP-SHA256` | 2 | RADIUS |
| WPA3-Ent 192-bit | 2 | `WPA-EAP-SUITE-B-192` | 2 | RADIUS, GCMP-256 |

Notes that bite people:
- `wpa=1` is TKIP-era WPA1 and is effectively dead; modern clients (and many drivers) refuse it.
- `wpa_psk` takes a 64-hex-char PMK; `wpa_passphrase` takes 8–63 ASCII. Mixing them up yields
  "Invalid WPA passphrase length".
- `sae_pwe` selects hunting-and-pecking (`0`), hash-to-element/H2E (`1`), or both (`2`). WPA3 on
  6 GHz requires H2E. Older clients may only do hunting-and-pecking — `sae_pwe=2` is the safe
  interop setting when both must work.
- WPA2-Enterprise needs `ieee8021x=1`, `auth_server_addr`, `auth_server_port=1812`,
  `auth_server_shared_secret`, and `own_ip_addr` (NAS-IP used toward RADIUS).

---

## Multi-BSS, VLAN, ACL

Multiple SSIDs on one radio: repeat a `bss=<ifname>` block per extra BSS.

```conf
interface=wlan0
ssid=Main
wpa=2
wpa_key_mgmt=SAE
sae_password=...

bss=wlan0-1
ssid=Guest
wpa=2
wpa_key_mgmt=WPA-PSK
wpa_passphrase=...
ap_isolate=1
```

Constraints: all BSSes share one channel and one PHY config; the count is limited by the driver
(`iw phy` → "valid interface combinations"). Each BSS needs a distinct BSSID — hostapd derives
them from the base MAC unless you set `bssid=`; if the driver's BSSID mask can't cover the derived
addresses, hostapd fails to add the second BSS.

Dynamic VLAN: `dynamic_vlan=1`, `vlan_file=/etc/hostapd.vlan`, `vlan_tagged_interface=eth0`;
the RADIUS server returns tunnel attributes selecting the VLAN per station.

---

## hostapd_cli

Requires `ctrl_interface` in the config.

```bash
hostapd_cli -p /var/run/hostapd -i wlan0 status        # state, channel, BSSID, num_sta
hostapd_cli all_sta                                    # per-station caps, rates, counters
hostapd_cli list_sta
hostapd_cli sta <MAC>
hostapd_cli deauthenticate <MAC> reason=1              # force a client off (great for repro)
hostapd_cli disassociate <MAC>
hostapd_cli reconfigure                                # re-read config without dropping the process
hostapd_cli -a /path/to/action.sh -B                   # run script on AP-STA-CONNECTED/DISCONNECTED
hostapd_cli chan_switch 5 5200 ht                      # CSA to another channel
hostapd_cli get_config
hostapd_cli log_level DEBUG
```

`hostapd_cli` with no command is an interactive shell that also streams unsolicited events —
the fastest way to watch association attempts live.

---

## Failure modes

| Symptom | Likely cause |
|---|---|
| `Could not read interface wlan0 flags: No such device` | Wrong `interface=`, or the netdev was renamed / not yet created. |
| `nl80211: Could not configure driver mode` / `Failed to create interface` | Another process (NM, wpa_supplicant, iwd) owns the interface; or the phy doesn't support AP mode. Stop the other process or `nmcli device set wlan0 managed no`. |
| `Interface initialization failed` right after channel config | Channel not allowed by regdomain, or `hw_mode`/`channel` mismatch, or HT/VHT capab not supported by driver. |
| Starts, beacons, then `AP-DISABLED` | DFS CAC in progress or radar detected; or driver reset. Check `dmesg` and `DFS-CAC-START`/`DFS-RADAR-DETECTED` events. |
| Client sees SSID but auth fails immediately | `auth_algs` mismatch, PMF mismatch (`ieee80211w`), or SAE vs PSK key-mgmt mismatch. |
| 4-way handshake times out at msg 2/4 | Wrong passphrase on the client, or PMF mismatch. |
| 4-way handshake times out at msg 4/4 | Usually driver/firmware key-install problem, or a client that doesn't like the pairwise cipher. Retry with `rsn_pairwise=CCMP` only. |
| Client associates but no IP | No `bridge=`, no DHCP server on that L2, or `ap_isolate` + upstream on the same segment. |
| hostapd exits with "Line N: invalid/unknown item" | Config key not supported by this build. Check `hostapd -v` and the build's `.config`/`defconfig` — many features (SAE, MBO, ACS, 11r) are compile-time. |

---

## OpenWrt/QSDK and Yocto specifics

### OpenWrt / QSDK

- hostapd is packaged as `hostapd`/`wpad` upstream, and as **`qca-hostap`** in QSDK.
- The live config is **generated** at `/var/run/hostapd-phy0.conf` from UCI
  (`/etc/config/wireless`) by netifd (`/lib/netifd/wireless/mac80211.sh`). Editing the generated
  file is thrown away on `wifi reload`. Change UCI instead:
  ```bash
  uci set wireless.@wifi-iface[0].encryption='sae-mixed'
  uci set wireless.@wifi-iface[0].key='SuperSecret123'
  uci commit wireless && wifi reload
  ```
- To expose a hostapd option UCI doesn't map, either add it in `mac80211.sh` / `hostapd.sh`, or use
  `option hostapd_options` where the build supports it.
- Logs go to `logread` (syslog), not journald.

### Yocto / Qualcomm Linux

- Recipe usually `hostapd` from `meta-openembedded/meta-networking`. Customize with a `.bbappend`
  that adds a `SRC_URI` config file plus `do_install:append`.
- Configs typically land in `/etc/hostapd.conf` or `/etc/hostapd/<iface>.conf`; the shipped
  `hostapd.service` may hardcode the path — check `systemctl cat hostapd`.
- Compile-time features live in `hostapd/.config` (the `defconfig`), not in a configure script.
  Enabling SAE/OWE/11r requires `CONFIG_SAE=y`, `CONFIG_OWE=y`, `CONFIG_IEEE80211R_AP=y` in a
  patched/appended defconfig and a rebuild — this is the reason "unknown item 'sae_password'"
  appears on stock embedded images.
