# Honor Play (COR-L29, Kirin 970) Port & Isolated Android APK Runtime

This fork extends **PopkaLinuxNothingPhone** with:
1. **Honor Play (`COR-L29` / `hi3670`, Mali-G72 MP12)** Halium-9 (`Linux 4.9.148+`, Droidian Debian `aarch64`, Qt 6.8.2, `libhybris`) support:
   - `eglfs_naomi` HWC2 display plugin + `naomid` bridges for EMUI 9.1 vendor HALs (`upowerd`, `sensorfwd`, `droidian-fpd`, `HI6403` + PulseAudio).
   - Memory & flash wear protections (`zram0` 512 MB, read-only vendor/odm/android-rootfs, volatile journald).
2. **Per-app isolated sandbox & default-deny firewall (`scripts/naomi-sandbox` + `SandboxStore`):**
   - Each installed app gets its own Linux `netns`, `veth`, `iptables`/`ip6tables` default-deny `DROP` rules (RFC1918 LAN and cross-sandbox `10.99.0.0/16` blocked by default), `mnt_ns`/`pid_ns`/`ipc_ns`/`uts_ns` isolation, spoofed `hostname`/`machine-id`/`android_id`, private `/sandbox/*` storage, and masked `/dev/video*` & `/dev/snd/pcm*C*`.
   - Manage rules directly from the shell UI (`SandboxAppPage.qml`, `SandboxListPage.qml`).
   - **Desktop icon UX (`HomeScreen.qml`):** single tap launches the app immediately; long-press opens a context popup with **Settings** (firewall/isolation rules) and **Remove** (stops, uninstalls, and deletes sandbox data).
3. **Lightweight ARM64 Android APK runtime (`patches/droiduin-arm64-linux49.patch`):**
   - Minimal 8-file patch enabling `allenguarnes/droiduin` `v0.4.1` (Apache-2.0) to cross-compile and run natively on `aarch64-unknown-linux-gnu` with **Linux 4.9** (no full Android OS, no LXC container, no VM):
     - Dynamic `arm64`/`arm64-v8a` detection in `VMRuntime.java` and `Build.java`.
     - `aarch64` `O_NOFOLLOW` constant in `OsConstants.java`.
     - `/usr/lib/aarch64-linux-gnu` Wayland/EGL library search paths in `wayland_platform.rs`.
     - Linux 4.9 `ENOSYS` fallbacks for `statx`/`mount_of`, `pidfd_open` in `supervisor.rs` (polling `waitpid`), and `sandbox/net/mod.rs`.
     - Allow `("aarch64", "linux")` with warning on kernels `< 5.12` in `doctor/host.rs`.
   - Total deployed footprint: **~217.5 MB** (including native `aarch64` JRE 25 via `jlink`) vs **~1.9 GB** for Waydroid.

## Tested Live Results (Honor Play `COR-L29`, 3.68 GB RAM, Linux 4.9.148+)

| APK | Runtime | Startup | Free RAM | Status |
|---|---|---|---|---|
| `com.darkempire78.opencalculator` 3.2.0 | Droiduin ARM64 + `naomi-sandbox` | 662 ms (JVM 163 ms) | 2,340 MB | **Working** — full-screen 1080×2202, touch input verified (`7+2=9`), default-deny firewall active. |
| `com.shatteredpixel.shatteredpixeldungeon` 4.0.3 | Droiduin ARM64 + `naomi-sandbox` | 793 ms (first frame) | 2,090 MB | **Partially working** — runs on real **Mali-G72 OpenGL ES 3.2**; `GLSurfaceView` `wl_subsurface` currently renders at 1/2.75 scale with transparency gaps under `eglfs_naomi`. |
| `org.cromite.cromite` 153.0.8010.37 | Droiduin ARM64 + `naomi-sandbox` | 458 ms (first draw) | 2,727 MB | **Partial** — loads `libchrome.so`, opens window `"Cromite First Run Experience"`, then exits (`_exit(0)`) at `NativeChildProcessService_onCreate` (works fully under Waydroid fallback). |
| `org.andstatus.game2048` 1.16.4 | Droiduin ARM64 + `naomi-sandbox` | — | — | **Crashes on launch** — `EGL14.eglChooseConfig: num_config == null` (`EglImpl.java:145`). |


## Verified Performance Benchmarks (Honor Play `COR-L29`, 3.68 GB RAM, cold `drop_caches`)

- **Compositor (`naomi-shell`, `eglfs_naomi` @ 60 Hz):** peak **61 FPS**, median **16.66 ms**, p95 **16.67 ms**, max **16.67 ms**.
- **Storage footprint (Waydroid removed, 2.5 GB freed):**
  - `/userdata`: **4.9 GB / 9.8 GB** (53%, **4.3 GB free**).
  - Droiduin ARM64 runtime: **256.7 MB** (`bin` 44.6 MB + native `jre` 77.6 MB + `system` 134.5 MB). `data` holds installed APKs (~680 MB with Cromite 323 MB + games).

| APK | Cold JVM | Activity Resumed / 1st Frame | RAM Delta (vs ~2,929 MB free) | Status |
|---|---|---|---|---|
| `com.darkempire78.opencalculator` 3.2.0 | 535 ms (warm 163 ms) | 1,371 ms (warm 662 ms) | +219 MB (2,709 MB free) | **Working** — full-screen 1080×2202, touch input verified (`7+2=9`). |
| `com.shatteredpixel.shatteredpixeldungeon` 4.0.3 | 621 ms | 980 ms (warm 535 ms / 793 ms 1st frame) | +346 MB (2,583 MB free) | **Partially working** — real **Mali-G72 OpenGL ES 3.2**; `GLSurfaceView` `wl_subsurface` scales at 1/2.75 under `eglfs_naomi`. |
| `org.andstatus.game2048` 1.16.4 | 823 ms | 659 ms | +350 MB (2,579 MB free) | **Partial** — `EglImpl.java` fixed `EGL14.eglChooseConfig`; KorGE later throws `HeapByteBuffer.put` `IndexOutOfBoundsException`. |
| `org.cromite.cromite` 153.0.8010.37 | 640 ms | `libchrome.so` 160 ms / 346 ms 1st draw | +223 MB (2,709 MB free) | **Partial** — opens First Run window, then `_exit(0)` at `NativeChildProcessService_onCreate`. |

## Security & Privacy Notes

- No API keys, tokens, signing keystores, device serial numbers, personal data, downloaded APKs, or proprietary firmware blobs are included in this repository.
- Scripts use placeholders such as `<DEVICE_SERIAL>` or generic USB RNDIS addresses (`192.168.2.15`).
- All desktop-launched APKs run under `naomi-sandbox` with default-deny `iptables DROP` policy unless explicitly enabled per app by the user.

## Credits

- Upstream shell: [PopaSpinka/PopkaLinuxNothingPhone](https://github.com/PopaSpinka/PopkaLinuxNothingPhone)
- Lightweight Android runtime: [allenguarnes/droiduin](https://github.com/allenguarnes/droiduin) (Apache-2.0)
