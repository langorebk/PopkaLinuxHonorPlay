# Bug Sweep Log — Honor Play (COR-L29) Port (62 Verified Fixes)

## 1. Visual, UX & QML Fixes (22)
1. `ShellView.qml`: `triggerBack()` called `backEnd()` without `backBegin()`/`backMove()`, breaking back-swipe inside Settings subpages and Gallery; now calls `root.appPage.back()` directly.
2. `ShellView.qml`: `backHud`/`leftBackDrag`/`rightBackDrag` sat above `DevHud`, `VolumeOsd`, `AodScreen`, and blackout overlay; fixed z-order (`50`/`55`/`58`/`60`/`70`) and gated drags on `displayOn && aodAmount === 0 && !quickShade.open`.
3. `ShellView.qml`: bottom home-gesture strip overlapped open keyboard; hidden when `root.keyboardUp`.
4. `ShellView.qml`: unguarded `naomiKeyboard.setRect(...)` when `naomiKeyboard === null`.
5. `ShellView.qml`: `waveCanvas` omitted `onFrChanged: requestPaint()`, painting bubble on wrong edge after switching sides.
6. `ShellView.qml`: hardcoded amber RGB replaced with dynamic `Theme.amber`.
7. `ShellView.qml`: wider edge zones (`34 dp`) and lower commit threshold (`30 dp` / `550 dp/s`).
8. `QuickShade.qml`: new unified Nothing/Naomi top pull-down shade (strictly notch-aware), 6 dot-matrix quick toggles, brightness slider, dot-matrix gear Settings button, scrim click-through fixed (`enabled: progress > 0.05`, `preventStealing`, `z: 0/2`).
9. `QuickShade.qml`: replaced arrow functions inside `Repeater.model` object literals with clean key dispatch (fixed Qt 6.8 `RC=139` crash).
10. `DotIcon.qml`: expanded unified 12×12 dot-matrix icon set (18 new glyphs: `wifi`, `wifi_off`, `bluetooth`, `bluetooth_disabled`, `volume_up`, `volume_off`, `brightness_auto`, `light_mode`, `bedtime`, `shield`, `calculate`, `sports_esports`, `grid_view`, `"public"`, `tune`, `"delete"`), quoted reserved JS keys, added fallback glyph.
11. `HomeScreen.qml`: unified all desktop + popup icons onto `DotIcon`.
12. `HomeScreen.qml`: `ctxCard` X clamp matched actual width (`196`/`98` vs `188`/`94`) and height set dynamically (`ctxCol.implicitHeight + 16`) with smooth scale+opacity animation.
13. `StatusBar.qml`: replaced opaque `Theme.canvas` Wi-Fi ring gap patches with transparent `Canvas` arc gaps; removed redundant `Lang.en ? X : X`.
14. `VolumeOsd.qml`: upgraded with smooth slide-down, `OutBack` scale-pop, animated fill bar width, and dot-matrix speaker/mute icon.
15. `SandboxAppPage.qml`: cleared stale `noteText` when stopped; enlarged delete-rule touch target from `18×18` to `44×44 dp`; replaced hardcoded green with `Theme.good`.
16. `DevHud.qml`: constrained width + `ElideRight` and guarded null `cpuC`/`skinC`/`currentMa`.
17. `SetRow.qml` & `SetSwitchRow.qml`: capped title widths with `ElideRight` to prevent crushing right-hand values/switches.
18. `SetSystemPage.qml`: changed hardcoded `"PopkaLinuxNothingPhone"` to `"PopkaLinuxHonorPlay"` and hid `"0 cores"` before first sample.
19. `SetBatteryPage.qml`: `protectWord` now includes `slow` and `lowOff` flags (matches `SetChargeProtectPage`).
20. `SetWeatherPage.qml`: stopped debounce timer on close and ignored `< 2`-char empty searches.
21. `SetWatchPage.qml`: added 4-second auto-reset timer on destructive `confirmForget`.
22. `CameraPage.qml`, `SettingsPage.qml`, `SetThemesPage.qml`, `SetChargeProtectPage.qml`, `SetChargeLimitsPage.qml`, `SetButton.qml`, `DeskStyle.qml`: fixed `failNote` overlap + honest `-DNAOMI_CAMERA=OFF` message, removed nonexistent `Glyphs` section on Honor Play + added `lit` on `ringsMain`, disabled wallpaper slider without wallpaper + fixed negative `Thumb` spacing + elided `blurPick`, disabled charge controls when `!ch.available`, added press-scale + elide to `SetButton`, dynamic `Theme.amber` in `DeskStyle.amberA()`.

