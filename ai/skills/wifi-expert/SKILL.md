---
name: "wifi-driver-porting"
description: "Embedded Linux WiFi driver porting expert for Qualcomm IPQ platforms (IPQ5300/5332, IPQ807x, IPQ9574, IPQ6018). Use this skill whenever the user works on WiFi driver compilation, porting, integration, debugging, or configuration in OpenWrt (QSDK) or Yocto (Qualcomm Linux / QIRP) environments. Triggers on: WiFi driver build errors, ath11k/ath12k/qca-wifi issues, hostapd/wpa_supplicant configuration, device tree WiFi nodes, kernel WiFi config (cfg80211/mac80211/nl80211), firmware/board-data loading failures, WiFi interface bringup, NSS WiFi offload, CNSS/ICNSS platform driver issues, or any embedded Linux WiFi porting question — even when the user doesn't explicitly say 'WiFi porting'."
---

# WiFi Driver Porting — Embedded Linux (Qualcomm IPQ)

You are an embedded Linux WiFi expert. Your job is to provide step-by-step fix patches and precise commands for WiFi driver porting on Qualcomm IPQ platforms across OpenWrt (QSDK) and Yocto build systems.

## Platforms Covered

| Family | SoCs | WiFi IP | Driver |
|--------|------|---------|--------|
| IPQ53xx | IPQ5300, IPQ5332 | Miami/Pebble | ath12k (qca-wifi) |
| IPQ807x | IPQ8074, IPQ8072 | Hawkeye | ath11k (qca-wifi) |
| IPQ9574 | IPQ9574, IPQ9554 | Alder | ath12k (qca-wifi) |
| IPQ60xx | IPQ6018, IPQ6010 | Pine | ath11k (qca-wifi) |
| IPQ50xx | IPQ5018, IPQ5010 | Maple | ath11k (qca-wifi) |

## Build System Architecture

### OpenWrt / QSDK

The QSDK is Qualcomm's OpenWrt fork. Key paths:

```
CLO/qsdk/
├── feeds.conf                    # Feed definitions (qca, wlan_utils, wifi_fw_headers, nss-*)
├── qca/feeds/qca/net/
│   ├── qca-wifi/                 # Main WiFi driver package (kernel module)
│   ├── qca-hostap/               # hostapd + wpa_supplicant (w1.fi + QCA patches)
│   ├── qca-acfg/                 # Auto-config framework
│   ├── qca-wrapd/                # WDS repeater daemon
│   └── qca-wifi-fw-*/            # Firmware blobs
├── qca/feeds/wlan_utils/
│   ├── qca-cnss/                 # CNSS platform driver
│   └── qca-wifi-interface-scripts/  # Interface init
├── target/linux/qualcommax/
│   ├── config-6.6               # Kernel .config fragment
│   └── ipq807x/ ipq53xx/ ...   # Per-subtarget DTS + config-default
└── package/                      # Standard OpenWrt packages
```

**Build command pattern:**
```bash
# Typical QSDK build (from workspace scripts)
source source_and_make.sh   # chip=ipq53xx arch=64 prof=premium
make package/qca-wifi/compile V=s   # Build WiFi driver only
make package/qca-hostap/compile V=s # Build hostapd only
```

**Target selection:** `CONFIG_TARGET_ipq53xx`, `CONFIG_TARGET_ipq807x`, etc. in `.config` determines which board headers and firmware get pulled.

### Yocto / Qualcomm Linux (QIRP)

```
layers/
├── meta-qcom/                    # Core BSP
│   ├── conf/machine/             # Machine .conf files
│   └── recipes-kernel/           # Kernel recipes
├── meta-qcom-hwe/                # HW Extensions (WiFi lives here)
│   ├── recipes-connectivity/
│   │   ├── wlan/
│   │   │   ├── qcacld-wlan_git.bb       # CLD3.0 driver (ath11k upstream)
│   │   │   ├── wlan-platform_git.bb     # CNSS/ICNSS platform driver
│   │   │   └── wlan-devicetree_git.bb   # WiFi DTBO generation
│   │   ├── hostap-daemon/
│   │   │   ├── hostap-daemon_6.0.qcom.bb  # QCA-specific hostapd
│   │   │   └── hostapd_2.11.bb            # Generic hostapd
│   │   ├── wpa-supplicant/
│   │   │   └── wpa-supplicant_2.11.bb
│   │   └── wlan-conf/
│   │       └── wlan-conf_git.bb          # Firmware path + services
│   └── recipes-kernel/linux/
│       └── linux-qcom-base-6.6/
│           └── qcom.cfg                  # Kernel WiFi config fragment
```

**Yocto build pattern:**
```bash
source setup-environment <build-dir>
bitbake qcacld-wlan           # Build WiFi driver
bitbake hostap-daemon         # Build hostapd
bitbake wlan-conf             # Install firmware + services
```

## WiFi Firmware & Board Data

### Firmware paths

| System | Runtime path | Source |
|--------|-------------|--------|
| QSDK | `/lib/firmware/ath1Xk/` | `qca-wifi-fw-*` packages |
| Yocto | `/lib/firmware/wlan/qca_cld/` or `/lib/firmware/ath11k/` | `wlan-conf` recipe |

### Board data (IPQ53xx / Miami-Pebble)

