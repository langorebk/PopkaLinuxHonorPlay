#!/bin/sh
# Runtime launcher for PopkaLinuxNothingPhone (naomi-shell + naomid) on Honor Play COR-L29
# Designed to run inside the Droidian 101 chroot (/mnt/r) while keeping 192.168.2.15:23 alive.
set -u

export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export HOME=/root
export XDG_RUNTIME_DIR=/run/xdg
mkdir -p /run/xdg /run/pulse /run/dbus /run/naomid /run/user/32011 /var/lib/upower /var/lib/naomi/state
chmod 700 /run/xdg
chmod 755 /run/pulse

# Process check helper that works across GNU procps and BusyBox ash
is_running() {
    pat="$1"
    if command -v pgrep >/dev/null 2>&1; then
        pgrep -f "$pat" >/dev/null 2>&1
    elif command -v pidof >/dev/null 2>&1; then
        pidof "$(echo "$pat" | tr -d '[]\\' | awk '{print $1}')" >/dev/null 2>&1
    else
        (ps -ef 2>/dev/null || ps) | grep -qE "$pat"
    fi
}

# Cap daemon logs on tmpfs so long uptimes never exhaust RAM
cap_log() {
    f="$1"
    if [ -f "$f" ] && [ "$(wc -c < "$f" 2>/dev/null || echo 0)" -gt 524288 ]; then
        : > "$f"
    fi
}

# 1. Enable zram0 (512 MB compressed RAM swap — zero UFS wear) + low-latency VM tuning
if [ -e /sys/block/zram0/disksize ] && ! grep -q zram0 /proc/swaps 2>/dev/null; then
    echo 536870912 > /sys/block/zram0/disksize 2>/dev/null || true
    mkswap /dev/zram0 >/dev/null 2>&1 && swapon /dev/zram0 2>/dev/null || true
fi
echo 0 > /proc/sys/vm/page-cluster 2>/dev/null || true
echo 60 > /proc/sys/vm/swappiness 2>/dev/null || true
echo 50 > /proc/sys/vm/vfs_cache_pressure 2>/dev/null || true
echo 5 > /proc/sys/vm/dirty_background_ratio 2>/dev/null || true
echo 10 > /proc/sys/vm/dirty_ratio 2>/dev/null || true

# 2. Ensure system D-Bus is running
if [ ! -S /run/dbus/system_bus_socket ]; then
    rm -f /run/dbus/pid
    dbus-daemon --system --fork 2>/dev/null || true
fi

# 2b. Ensure vendor & kernel firmware symlinks (hi1102 Wi-Fi / BT / shared cfg).
# Note: start_popka.sh runs inside the Droidian chroot (/mnt/r), where vendor firmware
# lives at /android/vendor/firmware. The kernel firmware loader runs in the HOST root
# namespace and reads HOST /vendor/firmware, so host /init (outside chroot) should also
# keep /vendor/firmware -> /mnt/r/android/vendor/firmware.
FW_SRC=""
if [ -d /android/vendor/firmware ]; then
    FW_SRC=/android/vendor/firmware
elif [ -d /mnt/r/android/vendor/firmware ]; then
    FW_SRC=/mnt/r/android/vendor/firmware
fi
if [ -n "$FW_SRC" ]; then
    mkdir -p /vendor /lib/firmware 2>/dev/null || true
    if [ ! -e /vendor/firmware ] || [ -L /vendor/firmware ]; then
        [ "$(readlink /vendor/firmware 2>/dev/null || true)" = "$FW_SRC" ] || \
            ln -sfn "$FW_SRC" /vendor/firmware 2>/dev/null || true
    fi
    for fw in wifi_cfg bfgx_and_wifi_cfg cr4_asic.bin CPU_RAM_SCHED.bin CPU_RAM_WBS.bin; do
        if [ -e "$FW_SRC/$fw" ] && { [ ! -e "/lib/firmware/$fw" ] || [ -L "/lib/firmware/$fw" ]; }; then
            [ "$(readlink "/lib/firmware/$fw" 2>/dev/null || true)" = "$FW_SRC/$fw" ] || \
                ln -sfn "$FW_SRC/$fw" "/lib/firmware/$fw" 2>/dev/null || true
        fi
    done
