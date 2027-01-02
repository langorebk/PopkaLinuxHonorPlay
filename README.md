# UnboundOS

**Pure Mainline Linux 6.12 LTS + Rust mobile OS with a custom AMOLED dot-matrix Wayland shell.**
No Android LXC, no Waydroid, no `libhybris`, no vendor kernel modules — built for the **Honor Play (`COR-L29`, Kirin 970)** with a clean portability layer for future devices (`ports/oneplus-template/`).

[Русская версия](README.ru.md) · [Install (EN)](docs/INSTALL.en.md) · [Install (RU)](docs/INSTALL.md) · [Status](docs/STATUS.md) · [Changelog](CHANGELOG.md)

![UnboundOS — Home, QuickShade, Settings, Files and Web on Honor Play COR-L29](docs/screens/hero.png)

## Why UnboundOS

UnboundOS runs a real upstream Linux 6.12 LTS kernel with custom Rust drivers and a fast Qt 6 Wayland shell (`naomi-shell` + `naomid`) directly on smartphone hardware. Every surface — shell, quick shade, settings, gallery, file manager, and browser — shares a single `#000000` AMOLED dot-matrix visual language designed for OLED panels and one-handed gesture navigation.

### Highlights

- **Pure Mainline 6.12 + Rust stack**: 10 custom Rust kernel units (`cor_mainline_rs`, `cor_hi1102_rs`, `cor_vibrator_rs`, `cor_nfc_rs`, `cor_dss_rs`, `cor_otg_rs`, `cor_fp_rs`, `cor_sensorhub_rs`, `cor_hi6403_rs`, `cor_vdec_rs`) and zero-dependency Rust daemons (`cor-hi1102-fw`, `cor-hi1102-wifi`, `cor-hi1102-wland`, `cor-hi1102-btd`, `cor-mtpd`, `cor-nfcd`, `cor-sensorhubd`, `cor-fpd`, `cor-i2cprobe`, `naomi-hwkeys`).
- **Unified AMOLED Dot-Matrix UI**: 100% `Theme.*` + `DotIcon` across all 57 top-level QML files (`0` Material Symbols, `0` stray hex colors), plus matching dark GTK3/4 CSS (`#000000` / `#0c0c0a` / `#161614` / `#ece9e3` / `#d8b25a`) for `Portfolio` (Files) and `Epiphany` (Unbound Web).
- **Compositor-level global gestures (`GestureRouter`)**: C++ `QQuickWindow` event filter intercepts left/right back edges, top quick-shade pull, bottom Home/Recents/Alt-Tab pill, and 2-/3-finger gestures *before* Wayland clients (`Portfolio`, `Epiphany`) or QML `Flickable`s steal them.
- **User-configurable shell behavior (`Settings → Display`)**:
  - **Split quick shade** (`splitShade`): unified shade or left notifications / right quick settings.
  - **Recent apps switcher** (`recentsEnabled`): toggle the open-app manager & horizontal pill switching.
  - **App Drawer** (`appDrawerEnabled`): toggle the swipe-up all-apps menu on the home screen.
  - Also includes lock screen toggle, immersive gesture pill, in-app taskbar, eco battery saver, font scale, haptics, and optional 3-finger screenshot.
- **Zero-fault graphics stabilization**: `gpufreq/max_freq` capped to safe boot-voltage ceiling (`415 MHz`) on Mali-G72 dummy regulator, `GSK_RENDERER=cairo` for GTK4 Wayland clients, `PAN_MESA_DEBUG=nocrc,noafbc`, `Shape.GeometryRenderer`, and clamped `EdgeBlur` UVs — eliminated the `+31` Panfrost `js fault` storm on app open down to `0` faults across Home, QuickShade, Settings, Gallery, Files, and Web.

## Screenshots (Live `1080×2340` on Honor Play `COR-L29`)

<details open>
<summary><b>All live screens</b></summary>

| Home | QuickShade | Settings |
|:---:|:---:|:---:|
| ![Home](docs/screens/home.png) | ![QuickShade](docs/screens/quickshade.png) | ![Settings](docs/screens/settings.png) |

| Gallery | Files (`Portfolio`) | Browser (`Unbound Web`) |
|:---:|:---:|:---:|
| ![Gallery](docs/screens/gallery.png) | ![Files](docs/screens/files.png) | ![Web](docs/screens/web.png) |

</details>

## What Works vs. What Doesn't Work Yet (`COR-L29`, Mainline 6.12 `v45 #54`)

