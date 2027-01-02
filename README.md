# UnboundOS

**Pure Mainline Linux 6.12 LTS + Rust mobile OS with a custom AMOLED dot-matrix Wayland shell.**
No Android LXC, no Waydroid, no `libhybris`, no vendor kernel modules — built for the **Honor Play (`COR-L29`, Kirin 970)** with a clean portability layer for future devices (`ports/oneplus-template/`).

[Русская версия](README.ru.md) · [Install (EN)](docs/INSTALL.en.md) · [Install (RU)](docs/INSTALL.md) · [Status](docs/STATUS.md) · [Changelog](CHANGELOG.md)

![UnboundOS — Home, QuickShade, Settings, Files and Web on Honor Play COR-L29](docs/screens/hero.png)

## Why UnboundOS

UnboundOS runs a real upstream Linux 6.12 LTS kernel with custom Rust drivers and a fast Qt 6 Wayland shell (`naomi-shell` + `naomid`) directly on smartphone hardware. Every surface — shell, quick shade, settings, gallery, file manager, and browser — shares a single `#000000` AMOLED dot-matrix visual language designed for OLED panels and one-handed gesture navigation.

### Highlights

- **Pure Mainline 6.12 + Rust stack**: custom Rust kernel/userspace modules (`cor_mainline_rs`, `cor_hi1102_rs`, `cor-hi1102-fw`, `cor-hi1102-wifi`, `cor-hi1102-wland`, `cor-hi1102-btd`, `naomi-hwkeys`).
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

## What Works vs. What Doesn't Work Yet (`COR-L29`, Mainline 6.12)

| Works Live | Not Working Yet / Disabled |
|---|---|
| Pure Mainline Linux 6.12 LTS + Rust (`8/8` cores, `3.4 GB` RAM, `512 MB` `zstd` zram swap) | **Cameras**: no Mainline 6.12 Kirin 970 ISP driver yet |
| CPUFreq (`cor_cpufreq` LITTLE/BIG) + Mali-G72 `panfrost` + `gpufreq` capped at `415 MHz` | **Cellular / Calls / SMS / Mobile Data**: no Mainline driver for Balong LTE modem |
| `simpledrm` `1080×2340` @ `60 Hz`, backlight PWM (`cor_blpwm`), FT8719 SPI touch, power & volume keys | **Audio, Microphone & Vibration**: intentionally disabled (`# CONFIG_SOUND is not set`, `NAOMI_NO_AUDIO=1`); Hi6403/SLIMbus not ported |
| Hi1102 Wi-Fi STA (dual-band 2.4/5 GHz scan, WPA2-PSK CCMP, `udhcpc` DHCP, DNS, HTTP) | **Fingerprint reader**: no Mainline driver |
| Hi1102 Bluetooth 4.2 + BLE via `/dev/vhci` (`hci0`, BlueZ 5.82, concurrent with Wi-Fi) | **True KMS/DSI deep sleep & refresh switching**: `kirin-drm` lacks Kirin 970 DSS v320 (`simpledrm` stays at 60 Hz) |
| Unified `naomi-shell` (Home, QuickShade, Settings, Gallery with real screenshots, AppDrawer, Recents, Split/Float) | **Hardware video decode (VPU)**: not ported to Mainline 6.12 |
| Global C++ `GestureRouter` (verified via live `evdev` over QuickShade and Wayland Epiphany) | **SensorHub IIO streaming**: `cor_sensorhub` IPC reached `ST_MINSYSREADY=2` on kernel `#50` cold boot, but `sensor_detect`/UI accelerometer & ALS streaming are not wired yet |
| Wayland GTK4 apps in unified AMOLED dark theme: **Files** (`Portfolio`) and **Web** (`Epiphany` + `Unbound Web`) | **GPS / NFC / USB OTG host / MTP file transfer** |
| USB RNDIS networking, hardware RTC, PMIC battery gauge & charger keepalive, thermal zones | **Banking / proprietary Android service apps** (no Android runtime by design) |

## Architecture

```
┌──────────────────────────────────────────────────────────┐
│  Qt 6 Wayland Shell (`naomi-shell`) + C++ GestureRouter  │
│  Home · QuickShade · Settings · Gallery · Drawer/Recents │
│  Wayland clients: Files (Portfolio) · Web (Epiphany)     │
├──────────────────────────────────────────────────────────┤
│  System Daemons: `naomid` · BlueZ 5.82 · `naomi-hwkeys`  │
│  Rust Combo Stack: hi1102-fw / wifi / wland / btd        │
├──────────────────────────────────────────────────────────┤
│  Mainline Linux 6.12 LTS + Rust (`cor_mainline_rs`,      │
│  `cor_hi1102_rs`, `cor_cpufreq`, `cor_ft8719`,           │
│  `cor_pmic_hub`, `cor_sensorhub`, `panfrost`, `simpledrm`)│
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
