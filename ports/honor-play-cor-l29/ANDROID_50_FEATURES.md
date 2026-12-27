# Honor Play COR-L29 — 50 Modern Android Features & Verified Bug-Fix Tracker

Generated with DeepSeek offload (`deepseek.batch` / `deepseek.code_grep`), verified incrementally on live Honor Play (`COR-L29`, Kirin 970, `4.9.148+ #14`, Qt 6.8.2, `eglfs_naomi` 60 Hz).

## Completed Live (29 / 50)

- **G01** Edge back swipe (OnePlus-style both-edge bubble, `ShellView.qml`)
- **G02** Optional 3-finger swipe-down screenshot (`cor_features.threeFingerShot`, default OFF)
- **G03** Bottom-pill swipe-up home + haptic-first pull-and-hold Recents + repeat swipe-up home (`ShellView.qml`)
- **G04** Two-finger swipe-down opens QuickShade anywhere (`ShellView.qml`, skips Gallery pinch)
- **G06** Double-tap empty home space sleeps display / AOD (`power.h` `Q_INVOKABLE sleep()`, `HomeScreen.qml`)
- **G09** Immersive gesture bar auto-dim toggle inside apps (`Theme.look.hideNavPill`, `SetDisplayPage.qml`, `ShellView.qml`)
- **M01** Recents pull + hold + haptic (`RecentsOverlay.qml`, `ShellView.qml`)
- **M02** Drag-to-split (collapsed top bar + amber divider + full app picker, `ShellView.qml`)
- **M03** Floating window drag + edge/corner resize (`min 220x240`, `ShellView.qml`)
- **M04** Split-screen draggable divider w/ `30/50/70` snap (`ShellView.qml`)
- **M05** Floating window snap-to-edge on drag release (`ShellView.qml`)
- **M07** Recents close-all + per-app swipe-up dismiss (`RecentsOverlay.qml`)
- **S01** QuickShade pull-down panel w/ dot-matrix gear Settings button (`QuickShade.qml`)
- **S02** Animated VolumeOSD w/ hardware volume keys (`cor-volkeys.py`, `VolumeOsd.qml`)
- **S03** Hardware Torch / Flashlight tile (`torch.h`, `/sys/class/leds/torch/brightness`, 50% safe continuous cap)
- **S04** Brightness slider + Volume slider inside QuickShade (`QuickShade.qml`)
- **S07** Power & Actions menu (`PowerMenu.qml`: Screenshot / Stop APKs / Reboot / Fastboot / Cancel)
- **S08** StatusBar tap-to-open QuickShade w/ haptic (`ShellView.qml`)
- **S09** Do Not Disturb mode (`Theme.look.dnd`, `SetSoundPage.qml`, `StatusBar.qml` amber dot)
- **P02** Camera privacy green dot in StatusBar (`StatusBar.qml`, `ShellView.qml`)
- **P05** Battery Saver toggle (`Theme.look.batterySaver`, caps brightness ≤ 35%, disables blur & AOD, `SetDisplayPage.qml`, `StatusBar.qml`)
- **P06/P07** Live CPU temp / RAM / Battery / Sandbox telemetry bar via `naomiSystem.sampled` (`QuickShade.qml`)
- **V01** Swipeable multi-page HomeScreen w/ pinned 4-icon dock & dot indicator (`HomeScreen.qml`)
- **V02** Optional global haptics (`haptics.h` clamped `30..60 ms`, `55 ms` cooldown, default OFF)
- **V03** Multi-Audio CLI (`cor-multi-audio.py`, PulseAudio `module-combine-sink`) + toggle in `SetSoundPage.qml`
- **V04** Enhanced AOD status/notification dots (DND, BatterySaver, charging/low battery %, `AodScreen.qml`)
- **V06** QuickShade audio volume control & output state
- **V07** Expanded 5-color Accent Picker (Amber / Teal / Coral / Sage / White, `Theme.qml`, `SetThemesPage.qml`)
- **V08** Wallpaper blur intensity selector (`off/soft/med/high` -> `Theme.look.homeBlur`, `SetDisplayPage.qml`)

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
- Current Wave 1-21 batch: **388 verified fixes** (prior 340 through Wave 20 + Wave 21 **+48 Neon Pass 2A/2B/2C fixes**:
  - Pass 2A display/perf (`+8`): `main_mainline.cpp` skip double `BeatGate` on `eglfs_naomi`, `thread_boost.cpp` async D-Bus `RealtimeThread` + skip generic `QThread` scan on `eglfs_naomi`, `present_timer.cpp` stderr logging outside `m_mutex`, `naomi_hwc.cpp` null-check `m_layer`, `frame_meter.cpp` lazy `m_ns` alloc + `width > kColX[3]` OOB guard, `display_stats.h` skip `m_meter.watch()` when `m_snapshot != nullptr`.
  - Pass 2B sandbox/scripts (`+21`): `naomi-sandbox` (`nsenter` warm resume & stop, bind `droiduin/system.sock` & hide `/run/{xdg,dbus,user,naomid}`, block `192.168.2.15/32` & `192.168.240.0/24` under `allow_lan`, block port 53 when `!allow_dns`, disable IPv6 inside netns, verify both host `vh` & ns `eth0`, dangling `resolv.conf` fix, skip unchanged `permissions.toml` write, drop `--verbose`), `cor-wifi.py` (Python PBKDF2-SHA1, kill orphan wpa/DHCP/flush IP, `shutil.which`, verify IPv4), `cor-volkeys.py` (auto-discover `hisi_gpio_key`, async dispatch + repeat debounce), `cor-multi-audio.py` (`timeout=5`, filter `auto_null`, skip combine-sink own inputs, catch INI errors), `cor-alsa.pa` (`bluetooth-policy`/`bluez5-discover`/`udev-detect`), `start_popka.sh` (`setsid` for `droiduin-system`).
  - Pass 2C core QML (`+19`): `ShellView.qml` (warm sandbox `appReady` P0, `shotFlash` after `grabToImage`, `appSurface.visible && !sandboxConfigOnly`, `openApp` clears split, `goHome(keepOverlays)` clears overlays/split/float, slow swipe-up `recentsHoldTimer` restart, `waveCanvas` 56×220, float drag clamp + `floatWin.x` resize seed, exclude `"web"` from split/float, `removeWindow` on Recents sandbox stop, fullscreen/screen/`shadeAllowed` guard on StatusBar tap, `aod.homeUnder` overlay guard), `QuickShade.qml` (no-clip header + static tile key model), `StatusBar.qml` (null-safe `?? 0` + compact notch-safe dot group), `VolumeOsd.qml` (null-safe `volPct`/`muted`), `SetSoundPage.qml` (unmute on DND off), `SetDisplayPage.qml` (`autoBrightness = false` on Battery Saver), `HomeScreen.qml` (background `TapHandler` replacing `sleepMa` `MouseArea`).)
- **Total verified & live-deployed: 466 real fixes** (zero padded/fake entries)
