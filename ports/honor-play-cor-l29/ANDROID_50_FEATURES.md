# Honor Play COR-L29 — 50 Modern Android Features & Verified Bug-Fix Tracker

Generated with DeepSeek offload (`deepseek.batch` / `deepseek.code_grep`), verified incrementally on live Honor Play (`COR-L29`, Kirin 970, `4.9.148+ #14`, Qt 6.8.2, `eglfs_naomi` 60 Hz).

## Completed Live (23 / 50)

- **G01** Edge back swipe (OnePlus-style both-edge bubble, `ShellView.qml`)
- **G02** Optional 3-finger swipe-down screenshot (`cor_features.threeFingerShot`, default OFF)
- **G03** Bottom-pill swipe-up home + haptic-first pull-and-hold Recents + repeat swipe-up home (`ShellView.qml`)
- **G04** Two-finger swipe-down opens QuickShade anywhere (`ShellView.qml`, skips Gallery pinch)
- **G06** Double-tap empty home space sleeps display / AOD (`power.h` `Q_INVOKABLE sleep()`, `HomeScreen.qml`)
- **M01** Recents pull + hold + haptic (`RecentsOverlay.qml`, `ShellView.qml`)
- **M02** Drag-to-split (collapsed top bar + amber divider + full app picker, `ShellView.qml`)
- **M03** Floating window drag + edge/corner resize (`min 220x240`, `ShellView.qml`)
- **M04** Split-screen draggable divider w/ `30/50/70` snap (`ShellView.qml`)
- **M07** Recents close-all + per-app swipe-up dismiss (`RecentsOverlay.qml`)
- **S01** QuickShade pull-down panel w/ dot-matrix gear Settings button (`QuickShade.qml`)
- **S02** Animated VolumeOSD w/ hardware volume keys (`cor-volkeys.py`, `VolumeOsd.qml`)
- **S03** Hardware Torch / Flashlight tile (`torch.h`, `/sys/class/leds/torch/brightness`, 50% safe continuous cap)
- **S04** Brightness slider + Volume slider inside QuickShade (`QuickShade.qml`)
- **S07** Power & Actions menu (`PowerMenu.qml`: Screenshot / Stop APKs / Reboot / Fastboot / Cancel)
- **S08** StatusBar tap-to-open QuickShade w/ haptic (`ShellView.qml`)
- **P02** Camera privacy green dot in StatusBar (`StatusBar.qml`, `ShellView.qml`)
- **P06/P07** Live CPU temp / RAM / Battery / Sandbox telemetry bar via `naomiSystem.sampled` (`QuickShade.qml`)
- **V01** Swipeable multi-page HomeScreen w/ pinned 4-icon dock & dot indicator (`HomeScreen.qml`)
- **V02** Optional global haptics (`haptics.h` clamped `30..60 ms`, `55 ms` cooldown, default OFF)
- **V03** Multi-Audio CLI (`cor-multi-audio.py`, PulseAudio `module-combine-sink`) + toggle in `SetSoundPage.qml`
- **V06** QuickShade audio volume control & output state
- **V07** Expanded 5-color Accent Picker (Amber / Teal / Coral / Sage / White, `Theme.qml`, `SetThemesPage.qml`)

## Hardware Status (Verified Live)

| Subsystem | Status | Notes |
|---|---|---|
| Display / HWC2 | WORKING | 1080x2340 @ 60 Hz, median `16.66 ms`, p95 `16.66 ms`, center-notch aware |
| Bluetooth | WORKING | `kernel-cor-popka-v6.img` (`CONFIG_BT_HCIVHCI=y`), `/dev/vhci`, `bluebinder`, BlueZ 5.82 `hci0 UP RUNNING`, live scan found nearby devices |
| Wi-Fi (`Hi1102`) | SCAN + ASSOC WORKING | `cor-wifi.py` (`p2p_disabled=1`) eliminates kernel spinloop; 2.4 & 5 GHz scan + EAPOL M1/M2 verified; awaiting exact hotspot passphrase |
| Volume keys | WORKING | `/dev/input/event1` (`hisi_gpio_key`) -> `cor-volkeys.py` |
| Isolated APKs | WORKING | `droiduin` ARM64 + `naomi-sandbox` default-deny firewall + `/etc/netns/<ns>/resolv.conf` DNS + warm resume |
| Modem (`ofonod`) | PARTIAL | `rild` + `ofonod -n` active; `GetModems=[]` (`RADIO_NOT_AVAILABLE`, `Power request failed`) |
| Camera | STUB | Built with `-DNAOMI_CAMERA=OFF` (`camera_stub.cpp`) |

