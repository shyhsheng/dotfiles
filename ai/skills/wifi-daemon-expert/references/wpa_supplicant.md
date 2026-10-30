# wpa_supplicant Reference

STA-side daemon. Performs scanning, BSS selection, authentication, key management, and roaming.

## Table of contents

1. [Running it](#running-it)
2. [Config file structure](#config-file-structure)
3. [Network block recipes](#network-block-recipes)
4. [BSS selection and roaming](#bss-selection-and-roaming)
5. [wpa_cli](#wpa_cli)
6. [State machine](#state-machine)
7. [Failure modes](#failure-modes)
8. [P2P, AP mode, mesh](#p2p-ap-mode-mesh)

---

## Running it

```bash
# Foreground, full debug — the default move when anything is wrong
wpa_supplicant -dd -i wlan0 -c /etc/wpa_supplicant/wpa_supplicant-wlan0.conf -D nl80211

# Background with a pid file
wpa_supplicant -B -i wlan0 -c /etc/wpa_supplicant.conf -P /run/wpa_supplicant-wlan0.pid

# D-Bus mode (what NetworkManager starts — no -i, interfaces added over D-Bus)
wpa_supplicant -u -s -O /run/wpa_supplicant

# Multiple interfaces in one process
wpa_supplicant -i wlan0 -c a.conf -N -i wlan1 -c b.conf
```

Useful flags: `-d`/`-dd` verbosity, `-t` timestamps, `-f <file>` log to file, `-K` include keys in
debug output (**never** ask a user to share a `-K` log — it contains the PTK/PMK), `-s` syslog,
`-u` D-Bus, `-O <dir>` override ctrl_interface dir.

`-D nl80211` is right for virtually every modern driver. `wext` only for ancient out-of-tree ones.

---

## Config file structure

```conf
ctrl_interface=DIR=/run/wpa_supplicant GROUP=netdev
update_config=1          # allow wpa_cli save_config to rewrite this file
country=TW
p2p_disabled=1

# global tuning
ap_scan=1                # 1 = supplicant scans & selects (normal); 2 = driver decides (FullMAC)
bgscan="simple:30:-70:300"
pmf=1                    # global PMF default: 0 disabled, 1 optional, 2 required

network={
    ssid="MyAP"
    psk="SuperSecret123"
    key_mgmt=WPA-PSK
    priority=10
}
```

Key global options:

| Option | Meaning |
|---|---|
| `ctrl_interface` | Socket dir for `wpa_cli`. Without it, no runtime control. `GROUP=` sets who may connect. |
| `update_config=1` | Required for `wpa_cli save_config` / `add_network` persistence. Its absence is why "my added network disappears after reboot". |
| `country` | Regulatory hint; affects which channels are scanned/allowed (esp. passive-scan-only channels). |
| `ap_scan` | `1` for SoftMAC/mac80211. `2` for FullMAC/driver-managed connect — with `ap_scan=2` the supplicant will *not* pick between BSSes, which changes roaming behavior entirely. |
| `bgscan` | Background scan policy while connected; needed for roaming to work at all in many setups. `simple:<short_int>:<rssi_thresh>:<long_int>`. |
| `pmf` | Global default for `ieee80211w`. |
| `disable_scan_offload` | Some drivers do buggy sched_scan; setting `1` makes scanning deterministic during debug. |

---

## Network block recipes

```conf
# Open
network={ ssid="Cafe"  key_mgmt=NONE }

# WPA2-PSK (passphrase is hashed at load; use the 64-hex form to skip the hash cost on embedded)
network={
    ssid="MyAP"
    key_mgmt=WPA-PSK
    psk="SuperSecret123"
}

# WPA3-SAE
network={
    ssid="MyAP6"
    key_mgmt=SAE
    sae_password="SuperSecret123"
    ieee80211w=2
}

# WPA2/WPA3 transition
network={
    ssid="MyAP"
    key_mgmt=WPA-PSK SAE
    psk="SuperSecret123"
    sae_password="SuperSecret123"
    ieee80211w=1
}

# OWE
network={ ssid="OpenSecure"  key_mgmt=OWE  ieee80211w=2 }

# 802.1X PEAP-MSCHAPv2
network={
    ssid="Corp"
    key_mgmt=WPA-EAP
    eap=PEAP
    identity="alice@corp.example"
    password="..."
    ca_cert="/etc/ssl/certs/corp-ca.pem"
    phase2="auth=MSCHAPV2"
    # domain_suffix_match hardens against rogue RADIUS; omitting CA validation entirely is a real
    # security hole, not a convenience
    domain_suffix_match="radius.corp.example"
}

# 802.1X EAP-TLS
network={
    ssid="Corp"
    key_mgmt=WPA-EAP
    eap=TLS
    identity="device-42"
    ca_cert="/etc/ssl/certs/corp-ca.pem"
    client_cert="/etc/ssl/certs/device-42.pem"
    private_key="/etc/ssl/private/device-42.key"
    private_key_passwd="..."
}

# Hidden SSID — without this the AP is never probed by name and will never be found
network={ ssid="Hidden"  scan_ssid=1  key_mgmt=WPA-PSK  psk="..." }

# Pin to one BSS (useful to isolate a flaky AP during debugging)
network={ ssid="MyAP"  bssid=aa:bb:cc:dd:ee:ff  key_mgmt=WPA-PSK  psk="..." }

# Restrict to specific frequencies
network={ ssid="MyAP"  freq_list=5180 5200 5220  key_mgmt=SAE  sae_password="..." }
```

Per-network knobs worth knowing: `priority` (higher wins when several are in range),
`disabled=1`, `mode=0|1|2` (station/IBSS/AP), `proto=RSN|WPA`, `pairwise=CCMP`, `group=CCMP`,
`scan_freq=` (limit scanning to listed freqs — big latency win on embedded), `bssid_blacklist`,
`bssid_whitelist`.

---

## BSS selection and roaming

The supplicant picks a BSS by score (signal, band preference, security match, load). Understanding
the knobs prevents the most common "why does it stick to the far AP" complaint:

- **`bgscan`** must be set or the supplicant never looks for a better BSS while connected. Without
  it, roaming only happens after a disconnect. `bgscan="simple:30:-70:300"` = scan every 30s while
  below −70 dBm, every 300s above.
- **`roam_threshold`/driver roaming**: FullMAC drivers may roam in firmware; then supplicant knobs
  do nothing. Check whether the driver advertises roaming support.
- **802.11r (FT)** — fast BSS transition. Needs `key_mgmt=FT-PSK`/`FT-SAE`/`FT-EAP` on both ends and
  matching `mobility_domain` on the APs. Cuts roam time from ~500 ms to tens of ms.
- **802.11k/v** — neighbor reports and BSS transition management; supplicant needs `bss_transition=1`
  and the AP `bss_transition=1`/`rrm_neighbor_report=1`.
- **`freq_list`/`scan_freq`** — constrain the search space. On embedded devices with slow radios
  this alone can take connect time from 8s to 1s.

---

## wpa_cli

```bash
wpa_cli -i wlan0 status [verbose]     # state, ssid, bssid, freq, key_mgmt, ip
wpa_cli -i wlan0 scan
wpa_cli -i wlan0 scan_results
wpa_cli -i wlan0 list_networks
wpa_cli -i wlan0 signal_poll          # RSSI, noise, rate — per-poll, good for logging loops
wpa_cli -i wlan0 bss <bssid|id>       # full IEs of one BSS, including RSN/WPA caps
wpa_cli -i wlan0 reassociate
wpa_cli -i wlan0 reconfigure          # re-read the config file
wpa_cli -i wlan0 disconnect / reconnect
wpa_cli -i wlan0 log_level DEBUG
wpa_cli -i wlan0 -a /etc/wpa_action.sh -B   # run script on CONNECTED/DISCONNECTED
```

Adding a network at runtime:

```bash
ID=$(wpa_cli -i wlan0 add_network)
wpa_cli -i wlan0 set_network $ID ssid '"MyAP"'          # note the nested quotes
wpa_cli -i wlan0 set_network $ID psk '"SuperSecret123"'
wpa_cli -i wlan0 set_network $ID key_mgmt WPA-PSK
wpa_cli -i wlan0 enable_network $ID
wpa_cli -i wlan0 save_config                            # needs update_config=1
```

The nested-quote rule is the #1 scripting bug: string values must arrive at the supplicant *with*
their double quotes, so shell single-quotes wrap them. Unquoted `ssid MyAP` is interpreted as hex.

Interactive `wpa_cli` (no args) also streams events — the fastest way to watch a connect attempt.

---

## State machine

`wpa_cli status` reports `wpa_state`. The sequence on a healthy connect:

```
DISCONNECTED → SCANNING → AUTHENTICATING → ASSOCIATING → ASSOCIATED
             → 4WAY_HANDSHAKE → GROUP_HANDSHAKE → COMPLETED
```

Where it stalls tells you who's at fault:

| Stuck at | Meaning |
|---|---|
| `SCANNING` forever | SSID not found (hidden without `scan_ssid=1`, wrong band, regdomain hides the channel), or all candidate BSSes rejected for security mismatch — `-dd` prints "skip - ... mismatch" per BSS, read those lines. |
| `AUTHENTICATING` | AP not responding to auth, or SAE commit/confirm failing (wrong `sae_pwe`/password), or MAC ACL on the AP. |
| `ASSOCIATING` | Assoc rejected — read the **status code** in the log. |
| `4WAY_HANDSHAKE` | Wrong PSK (fails after msg 1/4 → no msg 2/4 accepted), or PMF mismatch. Repeats then `WRONG_KEY`. |
| `GROUP_HANDSHAKE` | GTK install failure, usually driver/firmware. |
| `COMPLETED` but no IP | Not a supplicant problem — DHCP client / NM / bridge issue. |
| Loops `COMPLETED` → `DISCONNECTED` | Deauth from AP (read reason code), idle timeout, PMF/SA-query failure, or power-save + driver bug. |

---

## Failure modes

| Log line / symptom | Cause |
|---|---|
| `CTRL-EVENT-SSID-TEMP-DISABLED ... auth_failures=1 reason=WRONG_KEY` | Bad PSK/password. The supplicant backs off exponentially — after fixing it, `wpa_cli reconfigure` or `enable_network` to clear. |
| `CTRL-EVENT-ASSOC-REJECT status_code=17` | AP at capacity / can't handle additional STA. |
| `CTRL-EVENT-NETWORK-NOT-FOUND` repeatedly | SSID not in scan results: hidden SSID, wrong `country`, band not supported, or scan suppressed by NM/rfkill. |
| `Failed to initiate sched scan` / `nl80211: Scan trigger failed` | Another process is scanning, driver busy, or interface down. `ip link set wlan0 up`. |
| `SME: Trying to authenticate` then silence | AP ignored auth — often MAC filtering or PMF mismatch. |
| `AP denied association temporarily; comeback duration=...` | AP asked for retry (SA-query / 11w or load-based). |
| `Association request to the driver failed` | Driver/firmware rejected; go look at `dmesg`. This is the boundary where `wifi-expert` takes over. |
| `rfkill: WLAN soft blocked` | `rfkill unblock wifi`. |
| Works manually but not under systemd | The unit probably starts before the netdev exists, or uses a different config path. `systemctl cat wpa_supplicant@wlan0`. |
| Two supplicants running | NM started one; a manual/systemd one is also up. They fight. Pick one. |

---

## P2P, AP mode, mesh

wpa_supplicant can also be an AP — useful on devices where hostapd isn't installed:

```conf
network={
    ssid="DeviceHotspot"
    mode=2
    frequency=2437
    key_mgmt=WPA-PSK
    psk="SuperSecret123"
    proto=RSN
    pairwise=CCMP
}
```

This is simpler than hostapd but lacks multi-BSS, RADIUS, ACL, 11r, and most tuning. For anything
beyond a single throwaway AP, use hostapd.

Wi-Fi Direct/P2P (`p2p_find`, `p2p_connect`) and 802.11s mesh (`mode=5`, `key_mgmt=SAE`) exist in the
same binary; both require compile-time `CONFIG_P2P=y` / `CONFIG_MESH=y`. On embedded builds these are
frequently disabled — check before debugging a feature that isn't compiled in.