fi

# 3. Ensure Android LXC container is running
if ! lxc-info -n android 2>/dev/null | grep -q RUNNING; then
    lxc-start -n android -l INFO -o /tmp/lxc-android.log 2>/dev/null || true
    for _ in $(seq 1 30); do
        if is_running '[c]omposer@2\.2'; then
            break
        fi
        sleep 1
    done
    sleep 2
fi

# 4. Kirin 970 HWC2 quirk: first composer@2.2 instance ignores presentDisplay (pf=-1, frame_count stuck).
# Restarting composer@2.2 once lets init respawn it cleanly bound to live hisifb0 (141 us AFBC scanout).
if [ ! -f /run/.cor_hwc_restarted ]; then
    COMP_PID=$(pgrep -f '[c]omposer@2\.2' 2>/dev/null | head -n 1 || true)
    if [ -n "${COMP_PID:-}" ]; then
        kill -9 "$COMP_PID" 2>/dev/null || true
        for _ in $(seq 1 15); do
            NEW_PID=$(pgrep -f '[c]omposer@2\.2' 2>/dev/null | head -n 1 || true)
            if [ -n "${NEW_PID:-}" ] && [ "$NEW_PID" != "$COMP_PID" ]; then
                touch /run/.cor_hwc_restarted
                break
            fi
            sleep 0.5
        done
    fi
fi

# 5. Silence verbose vendor HWC logging and ensure panel backlight is on
setprop vendor.debug.hwc_debug 0 2>/dev/null || true
setprop vendor.debug.hwc_dump_en 0 2>/dev/null || true
echo 6500 > /sys/class/leds/lcd_backlight0/brightness 2>/dev/null || true

# 6. Start verified system daemons bridging original EMUI 9.1 vendor HALs
# 6a. UPower (battery %, status, charging history)
if [ -x /usr/libexec/upowerd ] && ! is_running '[u]powerd'; then
    cap_log /tmp/upowerd.log
    /usr/libexec/upowerd >/tmp/upowerd.log 2>&1 &
    sleep 0.5
fi

# 6b. Sensors: sensors@1.0-service -> sensorfwd -> hadess-sensorfw-proxy (ALS, accel, prox, compass)
if [ -x /usr/sbin/sensorfwd ] && ! is_running '[s]ensorfwd'; then
    cap_log /tmp/sensorfwd.log
    /usr/sbin/sensorfwd --systemd --config=/etc/sensorfw/sensord-hybris.conf >/tmp/sensorfwd.log 2>&1 &
    sleep 1
fi
if [ -x /usr/bin/hadess-sensorfw-proxy ] && ! is_running '[h]adess-sensorfw-proxy'; then
    cap_log /tmp/hadess-sensorfw-proxy.log
    /usr/bin/hadess-sensorfw-proxy >/tmp/hadess-sensorfw-proxy.log 2>&1 &
fi

# 6c. Fingerprint: fingerprint@2.1-service -> droidian-fpd (org.droidian.fingerprint)
if [ -x /usr/bin/droidian-fpd ] && ! is_running '[d]roidian-fpd'; then
    cap_log /tmp/droidian-fpd.log
    /usr/bin/droidian-fpd >/tmp/droidian-fpd.log 2>&1 &
fi

# 6d. Audio: apply EMUI 9.1 HI6403 mixer_paths_COR.xml speaker route + PulseAudio ALSA sink/source
if command -v amixer >/dev/null 2>&1 && [ -e /dev/snd/controlC0 ]; then
    for ctl in \
        "PLAY48K SWITCH SWITCH" "DACL MIXER S1L SWITCH" "DACR MIXER S1R SWITCH" \
        "DACL SRC MIXER DSP IF8 SWITCH" "DACR SRC MIXER DSP IF8 SWITCH" \
        "S4 OL SWITCH SWITCH" "S4 OR SWITCH SWITCH"; do
        amixer -c 0 cset "name='$ctl'" 1 >/dev/null 2>&1 || true
    done
    amixer -c 0 cset "name='DACL SRC MUX'" DACL >/dev/null 2>&1 || true
    amixer -c 0 cset "name='DACR SRC MUX'" DACR >/dev/null 2>&1 || true
    amixer -c 0 cset "name='M1L MUX'" DACL_48 >/dev/null 2>&1 || true
    amixer -c 0 cset "name='M1R MUX'" DACR_48 >/dev/null 2>&1 || true