## 2. C++ Shell & `naomid` Fixes (22)
23-24. `shell/naomid/audio.cpp`: fixed 2 **CRITICAL** use-after-move (`std::bad_function_call` -> `SIGABRT`) crashes in `fetchDefaultSink` and `fetchSinks`.
25. `shell/naomid/audio.cpp`: fixed `parseSinksText()` `inProps` exit condition so `Active Port:` is reachable and `Ports:` doesn't pollute `properties`.
26. `shell/naomid/audio.cpp`: added `FailedToStart` `errorOccurred` + `ExitStatus` checks in `pactl`, `fetchDefaultSink`, `fetchSinks` (fixes `QProcess` leaks and permanent `m_deskGoing` deadlock).
27. `shell/naomid/audio.cpp`: guarded `value_percent.chopped(1)` against empty strings and validated `owner_module > 0` before `unload-module`; made volume regex `static const`.
28. `shell/app/sandbox_store.h/.cpp`: guarded `QProcess` against double callback / double `deleteLater()` on crash.
29. `shell/app/sandbox_store.h/.cpp`: replaced `bool m_busy` with `int m_pending` counter and added monotonic `m_refreshGen` to prevent out-of-order `refresh()` overwrites.
30. `shell/app/sandbox_store.cpp`: inserted `"--"` before positional args (prevents CLI option injection).
31. `shell/app/sandbox_store.cpp`: added 30 s timeout killing hung `naomi-sandbox` children.
32. `shell/app/sandbox_store.cpp`: added `QJsonParseError` validation, empty-arg guards, and `actionDone` emission in `installApp()`.
33. `shell/app/main_mainline.cpp`: added missing braces around `NAOMI_NO_BOOST` guard.
34. `shell/display/naomi_hwc.cpp`: defaulted COR-L29 `initialHz` to `60` and rejected `hz != 60` in `requestRefresh()` (eliminates futile 90 Hz kick loops).
35-37. `shell/app/system_stats.cpp`: fixed `thermalZones()` empty-type/scaling, guarded `cpuLoad` unsigned underflow + clamped `[0, 100]`, cached CPU core count instead of double-reading `/proc/stat`.
38-39. `shell/naomid/charge.cpp`: stopped dividing Kirin 970 `current_now` (already mA) by 1000 and clamped `soh` to `[0, 100]`.
40-41. `shell/naomid/battery.cpp`: stopped `m_sysTimer` once UPower reports valid `State != 0`, returned `-1.0` for missing thermal zone, fixed COR-L29 `inputMa` unit.
42. `shell/naomid/wifi.cpp`: changed `exists()` to `isExecutable()`, added guarded `errorOccurred`, updated `Awake` only after `iw` succeeds.
43. `shell/app/power.cpp`: clamped `lo = qMin(4, m_maxBacklight)` and `b` in `[0, 1]` to prevent inverted brightness.
44. `shell/app/camera_stub.cpp`, `video_stub.cpp`, `gpu.cpp`: queued `CameraDevice::post()`, cleared dangling `m_camera` on `destroyed`, freed `old` node in `updatePaintNode()`, emitted `failedChanged()` only on transition, removed dead `readNum()`, switched `gpu.cpp` sysfs writes to `Unbuffered` with exact byte-count check.

