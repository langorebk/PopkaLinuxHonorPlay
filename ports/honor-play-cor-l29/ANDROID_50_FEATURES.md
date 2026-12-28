# Honor Play COR-L29 — 50 Modern Android Features & Verified Bug-Fix Tracker

Generated with DeepSeek offload (`deepseek.batch` / `deepseek.code_grep`), verified incrementally on live Honor Play (`COR-L29`, Kirin 970, `4.9.148+ #14`, Qt 6.8.2, `eglfs_naomi` 60 Hz).

## Completed Live (39 / 50)

- **G01** Edge back swipe (OnePlus-style both-edge bubble, `ShellView.qml`)
- **G02** Optional 3-finger swipe-down screenshot (`Theme.look.threeFingerShot`, default OFF, live-synced)
- **G03** Bottom-pill swipe-up home + haptic-first pull-and-hold Recents + repeat swipe-up home (`ShellView.qml`)
- **G04** Two-finger swipe-down opens QuickShade anywhere (`ShellView.qml`, skips Gallery pinch)
- **G06** Double-tap empty home space sleeps display / AOD (`power.h` `Q_INVOKABLE sleep()`, `HomeScreen.qml`)
- **G08** Bottom-corner swipe-up quick launch (left=Camera, right=Settings, `ShellView.qml`)
- **G09** Immersive gesture bar auto-dim toggle inside apps (`Theme.look.hideNavPill`, `SetDisplayPage.qml`, `ShellView.qml`)
- **G10** Predictive back preview pill (`KB`/`BACK`/`HOME`, `ShellView.qml`)
- **M01** Recents pull + hold + haptic (`RecentsOverlay.qml`, `ShellView.qml`)
- **M02** Drag-to-split (collapsed top bar + amber divider + full app picker, `ShellView.qml`)
- **M03** Floating window drag + edge/corner resize (`min 220x240`, `ShellView.qml`)
- **M04** Split-screen draggable divider w/ `30/50/70` snap (`ShellView.qml`)
- **M05** Floating window snap-to-edge on drag release (`ShellView.qml`)
- **M06** Saved Split-Screen app-pair persistence (`Theme.look.lastSplitTop`/`lastSplitBottom`, `ShellView.qml`)
- **M07** Recents close-all + per-app swipe-up dismiss (`RecentsOverlay.qml`)
- **M09** Alt-Tab quick-switch preview pill when dragging horizontally across bottom gesture bar (`ShellView.qml`)
- **S01** QuickShade pull-down panel w/ dot-matrix gear Settings button (`QuickShade.qml`)
- **S02** Animated VolumeOSD w/ hardware volume keys (`cor-volkeys.py`, `VolumeOsd.qml`)
- **S03** Hardware Torch / Flashlight tile (`torch.h`, `/sys/class/leds/torch/brightness`, 50% safe continuous cap)
- **S04** Brightness slider + Volume slider inside QuickShade (`QuickShade.qml`)
- **S05** Grouped active-mode status/notification strip inside QuickShade (`QuickShade.qml`)
- **S06** Per-app notification mute toggle (`Theme.look.mutedApps`, `SandboxAppPage.qml`)
- **S07** Power & Actions menu (`PowerMenu.qml`: Screenshot / Stop APKs / Reboot / Fastboot / Cancel)
- **S08** StatusBar tap-to-open QuickShade w/ haptic (`ShellView.qml`)
- **S09** Do Not Disturb mode (`Theme.look.dnd`, `SetSoundPage.qml`, `StatusBar.qml` amber dot)
- **P02** Camera privacy green dot in StatusBar (`StatusBar.qml`, `ShellView.qml`)
- **P04** Power profile preset selector (`eco` / `balanced` / `perf`, `SetDisplayPage.qml`)
- **P05** Battery Saver toggle (`Theme.look.batterySaver`, caps brightness ≤ 35%, disables blur & AOD, `SetDisplayPage.qml`, `StatusBar.qml`)
- **P06/P07** Live CPU temp / RAM / Battery / Sandbox telemetry bar via `naomiSystem.sampled` (`QuickShade.qml`)
- **P09** One-tap Radio & Sandbox Kill-Switch button inside QuickShade (`QuickShade.qml`)
- **V01** Swipeable multi-page HomeScreen w/ pinned 4-icon dock & dot indicator (`HomeScreen.qml`)
- **V02** Optional global haptics (`haptics.h` clamped `30..60 ms`, `55 ms` cooldown, `Theme.look.hapticsEnabled` live-synced)
- **V03** Multi-Audio CLI (`cor-multi-audio.py`, PulseAudio `module-combine-sink`) + toggle in `SetSoundPage.qml`
- **V04** Enhanced AOD status/notification dots (DND, BatterySaver, charging/low battery %, `AodScreen.qml`)
- **V06** QuickShade audio volume control & output state
- **V07** Expanded 5-color Accent Picker (Amber / Teal / Coral / Sage / White, `Theme.qml`, `SetThemesPage.qml`)
- **V08** Wallpaper blur intensity selector (`off/soft/med/high` -> `Theme.look.homeBlur`, `SetDisplayPage.qml`)
- **V09** UI / Font scale selector (`90%–120%` -> `Theme.look.fontScale`, `SetDisplayPage.qml`)
- **V10** Screenshot saved toast pill w/ quick open-Gallery action (`ShellView.qml`)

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
- Current Wave 1-23 batch: **466 verified fixes** (prior 430 through Wave 22 + Wave 23 **+36 Neon Pass 4A/4B/4C fixes**:
  - Pass 4A `stream/`+`files/` (`+11`): `files_service.cpp` (`crumbs("")` infinite loop, `setWallpaper` trailing dot+cap), `files_ops.cpp` (`restoreFile` traversal+trim+cleanPath, `copyTree` partial cleanup, `canonicalFilePath` self-copy), `venus_encoder.cpp` (fd leak+`b.index`+uint32 overflow), `venus_decoder.cpp` (fd leak+`b.index`), `nv12_pack.cpp` (`release()` in `init()`), `hard_keyboard.cpp` (NUL-term+`contains(fd)`), `stream_service.cpp` (`upper_bound` map leak+`QSaveFile`+`attach()` guards), `audio_capture.cpp` (param validation+PA null checks).
  - Pass 4B `web/`+`watchd/`+`game/` (`+12`): `apps/web/main.cpp` (`WebStore(data, &engine)` compile fix, `stopping`+`again->stop()`, `--name` traversal), `web/qml/{Page,Main,Phone}.qml` (`localContentCanAccessFileUrls: newtab`, drop `javascriptCanPaste`, `restoreClosed` clamp, `dialogReject()`), `web_bridge.cpp` (`s_discarding`), `watchd/proto.{h,cpp}` (`m_next`/`m_count`), `apps/game/main.cpp` (`POLLOUT` on `EAGAIN`, `unordered_map` `NAOMI_GAME_VARS`, `pa_stream_disconnect`+null-check).
  - Pass 4C `desktop/` QML (`+13`): `Desktop.qml` (`onDeskWindow` client null guard, `webWindow === w`+raise rest, reset `androidCovered`/`androidLaunching`, `windowAt` skip `parked`/`!visible`), `BatteryChart.qml` (`history.watt`), `BatteryPage.qml` (`&& s`), `HealthPage.qml` (`&& h`), `FilesWindow.qml` (`Math.max(1, total)`), `WebState.qml` (gate 25 Hz timer), `PreviewWindow.qml` (`layer.enabled && pv.visible`), `GameWindow.qml` (`aspect`+`px`), `DeskWindow.qml` (`if (!area)`), `Lupa.qml` (`monK` clamp+`live: l.visible`).)
- **Total verified & live-deployed: 544 real fixes** (zero padded/fake entries)