| Works Live | Partial / Not Working Yet |
|---|---|
| Pure Mainline Linux 6.12 LTS + Rust (`8/8` cores, `3.4 GB` RAM, `512 MB` `zstd` zram swap) | **Cameras**: closed hardware blocker — Kirin 970 routes CSI2 through fused `HISP160` (`use_secisp=1`, signed `isp_fw.elf`) |
| CPUFreq (`cor_cpufreq` LITTLE/BIG) + Mali-G72 `panfrost` + `gpufreq` capped at `415 MHz` | **Cellular / Calls / SMS / Mobile Data**: closed hardware blocker — Balong LTE modem requires Huawei TEE (`tzdriver`/`teecd`) |
| `simpledrm` `1080×2340` @ `60 Hz`, backlight PWM (`cor_blpwm`), FT8719 SPI touch, power & volume keys | **Internal Audio & Microphone (PARTIAL)**: ALSA core (`k6.12.0`), USB Audio, and `UHID` are enabled; Hi6403 SSI / `TAS2560` SmartPA & SLIMbus/ASP DMA are still pending |
| **Display DSS v410 Sleep/Wake & VSYNC IRQ** (`cor_dss_rs`): DCS/ULPS sleep/wake restore + VSYNC IRQ 277 (`seq=14`) verified *(IRQ auto-mask cleanup pending)* | **GNSS / GPS (PARTIAL — Transport)**: Hi1102 BFGX returns `SYS_INF_GNSS_INIT` on `/run/cor-gnss.sock`; proprietary binary GNSS-ME PVT/NMEA protocol not yet decoded |
| **Vibration Motor / Haptics** (`cor_vibrator_rs`, Hi6421V600 LDO17, `/sys/class/leds/vibrator/*`, 35 ms auto-stop) | **Fingerprint matching**: hardware ID & IRQ work; `libfprint` ridge enrollment/matching is next userspace step |
| **NFC (NXP PN551)** (`cor_nfc_rs` + `cor-nfcd` on `/dev/i2c-1` `0x28`: `CORE_RESET` NCI v1.1, `CORE_INIT`, `RF_DISCOVER` polling) | **VPU frame decode**: hardware power & soft-reset work; H.264/HEVC `VDH500` descriptor submission is next userspace step |
| **Physical Sensors via SensorHub** (`cor_sensorhub_rs` + `cor-sensorhubd` `TAG_I2C`): `LSM6DS3` (accel/gyro), `RPR531` (ALS/proximity), `AKM09918` (mag) | **Banking / proprietary Android service apps** (no Android runtime by design) |
| **USB MTP + RNDIS composite** (`cor-mtpd` FunctionFS v2, simultaneous `UnboundOS Internal` WPD + `192.168.2.15:23`) | |
| **USB OTG Host + Type-C PD** (`cor_otg_rs` + `hi6523` 5V boost + `RT1711H @0x4e`, USB 2.0 & USB 3.1 `xhci-hcd` root hubs with auto-revert) | |
| **Fingerprint Reader (`FPC1023`)** (`cor_fp_rs` LDO34 2.8V + IRQ 61 + `TAG_SPI` chip ID `[0x06, 0x12]` verified) | |
| **VPU Hardware Video Decode (`vdec_hivna`)** (`cor_vdec_rs`: BL31 SMC power-on + `HiVDHV500R002`/`HiSCDV300` soft-reset `rst_ok=0xff`) | |
| Hi1102 Wi-Fi STA (dual-band 2.4/5 GHz scan, WPA2-PSK CCMP, `udhcpc` DHCP, DNS, HTTP) | |
| Hi1102 Bluetooth 4.2 + BLE via `/dev/vhci` (`hci0`, BlueZ 5.82, concurrent with Wi-Fi) | |
| Unified `naomi-shell` (Home, QuickShade, Settings, Gallery, AppDrawer, Recents, Split/Float) + global C++ `GestureRouter` | |
| Wayland GTK4 apps in unified AMOLED dark theme: **Files** (`Portfolio`) and **Web** (`Epiphany` + `Unbound Web`) | |
| Hardware RTC, PMIC battery gauge & charger keepalive, thermal zones | |

## Architecture

```
┌──────────────────────────────────────────────────────────┐
│  Qt 6 Wayland Shell (`naomi-shell`) + C++ GestureRouter  │
│  Home · QuickShade · Settings · Gallery · Drawer/Recents │
│  Wayland clients: Files (Portfolio) · Web (Epiphany)     │
├──────────────────────────────────────────────────────────┤
│  System Daemons: `naomid` · BlueZ 5.82 · `naomi-hwkeys`  │
│  Rust Daemons: hi1102-{fw,wifi,wland,btd} · mtpd · nfcd  │
│                sensorhubd · fpd · i2cprobe               │
├──────────────────────────────────────────────────────────┤
│  Mainline Linux 6.12 LTS + 10 Rust kernel units          │
│  (`cor_mainline_rs`, `cor_hi1102_rs`, `cor_vibrator_rs`, │
│   `cor_nfc_rs`, `cor_dss_rs`, `cor_otg_rs`, `cor_fp_rs`, │
│   `cor_sensorhub_rs`, `cor_hi6403_rs`, `cor_vdec_rs`)    │
└──────────────────────────────────────────────────────────┘
```

## Build & Deploy (Mainline ARM64)

```bash
# Configure inside an ARM64 Debian/Ubuntu chroot or cross-build sysroot
cmake -S shell -B build-arm64 -G Ninja \
  -DNAOMI_MAINLINE=ON \
  -DNAOMI_CAMERA=OFF \
  -DNAOMI_VIDEO=OFF \
  -DCMAKE_CXX_FLAGS="-DNAOMI_DEVICE_COR_L29"

cmake --build build-arm64 --target naomi-shell naomid naomi-shell-qml -j$(nproc)
```

Runtime deployment keeps the base `rootfs.img` strictly **read-only** (`ro,noload,loop`) and writes only to the persistent overlay (`/mnt/ml`).

## Portability

Hardware-specific values live under `ports/`:
- `ports/honor-play-cor-l29/` — active Honor Play (`COR-L29`, Kirin 970) port.
- `ports/oneplus-template/` — template for upcoming OnePlus Mainline ports.

## Safety & Disclaimer

- Experimental early-stage OS. Flashing or unlocking bootloaders erases data and carries risk of bricking.
- Do not store sensitive data or rely on this system for emergency calls (cellular modem is not yet supported on Mainline).

## License

[MIT](LICENSE). Fonts, kernel patches, and third-party headers retain their respective licenses ([THIRD-PARTY.md](THIRD-PARTY.md)).