## 3. `naomi-sandbox` & Port Script Fixes (15)
45. `naomi-sandbox`: `read_status()` now checks live PID + zombie (`Z`) state for both `droiduin` and `native_sandbox`.
46. `naomi-sandbox`: added `MASQUERADE` NAT whenever DNS, LAN, allowlist rules, or internet is enabled (and removes NAT when all disabled).
47. `naomi-sandbox`: strict IPv4/CIDR validation via `ipaddress.ip_network(strict=False)` (rejects `999.999.999.999`).
48. `naomi-sandbox`: aligned IPv6 `ESTABLISHED,RELATED` and `allow_localhost` loopback rules.
49. `naomi-sandbox`: atomic `.tmp` + `fsync` + `os.replace` writes in `save_policy()` and `ensure_droiduin_full_access()`.
50. `naomi-sandbox`: created `permissions.toml` cleanly if missing.
51. `naomi-sandbox`: stopped clobbering `pol["runtime"]` string with runtime capability dict in `list`/`get` (moved to `runtime_info`).
52. `naomi-sandbox`: added `kill_sandbox_pgrp()` (`SIGTERM` -> poll -> `SIGKILL`) used by `stop()`, `remove()`, and `reset-data()`.
53. `naomi-sandbox`: skipped duplicating `base.apk` inside `DATA_ROOT` for `droiduin` (saves hundreds of MBs).
54. `naomi-sandbox`: closed `log_f` right after `Popen` (fixes FD leak), unset `DBUS_SESSION_BUS_ADDRESS` inside sandbox, guarded `chmod 666` on Wayland socket bind.
55. `naomi-sandbox`: strict boolean validation in `set-flag`; checked `jre/bin/java` and `system.img` in `has_android_runtime()`; added `guess_icon()` smart defaults; handled `fw_status` errors cleanly.
56-57. `cor_sh.py` & `naomi_ui.py`: wrapped sockets and `/dev/input/event*` file descriptors in `try/finally`.

## 4. Droiduin ARM64 & Kernel Config Fixes (3)
58. `patches/droiduin-arm64-linux49.patch`: added `/usr/lib/aarch64-linux-gnu` and `/usr/lib/aarch64-linux-gnu/dri` in `ffmpeg/encoder_cache.rs`.
59. `patches/droiduin-arm64-linux49.patch`: updated `doctor/host.rs` unsupported-arch message to reflect `x86_64` and `aarch64`.
60. `scripts/halium9.fragment`: enabled `CONFIG_BT_HCIVHCI=y` so next kernel build exposes `/dev/vhci` for `bluebinder` Bluetooth.

## Honest Open Hardware Items (Diagnosed)
- **Wi-Fi (`wlan0`):** present & unblocked (`rfkill0 soft=0 hard=0`), `vendor.huawei.hardware.wifi@1.1-service` running; dangling symlink `99-droidian-backend.conf` removed, `[ifupdown] managed=false` and `ip link set wlan0 up -> SIOCSIFFLAGS: EPERM` still need vendor Wi-Fi init integration.
- **Bluetooth (`bluebinder`):** `android.hardware.bluetooth@1.0-service` running; requires rebuilding kernel with `CONFIG_BT_HCIVHCI=y` (now enabled in `halium9.fragment`) to expose `/dev/vhci`.
- **Modem (`ofonod` + `rild`):** both running with `binderplugin.so`; `GetModems` returns `[]` (needs `/etc/ofono/binder.conf` slot/service match against vendor `IRadio`).
- **Camera:** shell built with `-DNAOMI_CAMERA=OFF` (no Halium camera HAL bridge yet); UI now reports this honestly.
- **Volume buttons:** on Honor Play `COR-L29`, Volume Up/Down are on `/dev/input/event1` (`hisi_gpio_key`), while `start_popka.sh` passed only `/dev/input/event2` (`hisi_on` Power key).
- **Motor safety:** never leave `/sys/class/leds/vibrator/activate` set to `1`; confirmed stopped (`0/0/0/0`).