fi
if [ -x /usr/bin/pulseaudio ] && [ -f /etc/pulse/cor-alsa.pa ] && ! pidof pulseaudio >/dev/null 2>&1; then
    cap_log /tmp/pulseaudio.log
    rm -f /run/xdg/pulse/pid /run/pulse/pid 2>/dev/null || true
    /usr/bin/pulseaudio -n -F /etc/pulse/cor-alsa.pa --daemonize=yes --exit-idle-time=-1 --log-target=file:/tmp/pulseaudio.log >/dev/null 2>&1 || true
    for _ in $(seq 1 10); do
        [ -S /run/pulse/native ] && break
        sleep 0.3
    done
    mkdir -p /run/xdg /run/user/32011 /run/naomid
    rm -rf /run/xdg/pulse /run/user/32011/pulse
    ln -sfn /run/pulse /run/xdg/pulse
    ln -sfn /run/pulse /run/user/32011/pulse
    [ -f /root/.config/pulse/cookie ] && cp -f /root/.config/pulse/cookie /run/naomid/pulse-cookie
fi

# 6e. Modem / Telephony: ofonod (real IRadio/slot1 binder bridge)
OFONO_BIN=$(command -v ofonod 2>/dev/null || true)
if [ -n "$OFONO_BIN" ] && [ -x "$OFONO_BIN" ] && ! is_running '[o]fonod'; then
    cap_log /tmp/ofonod.log
    "$OFONO_BIN" -n >/tmp/ofonod.log 2>&1 &
fi

# 6f. Bluetooth (kernel v6 CONFIG_BT_HCIVHCI=y): bluebinder -> hci0 -> BlueZ bluetoothd
if [ -e /dev/vhci ] && [ -x /usr/sbin/bluebinder ]; then
    if ! is_running '[b]luebinder'; then
        cap_log /tmp/bluebinder.log
        /usr/sbin/bluebinder >/tmp/bluebinder.log 2>&1 &
        for _ in $(seq 1 20); do
            [ -e /sys/class/bluetooth/hci0 ] && break
            sleep 0.5
        done
    fi
    command -v hciconfig >/dev/null 2>&1 && hciconfig hci0 up >/dev/null 2>&1 || true
    if [ -x /usr/libexec/bluetooth/bluetoothd ] && ! is_running '[b]luetoothd'; then
        cap_log /tmp/bluetoothd.log
        /usr/libexec/bluetooth/bluetoothd --compat >/tmp/bluetoothd.log 2>&1 &
    fi
fi

# 6g. Wi-Fi (Hi1102): bring interface up safely without starting wpa_supplicant -u!
# On Kirin 970 4.9.148+, wpa_supplicant -u (D-Bus mode, spawned by NetworkManager) hits an
# unkillable kernel R-state spinloop holding nl80211 mutex. Keep wlan0 up for direct iw/wpa_cli;
# opt into NetworkManager only explicitly via COR_ENABLE_NM=1.
NM_BAD=/etc/NetworkManager/conf.d/99-droidian-backend.conf
if [ -L "$NM_BAD" ] && [ ! -e "$NM_BAD" ]; then
    rm -f "$NM_BAD" 2>/dev/null || true
fi
if [ -e /sys/class/net/wlan0 ]; then
    ip link set wlan0 up >/dev/null 2>&1 || true
    if [ "${COR_ENABLE_NM:-0}" = "1" ]; then
        IFIDX=$(cat /sys/class/net/wlan0/ifindex 2>/dev/null || true)
        if [ -n "$IFIDX" ]; then
            mkdir -p /run/udev/data 2>/dev/null || true
            printf "I:1000\nE:ID_NET_DRIVER=hisilicon_hisi_1102\nE:NM_UNMANAGED=0\n" > "/run/udev/data/n$IFIDX" 2>/dev/null || true
        fi
        NM_BIN=$(command -v NetworkManager 2>/dev/null || true)
        if [ -n "$NM_BIN" ] && [ -x "$NM_BIN" ] && ! is_running '[N]etworkManager'; then
            cap_log /tmp/NetworkManager.log
            "$NM_BIN" --no-daemon >/tmp/NetworkManager.log 2>&1 &
        fi
    fi