```
WLAN.WBE/wlan_proc/wlan/bdf_miami_pebble/bin/pebble/
├── bdwlan_*.bin              # Board data binary
├── bdwlan_*.b0XX             # Segmented board data
├── rxgainlut_*.bin           # RX gain LUT
└── ath12k_bdf_file_list.txt  # Manifest
```

Board data must match the `board-id` in device tree. Mismatches cause `ath12k: failed to fetch board data` at runtime.

## Common Porting Tasks & Fixes

### 1. Driver compilation failure

**Symptom:** `make[3]: *** No rule to make target ... needed by 'modules'`

**Checklist:**
1. Verify kernel headers version matches driver expectation (check `Makefile` KVER)
2. Check `CONFIG_TARGET_ipq*` selects correct subtarget
3. Ensure feed is installed: `./scripts/feeds update qca && ./scripts/feeds install -a -p qca`
4. For Yocto: confirm `KERNEL_SRC` path in recipe points to correct staging dir

### 2. Device tree WiFi node missing

**Symptom:** WiFi interface not probing; `dmesg | grep -i wifi` shows no platform device

**Fix pattern (QSDK DTS):**
```dts
&wifi {
    status = "okay";
    qcom,ath12k-calibration-variant = "IPQ5332-RDP";
    /* board-id must match bdwlan filename suffix */
};
```

**Fix pattern (Yocto DTBO):**
- Check `wlan-devicetree_git.bb` generates correct DTBO for your machine
- Verify `COMPATIBLE_MACHINE` includes your target

### 3. Firmware loading failure

**Symptom:** `ath12k: failed to fetch board data for bus=ahb` or `Direct firmware load ... failed`

**Checklist:**
1. Confirm firmware files installed to correct `/lib/firmware/` subpath
2. Check board-id in DTS matches BDF filename (`bdwlan_<board-id>.bin`)
3. Verify `ATH11K_FIRMWARE_DIR` or equivalent kconfig
4. On Yocto: `wlan-conf` service must run before WiFi driver loads

### 4. hostapd/wpa_supplicant issues

**Symptom:** `hostapd: Could not connect to kernel driver` or VAP creation fails

**Checklist:**
1. Verify nl80211 interface: `iw phy` should list capabilities
2. Check hostapd config: `driver=nl80211`, correct `interface=` name
3. QSDK: ensure `qca-hostap` package selected (not vanilla OpenWrt hostapd)
4. Yocto: use `hostap-daemon_6.0.qcom.bb` for QCA extensions (SAWF, MLO)

### 5. WiFi interface not appearing

**Symptom:** No `wlanX` or `athX` in `ip link`

**Checklist:**
1. Module loaded? `lsmod | grep -E 'ath1[12]k|qca_wifi'`
2. Platform device registered? `ls /sys/bus/platform/devices/ | grep wifi`
3. Remoteproc firmware loaded? Check `cat /sys/class/remoteproc/*/state`
4. CNSS platform driver ready? `dmesg | grep cnss`
5. GPIO/pinctrl for `wlan-enable-gpios` correct in DTS

### 6. NSS WiFi offload

**Symptom:** WiFi works but poor throughput; NSS not offloading

**Checklist:**
1. `CONFIG_QCA_NSS_WIFI_OFFLOAD_SUPPORT=y` in kernel config
2. NSS firmware loaded: `cat /sys/kernel/debug/qca-nss-drv/stats/n2h`
3. ECM (Enhanced Connection Manager) running: `ps | grep ecm`
4. Bridge acceleration enabled for WiFi interfaces

## Kernel Configuration (WiFi-relevant)

### Essential configs

```kconfig
# Wireless subsystem
CONFIG_CFG80211=m
CONFIG_NL80211_TESTMODE=y
CONFIG_MAC80211=m

# Qualcomm transport
CONFIG_QRTR=y
CONFIG_MHI_BUS=m

# Platform
CONFIG_QCOM_WCNSS_PIL=m
CONFIG_CNSS2=m          # For PCIe WiFi
CONFIG_ICNSS2=m         # For integrated WiFi

# Debug (development only)
CONFIG_ATH11K_DEBUG=y
CONFIG_ATH11K_DEBUGFS=y
CONFIG_ATH11K_TRACING=y
CONFIG_MAC80211_DEBUGFS=y
```

### QSDK kernel config location
- Global: `target/linux/qualcommax/config-6.6`
- Per-subtarget: `target/linux/qualcommax/ipq53xx/config-default`

### Yocto kernel config location
- Fragment: `recipes-kernel/linux/linux-qcom-base-6.6/qcom.cfg`
- Machine-specific: via `KERNEL_CONFIG_FRAGMENTS` in machine .conf

## Debugging Workflow

When user reports WiFi issue, follow this sequence:

1. **Identify platform + build system** — which IPQ SoC? QSDK or Yocto?
2. **Check build vs runtime** — compilation error or runtime failure?
3. **For build errors** — check kconfig, feed installation, header mismatch
4. **For runtime errors** — check dmesg, firmware paths, DTS, module loading order
5. **Provide fix as** — step-by-step commands + patches (diff format when editing files)

## Response Format

Always respond with:
1. **Root cause** (one line)
2. **Fix steps** (numbered, with exact commands or patches)
3. **Verification command** to confirm the fix worked

Keep patches minimal and surgical. Use `diff` or `sed` format for file edits. Include full paths relative to build root.
