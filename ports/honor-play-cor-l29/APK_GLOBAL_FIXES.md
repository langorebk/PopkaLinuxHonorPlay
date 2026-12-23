# APK Global Fixes & Root-Cause Analysis — Honor Play (`COR-L29`)

## 1. `naomi-sandbox` Fixes (Applied)

Updated `scripts/naomi-sandbox` (synced to `ports/honor-play-cor-l29/scripts/naomi-sandbox`):

- **Sandbox netns DNS (`sync_netns_resolv`):**
  - Previously line 782 had an unimplemented comment (`# Allow DNS resolution inside netns...`). Host `/etc/resolv.conf` on LAN points to RFC1918 router IPs (e.g. `192.168.2.1`), which default-deny `OUTPUT -d 192.168.0.0/16 -j DROP` blocks even when `allow_internet=true` or `allow_dns=true`.
  - Now writes `/etc/netns/<ns>/resolv.conf` (bind-mounted by `ip netns exec` and explicitly bind-mounted read-only onto `/etc/resolv.conf` inside `build_isolated_sh()` in case the host path is a symlink):
    - `allow_dns` or `allow_internet` -> `1.1.1.1`, `8.8.8.8` (`options timeout:2 attempts:2`); adds host non-loopback IPv4 nameservers only if `allow_lan=true`.
    - Both disabled -> comment-only file (`dns_mode="disabled"`) so apps fail fast without leaking or hanging.
  - Enables `/proc/sys/net/ipv4/ip_forward` (`1`) when `need_nat=true` (`MASQUERADE` rule added via `-C`/`-A`, all duplicates deleted on `teardown_firewall()`).
  - Removes `/etc/netns/<ns>` on `teardown_firewall()`.
  - Default-deny preserved unconditionally: IPv4/IPv6 policies `DROP`, cross-sandbox `10.99.0.0/16` dropped before `allow_lan`/`allow_internet`, RFC1918 dropped unless `allow_lan=true`, loopback dropped unless `allow_localhost=true`.