## Next High-Leverage Android Features (35 queued)

- **Gestures/Nav:** G04 two-finger shade, G05 split top-left/right shade, G06 double-tap wake/sleep, G08 corner assistant/switch, G09 immersive nav-bar hide, G10 predictive back preview
- **Multitasking:** M05 float snap-to-edge, M06 saved split app-pairs, M08 desktop taskbar mode, M09 Alt-Tab focus ring, M10 multi-instance launch
- **System/QS:** S03 full QS tile grid (BT/Flashlight/Rotate/DND/Airplane), S05 grouped notifications, S06 per-app notif mute, S07 power menu, S08 tap-to-QS, S09 DND schedule, S10 lock screen
- **Privacy/Perf:** P01 runtime permission prompts, P02 mic/cam privacy dot, P03 24h privacy dashboard, P04 profile presets, P05 battery saver, P08 cgroup background freezer, P09 kill-switch tile, P10 secure reset
- **Visual/Media/QoL:** V04 enhanced AOD notif dots, V05 lock media controls, V06 output picker inside QS, V07 accent picker, V08 wallpaper blur, V09 DPI/font slider, V10 screenshot editor

## Verified Bug-Fix Count (Cumulative)

- Prior commit `a18ee60`: **60 verified fixes** (`BUG_FIX_LOG.md`)
- Session `1bca510..9c7a3f7`: **18 verified fixes** (`ShellView` crash, split/float exclusivity, `Recents` scrim/scroll/hold-timer, `VolumeOsd` auto-show, `Settings.location`, `wl_subsurface` 1/2.75 double-scale, `naomi-sandbox` DNS & warm resume, `SetHeroPhone` overlap, `start_popka.sh` `wpa_supplicant -u` guard, `cor-wifi.py` `p2p_disabled=1`, `charge.cpp` `qBound`, `sandbox_store.cpp` `beginBusy`/`--`/JSON, `camera_stub.cpp` `QSGNode`, `kernel v6` `CONFIG_BT_HCIVHCI=y`)
- Current Wave 1-17 batch: **279 verified fixes** (prior 221 through `263b0c2` + Wave 16-17 **+58 Neon-audited fixes**: Subsystems 2 `system_stats` `QPointer`/timeout/`handled`, `gallery_store` `QPointer`/thumb traversal/`rev` race, `wallpaper_store` `QPointer`/traversal/`isfinite`, `project_file` bounded read/`m_raw`, `sandbox_store` `deleteLater`, `power` `if (m_window)`; Display/Input/`naomid` `keyboard_context` `QPointer`, `audio` `m_deskGoing` fail callbacks, `charge` `m_hot` over `ALWAYS_CHARGE`+`INT64_MIN` temp, `perf` combined floors+`~Perf()`+null `iface`+`m_shellPid=0`, `present_timer` `EINTR`, `spell` `lower.size()`, `naomi_hwc` `m_shown=nullptr`; App QML 2 `SandboxAppPage` reactive `apps`, `ShellView` binding break+split leak+`floatWin`/`splitLayer` MouseArea+`powerMenu.open`+`displayOn`+`goHome()` timers+2-finger excludes, `QuickShade` `progress` snap+`displayOn`, `HomeScreen` `sleepMa.lastTapMs`, `VolumeOsd` `displayOn`, `PowerMenu` `enabled: menu.open`; Subsystems 3 `phone_client` null `iface`+`m_system->setEngine`, `shell_compositor` member `QPointer<QMimeData>`, `shell_touch` `client()` guards, `naomid/system` non-systemd+async, `naomid/update` `COR_L29` `KernelOurs`+non-systemd+`s_running`, `naomid/sensors` `gen` counter, `naomid/cable` notifier teardown+serialized `m_proc`+timeout; App QML 3 `SetBatteryHealthPage` `alive`, `CameraPage` `view.width/height`+conditional `open`+`recStart`, `SetChoice` `optCount`, `SettingsPage` `instant` 3rd-level back; Stream/Files/Watchd `stream_service` `capture()` lock recheck+fd close+`m_listen` close+`2MB` `Path::in` cap, `files_ops` null out-params+`dstAbs==srcAbs`, `venc_bench` `fopen`/atomic `done`/safe join, `gralloc_buffer` `grallocFree`, `nv12_pack` GL shader/program delete, `watchd/proto` `rawCities` TLV skip)
- **Total verified & live-deployed: 357 real fixes** (zero padded/fake entries)
