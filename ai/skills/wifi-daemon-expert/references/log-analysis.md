# Log Analysis & Protocol Decoding

How to read hostapd / wpa_supplicant / NetworkManager logs, correlate them, and turn the numeric
codes into a root cause.

## Table of contents

1. [Turning logging on](#turning-logging-on)
2. [The connection state machine](#the-connection-state-machine)
3. [Annotated healthy connect](#annotated-healthy-connect)
4. [Correlating the three logs](#correlating-the-three-logs)
5. [Reason codes](#reason-codes-deauthdisassoc)
6. [Status codes](#status-codes-authassoc-response)
7. [4-way handshake failure decision tree](#4-way-handshake-failure-decision-tree)
8. [Packet capture when logs aren't enough](#packet-capture-when-logs-arent-enough)

---

## Turning logging on

| Daemon | Runtime | Persistent |
|---|---|---|
| hostapd | `hostapd_cli log_level DEBUG` | `-dd` on the command line; `logger_syslog_level=0`, `logger_stdout_level=0` in config |
| wpa_supplicant | `wpa_cli log_level DEBUG` | `-dd -t` on the command line; `-f /var/log/wpa.log` |
| NetworkManager | `nmcli general logging level TRACE domains WIFI,SUPPLICANT,DEVICE,DHCP4` | `/etc/NetworkManager/conf.d/logging.conf` |

Collect with `journalctl -u NetworkManager -u wpa_supplicant -u hostapd -o short-precise -f` so all
three interleave on one timeline — this single command answers most "who dropped whom" questions.
On OpenWrt use `logread -f`; on a minimal Yocto image redirect `-dd` to a file under `/tmp`.

Never ask for a `-K` log (it prints the PTK/PMK/passphrase). If one is pasted, don't echo the keys.

---

## The connection state machine

Every Wi-Fi association passes these stages in order. Identify the **last stage that succeeded** —
that alone eliminates most hypotheses.

```
1. Scan            — STA finds the BSS (probe req/resp or beacon)
2. Authentication  — Open System (WPA2) or SAE commit/confirm (WPA3)
3. Association     — assoc req/resp; RSN IE negotiated here
4. 4-way handshake — EAPOL-Key 1/4..4/4; derives PTK, proves both know the PMK
5. Group handshake — GTK install (often folded into 4/4 on modern stacks)
6. (802.1X only)   — EAP exchange sits between 3 and 4, producing the PMK via RADIUS
7. DHCP / IP       — no longer the supplicant's business
```

| Last successful stage | Suspect |
|---|---|
| nothing (no scan hit) | SSID hidden, band/channel/regdomain, rfkill, interface down |
| scan | auth: SAE params, MAC ACL, AP not responding |
| auth | assoc: capability/rate/RSN mismatch → read status code |
| assoc | 4-way: wrong PSK, PMF mismatch, driver key install |
| 4-way | group key/driver; or immediate deauth → read reason code |
| complete, no IP | DHCP, bridge, VLAN, firewall — not a Wi-Fi auth problem |

---

## Annotated healthy connect

wpa_supplicant (`-dd`), condensed:

```
wlan0: SME: Trying to authenticate with aa:bb:cc:dd:ee:ff (SSID='MyAP' freq=5180 MHz)
wlan0: Trying to associate with aa:bb:cc:dd:ee:ff (SSID='MyAP' freq=5180 MHz)
wlan0: Associated with aa:bb:cc:dd:ee:ff
wlan0: CTRL-EVENT-SUBNET-STATUS-UPDATE status=0
WPA: RX message 1 of 4-Way Handshake from aa:bb:cc:dd:ee:ff (ver=2)
WPA: Sending EAPOL-Key 2/4
WPA: RX message 3 of 4-Way Handshake from aa:bb:cc:dd:ee:ff (ver=2)
WPA: Sending EAPOL-Key 4/4
wlan0: WPA: Key negotiation completed with aa:bb:cc:dd:ee:ff [PTK=CCMP GTK=CCMP]
wlan0: CTRL-EVENT-CONNECTED - Connection to aa:bb:cc:dd:ee:ff completed [id=0 id_str=]
```

hostapd (`-dd`), the mirror image:

```
wlan0: STA 11:22:33:44:55:66 IEEE 802.11: authenticated
wlan0: STA 11:22:33:44:55:66 IEEE 802.11: associated (aid 1)
wlan0: STA 11:22:33:44:55:66 WPA: pairwise key handshake completed (RSN)
wlan0: AP-STA-CONNECTED 11:22:33:44:55:66
```

If hostapd shows `associated` but never `pairwise key handshake completed`, the STA failed the
4-way — look at the STA log for the real reason (the AP cannot tell a wrong PSK from a lost frame).

---

## Correlating the three logs

The technique that resolves ambiguous incidents: build a **timeline** with one line per event from
each source, then find the first divergence.

1. Get timestamps on everything (`-t` for wpa_supplicant, `-o short-precise` for journalctl).
2. Anchor on the NM state transition (`device (wlan0): state change: config -> need-auth`).
3. Find the supplicant event in the same second.
4. If an AP is under your control, find the hostapd event for the same STA MAC.

Typical readings:

- NM says `failed (reason 'no-secrets')` **and** supplicant says `WRONG_KEY` → genuinely wrong
  password; NM's message is downstream of the supplicant's.
- NM says `failed` but the supplicant log shows `Association request to the driver failed` →
  it's a driver problem, not a credential problem. Escalate to `wifi-expert` / `dmesg`.
- Supplicant shows `CTRL-EVENT-DISCONNECTED ... reason=15` and hostapd shows nothing for that STA →
  the STA never reached the AP; suspect RF or a different BSS with the same SSID.
- hostapd shows `deauthenticated due to inactivity (timer DEAUTH/REMOVE)` while the client thinks
  it's connected → client power-save + AP `ap_max_inactivity` too aggressive.

---

## Reason codes (deauth/disassoc)

IEEE 802.11 `Reason Code`, seen as `reason=N` in `CTRL-EVENT-DISCONNECTED` and in hostapd deauth
lines. `locally_generated=1` means *our* side sent it — a crucial distinction.

| Code | Meaning | Usual real cause |
|---|---|---|
| 1 | Unspecified | Catch-all; look elsewhere in the log |
| 2 | Previous auth no longer valid | AP lost STA state (AP restart, roam back, PMKID stale) |
| 3 | Deauth: STA leaving | Clean disconnect by client |
| 4 | Disassoc due to inactivity | AP idle timeout vs client power-save (`ap_max_inactivity`) |
| 5 | Disassoc: AP can't handle all STAs | AP at capacity |
| 6 / 7 | Class 2 / Class 3 frame from non-auth/non-assoc STA | State desync — AP forgot the STA; client keeps sending data. Very common after AP reset |
| 8 | Disassoc: STA leaving BSS | Roam away |
| 9 | STA requesting assoc but not authenticated | State desync |
| 13 | Invalid IE | Capability/RSN IE mismatch, vendor IE bug |
| 14 | MIC failure | TKIP countermeasures / corrupt key |
| 15 | 4-way handshake timeout | **Wrong PSK** or lost EAPOL frames (weak signal, PMF mismatch) |
| 16 | Group key handshake timeout | GTK install failure, usually driver |
| 17 | IE in assoc differs from probe/beacon | AP changed config mid-flight; or cipher mismatch |
| 18–22 | Invalid group/pairwise cipher, AKMP, RSN version/caps | Security config mismatch between AP and STA |
| 23 | 802.1X auth failed | RADIUS rejected, bad cert/identity |
| 24 | Cipher rejected by policy | e.g. TKIP demanded where policy forbids it |
| 34 | Disassoc: low ACK | Poor link / STA gone out of range |
| 71 | (Vendor/QCA) commonly seen on driver-initiated drops | Vendor-specific; check driver docs |

Rule of thumb: **15 and 16 are key problems; 4, 34 are RF/power-save problems; 6, 7, 2, 9 are
state-desync problems; 13, 17–22 are config mismatches.**

---

## Status codes (auth/assoc response)

Seen as `status_code=N` in `CTRL-EVENT-ASSOC-REJECT` / auth failure lines.

| Code | Meaning |
|---|---|
| 0 | Success |
| 1 | Unspecified failure |
| 10 | Cannot support all requested capabilities |
| 11 | Reassoc denied — cannot confirm prior association |
| 12 | Assoc denied for reasons outside the standard (often MAC ACL) |
| 13 | Responding STA does not support the auth algorithm (Open vs SAE mismatch) |
| 14 | Auth sequence out of order |
| 15 | Auth rejected — challenge failure |
| 16 | Auth rejected — timeout waiting for next frame |
| 17 | Assoc denied — AP cannot handle additional STAs |
| 18 | Assoc denied — basic rates not supported |
| 27 | Assoc denied — no HT support (AP requires 11n) |
| 30 | Assoc rejected temporarily, try again later (comeback) |
| 31 | Robust management frame policy violation (**PMF mismatch**) |
| 37 | Request declined |
| 40 | Invalid element/IE |
| 43 | Invalid pairwise cipher |
| 53 | Invalid PMKID (stale cache — `wpa_cli pmksa_flush`) |
| 76 | SAE: anti-clogging token required (normal under load, retried automatically) |
| 77 | SAE: unsupported finite cyclic group (`sae_groups` mismatch) |

---

## 4-way handshake failure decision tree

The handshake is where most "it just won't connect" reports die. Work it by message number:

```
Msg 1/4 never arrives
   └─ AP didn't start the handshake → assoc actually failed, or PMF/state desync.
      Check hostapd for 'associated (aid N)'.

Msg 2/4 sent, then AP retries 1/4 repeatedly
   └─ AP rejected the MIC on 2/4 → STA derived a different PTK → **wrong PSK/passphrase**,
      or SSID collision (two APs, same SSID, different password).

Msg 3/4 never arrives after a valid 2/4
   └─ AP-side key setup or RSN IE mismatch; also seen with PMF-required AP + PMF-off STA.

Msg 4/4 sent, then disconnect reason=15
   └─ AP never got 4/4 (RF loss) or driver failed to install the PTK.
      Check dmesg for 'set_key' / 'key add' errors → driver territory.

Handshake completes, then immediate deauth reason=16
   └─ Group key install failed → driver/firmware.
```

The asymmetry to remember: **a wrong password is only detectable at msg 2/4 on the AP side** —
hostapd logs "invalid MIC in msg 2/4"; the client just times out. So if you only have client logs,
`reason=15` + repeated retries ≈ wrong key.

For 802.1X, failure before the 4-way is an EAP/RADIUS problem: look for `EAP-Failure`,
`CTRL-EVENT-EAP-FAILURE`, certificate validation errors (`server certificate chain probe`,
`domain_suffix_match mismatch`), and check the RADIUS server log — hostapd's view stops at
"Access-Reject received".

---

## Packet capture when logs aren't enough

Logs show each side's belief; a capture shows what was actually on the air.

```bash
# Monitor interface on the STA or a third machine
iw dev wlan0 interface add mon0 type monitor
ip link set mon0 up
iw dev mon0 set freq 5180 80 5210          # match the AP exactly, incl. width/center
tcpdump -i mon0 -w /tmp/wifi.pcap

# Or capture only EAPOL on a normal interface (no monitor mode needed)
tcpdump -i wlan0 -w /tmp/eapol.pcap ether proto 0x888e
```

In Wireshark, the filters that matter: `wlan.fc.type_subtype == 0x0b` (auth),
`0x00`/`0x01` (assoc req/resp), `0x0c` (deauth), `eapol`, and
`wlan.fixed.reason_code` / `wlan.fixed.status_code`.

Caveat: monitor mode capture quality varies hugely by driver, and a capture taken at the wrong
channel width silently misses frames. If monitor mode isn't reliable on the hardware, the EAPOL-only
capture on the managed interface is usually enough to settle handshake questions.
