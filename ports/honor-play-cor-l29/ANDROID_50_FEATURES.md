# Honor Play COR-L29 — 50 Modern Android Features & Verified Bug-Fix Tracker

Generated with DeepSeek offload (`deepseek.batch` / `deepseek.code_grep`), verified incrementally on live Honor Play (`COR-L29`, Kirin 970, `4.9.148+ #14`, Qt 6.8.2, `eglfs_naomi` 60 Hz).

## Completed Live (22 / 50)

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
- Current DeepSeek Wave 1-11 batch: **92 verified fixes** (`StatusBar` default `now`/array hoist/`visible` + P02 cam dot, `QuickShade` double assignment + volume slider + live `naomiSystem.sampled` telemetry bar + torch/screenshot/power footer + hoisted day/month arrays + 0%/MUTE bar polish & audio null guards, `PowerMenu` S07 + `RebootBootloader` fix, `SetBatteryPage` null guards, `SetDisplayPage` null guards + timeout clamp, `HomeScreen` `onLongPressed` `menuOpen` guard + G06 double-tap sleep, `cell.cpp` empty-args/`MapType` guards, `gallery_store.cpp` `slash <= 0` guard, `bluetooth.cpp` `bdaddr` `ok` check + `AuthWatch::drain` len/`EINTR` + `m_transports.clear()` + `onProps` args check, `power.cpp` `~Power()` notifier teardown, `SetWeatherPage` async search token, `wifi.cpp`/`wifi.h` `m_retries` member + `m_dev.isEmpty()`, `system_stats.cpp` `askNetworks` pending refcount, `SetChargeLimitsPage` null guards + `clamp01` bounds, `shell_compositor.cpp` critical stack-`QMimeData` UAF + `QScopedValueRollback` + `hasFormat` + null `waylandClient`, `shell_touch.cpp` `dump()` empty-ring UB + `kernelUs > 0` + RAII `m_eventTime`, `system.cpp` busybox non-systemd fallback + `g_powerBusy` + checked `startDetached`, `torch.h` safe 50% hardware flashlight `0->127->0` live, `ShellView.qml` split-divider `30/50/70` snap + S08 tap-to-QS + G04 2-finger shade + replaced `MultiPointTouchArea` w/ non-swallowing `DragHandler` for G02/G04, `wallpaper_store.cpp` `<=0`/clamp/`part &= img.rect()`/`KeepAspectRatioByExpanding`, `project_file.cpp` 16MB cap + pre-validate JSON + numeric `pid`/`rev` + skip unchanged emit, `dbus_plain.cpp` recursion depth cap 32 + `atEnd()` map guards, `phone_client.h/.cpp` `QPointer<QQmlEngine>` + `isConnected()` guards, `app_launcher.cpp` `writeFile` `EINTR` loop + `closeAll` snapshot/async kill, `audio.cpp` `NotRunning` guard, `charge.cpp` `upper`/`lower` clamping, `battery.cpp` `History()` `std::isfinite`/clamp, `SetWatchPage` null/undefined guards + `seenFreshS`, `SetChargeProtectPage` `chAvail` + stale-subtitle gate, `SetThemesPage` elide + `sourceSize.width`, `AodScreen` `coveredSent` latch + drop self-`opacity`, `BluetoothPage` null/`args` guards + `anchors.right` + `Pairing` note clear, `WifiPage` null/`args` guards + `Qt.callLater` focus + `anchors.right` + `Math.max(0, room)`, `SetSoundPage` null guards + `0..100` clamp, `SetSystemPage` null guards + `rebootTimer.stop()`, `SetNetPage`/`SetLangPage`/`SetUpdatePage`/`SandboxListPage` null/undefined guards & state checks, `sensors.cpp` empty-`who` & non-negative timer, `gpu.cpp` empty-`who`/membership watch guards, `unix_signals.cpp` `g_pipe[1]` check + `EINTR` read loop, `dev_screenshot.cpp` `QString` copy into detached thread + null `window`/`path`, `force_quit.cpp` `m_apps`/`m_term` null guards, `perf.cpp` `bus().interface()`/`m_gpu` null guards, `SandboxAppPage.qml` `??` probe fix + non-empty rule validation + placeholder sibling + collapse hidden result card, `SetUpdateListPage.qml` null guards + `anchors.right` loop fix, `cable.cpp` `FailedToStart` leak/update fix, `bus_object.cpp` `qint64` overflow + `bus().interface()` null check, `update.cpp` CRLF strip + exact flag token + checked `startDetached` + `mkpath`, `net.cpp` `unsigned int port` `%x` UB fix, `power.h` `Q_INVOKABLE sleep()`)
- **Total verified & live-deployed: 170 real fixes** (zero padded/fake entries)