fi

# 6h. Droiduin Binder broker (enables fast inter-process Android services)
if [ -x /userdata/droiduin/bin/droiduin-system ] && ! is_running '[d]roiduin-system'; then
    cap_log /tmp/droiduin-system.log
    mkdir -p /run/xdg/droiduin && chmod 700 /run/xdg/droiduin
    rm -f /run/xdg/droiduin/system.sock
    XDG_RUNTIME_DIR=/run/xdg DROIDUIN_ROOT=/userdata/droiduin \
        setsid /userdata/droiduin/bin/droiduin-system --socket /run/xdg/droiduin/system.sock >/tmp/droiduin-system.log 2>&1 </dev/null &
fi

# 7. Start naomid on system D-Bus and wait for org.naomi.Phone ownership
BLD=/opt/naomi
if [ -x "$BLD/naomid/naomid" ] && ! pidof naomid >/dev/null 2>&1; then
    "$BLD/naomid/naomid" >/tmp/naomid.log 2>&1 &
    for _ in $(seq 1 20); do
        dbus-send --system --dest=org.freedesktop.DBus --type=method_call --print-reply \
            /org/freedesktop/DBus org.freedesktop.DBus.NameHasOwner string:org.naomi.Phone 2>/dev/null \
            | grep -q "boolean true" && break
        sleep 0.25
    done
fi

# 7b. Hardware volume buttons (/dev/input/event1, hisi_gpio_key) -> org.naomi.Phone.Audio
VOLKEYS=""
for cand in "$BLD/cor-volkeys.py" /usr/local/bin/cor-volkeys.py; do
    if [ -f "$cand" ]; then
        VOLKEYS="$cand"
        break
    fi
done
if [ -n "$VOLKEYS" ] && command -v python3 >/dev/null 2>&1; then
    if ! is_running '[c]or-volkeys\.py'; then
        cap_log /tmp/cor-volkeys.log
        python3 "$VOLKEYS" >/tmp/cor-volkeys.log 2>&1 &
    fi
fi

# 8. Launch PopkaLinux naomi-shell via libhybris HWC2 (eglfs_naomi)
# Note: eglfs_naomi sets logicalDpi() = 160 * NAOMI_DENSITY natively, so do NOT set QT_SCALE_FACTOR=2.75.
export QT_QPA_PLATFORM=eglfs
export QT_QPA_EGLFS_INTEGRATION=eglfs_naomi
export QT_PLUGIN_PATH="$BLD/plugins"
unset QT_SCALE_FACTOR
export NAOMI_REFRESH=60
export NAOMI_DENSITY=2.75
export EGL_PLATFORM=hwcomposer
export QML_NO_TOUCH_COMPRESSION=1
export QT_QPA_UPDATE_IDLE_TIME=0
export NAOMI_FRAMESTATS=1
export QT_QPA_EGLFS_NO_LIBINPUT=1
export QT_QPA_EVDEV_TOUCHSCREEN_PARAMETERS=/dev/input/event5
export QT_QPA_EVDEV_KEYBOARD_PARAMETERS=/dev/input/event2
export QT_QPA_EGLFS_HIDECURSOR=1
export NAOMI_QML="$BLD/app/qml/Main.qml"
export LANG=C.UTF-8
export LC_ALL=C.UTF-8

# Stop any prior test compositor holding HWC2 (TERM -> wait -> KILL)
for proc in phoc phosh-tour naomi-shell; do
    pids=$(pidof "$proc" 2>/dev/null || true)
    [ -n "$pids" ] && kill -TERM $pids 2>/dev/null || true
done
for _ in $(seq 1 10); do
    pidof naomi-shell >/dev/null 2>&1 || break
    sleep 0.2
done
pids=$(pidof naomi-shell 2>/dev/null || true)
[ -n "$pids" ] && kill -KILL $pids 2>/dev/null || true

cd "$BLD/app" || exit 1
exec dbus-run-session "$BLD/app/naomi-shell"