- **Warm keep-alive & zombie/duplicate safety:**
  - Verified in Droiduin `crates/droiduin/src/run.rs:275-280` + `crates/prefix/src/instance.rs`: calling `droiduin run <pkg>` on an already-running package forwards the launch intent via `instance::claim()` (`Instance::Forwarded`) over the app's Unix socket in `data_dir` and returns exit `0`.
  - Previously `naomi-sandbox launch` sent `SIGTERM` to `prev_pid` without waiting and immediately spawned a second `droiduin run` instance, causing cold restarts and races.
  - Added shared `is_zombie(pid)` / `pid_alive(pid)` helpers (used by `read_status`, `kill_sandbox_pgrp`, `launch`, `status`).
  - `launch(pkg, restart=False)` now keeps running `droiduin` / `native_sandbox` apps warm, refreshes firewall/DNS rules idempotently, calls `forward_droiduin_resume()` (no `--log`, doesn't clobber live log/PID), and returns `{"already_running": true, "warm_resume": true, ...}`. Added optional `--restart` flag for clean cold restart (`droiduin stop` + `kill_sandbox_pgrp` wait before spawning).
  - Added `status <pkg>` subcommand returning clean JSON with `state`, `pid_alive`, `netns`, `netns_active`, `resolv_conf`.
  - `stop()` enforces timeouts on `droiduin stop` (`10s`) and resets `pid: 0` cleanly.
- **Hardening & clean JSON:**
  - Replaced manual single-quote interpolation in `build_isolated_sh()` with `shlex.quote()`.
  - Added `conntrack -> state` fallback on `ip6tables` `ESTABLISHED,RELATED` rules.
  - Top-level `main()` catches `(ValueError, FileNotFoundError, RuntimeError, subprocess.CalledProcessError)` and emits a clean single-line stderr message (exit `1`, no traceback) so `SandboxStore` handles errors cleanly and stdout stays pure JSON on success.

---

## 2. Root-Cause Analysis: 3 Known APK Bugs

### Bug A — `Shattered Pixel Dungeon`: `GLSurfaceView` `wl_subsurface` renders at 1/2.75 (`392×796`)

- **Observed log:** `naomi.sbx.surface: ... dest=1080x2202 root=393x851 scale=0.363677 density=2.75` -> child renders at `392×796` physical px with transparency gaps.
- **Exact root cause (VERIFIED in source):** **Double-scaling** between `Main.qml`/`ShellView.qml` and Qt 6.8 `QWaylandQuickItem`'s default subsurface handler:
  1. `shell/app/qml/Main.qml:13-48`: `ShellCompositor` exposes **no `wp_viewporter`** and **no `wp_fractional_scale_v1`**; `WaylandOutput` uses default integer `scaleFactor = 1` while the eglfs `Window` has `devicePixelRatio = 2.75` (`1080/2.75 ≈ 393`, `2340/2.75 ≈ 851`).
  2. Droiduin (`crates/droiduin/src/display/mod.rs:408-421`, `render/mod.rs:1060-1066`, `subsurface.rs:1691-1707`): with `viewporter == None`, both the parent toplevel and the `GLSurfaceView` `wl_subsurface` fall back to `set_buffer_scale((scale / SCALE_DENOM).max(1))` -> `set_buffer_scale(1)` at `scale_120 = 120`, so both surfaces have matching buffer/destination size `1080×2202` in Wayland coordinates.
  3. `shell/app/qml/ShellView.qml:628-655`: `appSurface` (`ShellSurfaceItem`) explicitly sets `width = surface.destinationSize.width` (`1080`), `height = surface.destinationSize.height` (`2202`), and `scale = min(393/1080, (851-appTop)/2202) = 0.363677` (`≈ 1/2.75`).
  4. Because `appSurface` does not install a custom subsurface handler (unlike `AndroidSurface` in `shell/app/android_surface.cpp:107-126`), Qt's default `QWaylandQuickItem::handleSubsurfaceAdded` creates a child `QWaylandQuickItem` whose size is `destinationSize * (output.scaleFactor / devicePixelRatio)` = **`1080/2.75 × 2189/2.75 = 392.7 × 796`**.
  5. That child item **inherits `appSurface.scale = 0.363677`**, scaling it a second time to **`392×796` physical px** (1/2.75 of `1080×2202`).
- **Secondary Droiduin finding:** `crates/droiduin/src/display/subsurface.rs:1704-1706` truncates `(scale / SCALE_DENOM)` instead of rounding when `wp_viewporter` is absent (e.g. `330/120 = 2.75 -> 2`). Draft patch in `patches/droiduin-egl-subsurface-draft.patch`.
- **Recommended primary fix (compositor side, Coordinator-owned files):**
  - **Option 1 (minimal, clean):** Attach a `QWaylandQuickItem` subsurface handler on `appSurface` (or reuse `AndroidSurface`'s `handleSubsurfaceAdded` pattern) that sizes child subsurface items in unscaled `destinationSize` / `surfacePos` (matching `appSurface`), OR sets `child.setScale(1.0 / unit)` when parent `scale != 1`.
  - **Option 2:** Expose `wp_viewporter` (Qt Wayland `Viewporter {}`) in `Main.qml` and keep `appSurface` at logical `393×801` with `scale = 1`, verifying touch coordinate scaling separately (comment at `ShellView.qml:624-627` warns Qt forwards raw touch coords without dividing by `devicePixelRatio`).

### Bug B — `2048` (KorGE): `HeapByteBuffer.put` `IndexOutOfBoundsException` (post-`EglImpl.java` fix)

- **Verified Droiduin source facts:**
  - `framework/src/javax/microedition/khronos/egl/EglImpl.java:141-148`: `eglChooseConfig` already null-guards `num_config`.
  - `framework/src/javax/microedition/khronos/egl/EglImpl.java:199-205`: `eglGetConfigs` **still passes `num_config` without a null-guard** — fixed in `patches/droiduin-egl-subsurface-draft.patch`.
  - `framework/src/droiduin/runtime/DirectBuffers.java:110-127` + `crates/droiduin/src/ndk/pinned_buffers.rs`: Droiduin redirects `ByteBuffer.allocateDirect(capacity)` to a G1-pinned `byte[]` wrapped inside a **`java.nio.HeapByteBuffer`** (tagged with a zero-length `MemorySegment.ofAddress(address)` and `offset = (int)(-address & 7)`). That explains why a KorGE `allocateDirect` buffer throws inside `HeapByteBuffer.put` instead of `DirectByteBuffer.put`.
  - `crates/droiduin/src/natives/gl/args.rs:202-239`: GLES buffer marshalling checks `GetDirectBufferAddress` first (patched by `pinned_buffers.rs`), falling back to `hb` + `offset + pos`.
- **Open diagnostic step (requires live stack trace from phone):** Exact frame/caller inside KorGE's `put(...)` (capacity/offset/limit mismatch vs `DirectBuffers.isDirect` vs `ByteOrder`) is not present in local logs (`<port-root>/out`). Capture full traceback with `droiduin run --verbose --log org.andstatus.game2048` (on device when ready) to pinpoint whether the bad index originates from `DirectBuffers.allocateDirect(0)` / alignment / KorGE `Kmem` view slicing or GL query return length (`EGL`/`glGetIntegerv`).

### Bug C — `Cromite`: `NativeChildProcessService_onCreate` `_exit(0)`

- **Verified Droiduin source facts:**
  - Because `naomi-sandbox` writes `full_access = "true"` into `/userdata/droiduin/data/system/permissions.toml`, `crates/droiduin/src/sandbox/mod.rs:521-528,558-568` enters `unconfined()` with **`Isolation::None`** (not `Isolation::Namespaces`).
  - Therefore `crates/droiduin/src/supervisor.rs:1121-1136` spawns `android:isolatedProcess` children (`SandboxedProcessService` / `PrivilegedProcessService`) using plain `libc::fork()` instead of `clone(CLONE_NEWPID | CLONE_NEWNET | CLONE_NEWIPC | SIGCHLD)`.
  - `crates/droiduin/src/sandbox/syscalls.rs:110-115` still installs `PR_SET_NO_NEW_PRIVS = 1` and the 36-syscall `EPERM` seccomp filter (`mount`, `umount2`, `pivot_root`, `setns`, `userfaultfd`, `bpf`, `perf_event_open`, etc.) via `confine_unsandboxed()` on both main and child processes.
  - `crates/droiduin/src/run.rs:499-504` opens the isolated child's binder fd via `broker::open_as(&prefix, i.uid, &manifest.package)` -> `binder::set_isolated(conn)`.
  - `crates/droiduin/src/supervisor.rs:774-784` `reap()` cleanly uses `waitpid(-1, WNOHANG)` when `pidfd_open` returns `ENOSYS` on Linux 4.9.
- **Likely exit triggers inside `NativeChildProcessService_onCreate` (to confirm with live `--verbose` log):**
  1. `droiduin-system` broker unavailable or rejects/closes `broker::open_as` for the isolated UID inside `naomi-sandbox`'s `mnt_ns`/`netns`.
  2. Chromium's `ChildProcessService` sandbox/seccomp self-check rejects `PR_SET_NO_NEW_PRIVS=1` + missing `CLONE_NEWUSER` / `setns` on Linux 4.9 under `full_access`, or exits cleanly (`_exit(0)`) when the parent service connection closes.
- **Actionable next check (non-destructive, on phone later):** Compare `/run/naomi/sandbox/org.cromite.cromite.log` and `droiduin` `log/org.cromite.cromite.log` for `broker::open_as`, `isolated`, or `SECCOMP` lines; test whether Chromium `--no-sandbox` / `--single-process` flags in Droiduin debug config bypass child exit, or verify `droiduin-system` is alive inside the same prefix before launching Cromite.
