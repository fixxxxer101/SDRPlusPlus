#!/bin/bash
# SDRPlusPlus Pi installer -- Gh0st/custom
# Marker: SDRPlusPlus Pi installer (Gh0st/custom)
#
# Installs SDR++ from Clint's fork (fixxxxer101/SDRPlusPlus, branch
# Gh0st/custom) on a 64-bit Raspberry Pi OS / Debian arm64 Pi, built
# from source (there is no official arm64 .deb), lean for RTL-SDR
# dongles (R820T2 / RTL2832U): the sources for hardware Clint does
# not own (Airspy, HackRF, PlutoSDR, SDRPlay, BladeRF, LimeSDR...)
# are turned OFF so the build is shorter, cooler and has fewer
# failure points. The DAB decoder and the PortAudio sink are ON.
#
# Idempotent, and FROM SCRATCH every run (Clint's order, 2026-11-29,
# while the build is being proven): the clone is reset --hard to the
# branch head (local changes inside the clone are discarded) and the
# build directory is wiped, so every run is a clean, reproducible
# build with no stale state masking or causing failures. That is
# also what the update stub (pi/update.sh, installed as
# ~/.local/bin/sdrpp-update) runs, after fetching the CURRENT
# version of this file from GitHub.
#
# The Gh0st 28630 preset pack (pi/presets/) is applied at the end of
# every full install, and can be applied on its own with
# --presets-only (no rebuild): the bandplan file is copied into
# <prefix>/share/sdrpp/bandplans/ and the bookmark lists are MERGED
# into ~/.config/sdrpp (existing user lists preserved, backups made)
# by pi/presets/apply_presets.py.
#
# Usage:
#   bash install.sh [--dry-run] [--shortcut-only] [--presets-only] [--jobs N]
#
# Environment overrides:
#   SDRPP_JOBS=N        parallel build jobs (default: auto)
#   SDRPP_PREFIX=path   install prefix (default: /usr/local)
#   SDRPP_SRC=path      clone location (default: ~/SDRPlusPlus)
#   OS_RELEASE_FILE=    os-release to read (testing only)

set -euo pipefail

BRANCH="Gh0st/custom"
REPO_HTTPS="https://github.com/fixxxxer101/SDRPlusPlus.git"
PREFIX="${SDRPP_PREFIX:-/usr/local}"
SRC_DIR="${SDRPP_SRC:-$HOME/SDRPlusPlus}"
OS_RELEASE_FILE="${OS_RELEASE_FILE:-/etc/os-release}"
DRY_RUN=0
SHORTCUT_ONLY=0
PRESETS_ONLY=0
JOBS="${SDRPP_JOBS:-}"

while [ $# -gt 0 ]; do
    case "$1" in
        --dry-run) DRY_RUN=1 ;;
        --shortcut-only) SHORTCUT_ONLY=1 ;;
        --presets-only) PRESETS_ONLY=1 ;;
        --jobs) shift; JOBS="${1:-}" ;;
        --jobs=*) JOBS="${1#--jobs=}" ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

log() { echo "[sdrpp-pi] $*"; }
warn() { echo "[sdrpp-pi] WARNING: $*" >&2; }

if [ "$(id -u)" -eq 0 ]; then SUDO=""; else SUDO="sudo"; fi
# The USER env var is not guaranteed in every shell (cron, curl|bash, su) -- resolve it
USER_NAME="${USER:-$(id -un)}"

# run <cmd...> -- execute, or just print in dry-run mode
run() {
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[dry-run] $*"
    else
        "$@"
    fi
}

# ------------------------------------------------------------------
# Presets: the Gh0st 28630 pack (bandplan + bookmark lists)
# ------------------------------------------------------------------
PRESET_TMP=""

# fetch_preset_file <repo-path> <dest> -- same reliable contents-API
# form (with raw fallback) the update stub uses for the installer.
fetch_preset_file() {
    local path="$1" dest="$2"
    curl -fsSL -H 'Accept: application/vnd.github.raw+json' \
        "https://api.github.com/repos/fixxxxer101/SDRPlusPlus/contents/$path?ref=$BRANCH" \
        -o "$dest" 2>/dev/null \
    || curl -fsSL "https://raw.githubusercontent.com/fixxxxer101/SDRPlusPlus/$BRANCH/$path" \
        -o "$dest"
}

# resolve_presets_dir -- where the pack files live for this run:
# next to this script (clone), in an existing clone, or fetched fresh
# from GitHub (curl|bash and update-stub runs have no local script dir).
resolve_presets_dir() {
    local script_dir=""
    if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
        script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    fi
    if [ -n "$script_dir" ] && [ -f "$script_dir/presets/bookmarks.json" ]; then
        echo "$script_dir/presets"
        return 0
    fi
    if [ -f "$SRC_DIR/pi/presets/bookmarks.json" ]; then
        echo "$SRC_DIR/pi/presets"
        return 0
    fi
    PRESET_TMP="$(mktemp -d)"
    local f
    for f in bookmarks.json bandplan_28630.json apply_presets.py; do
        if ! fetch_preset_file "pi/presets/$f" "$PRESET_TMP/$f"; then
            echo "[sdrpp-pi] ERROR: could not fetch pi/presets/$f from GitHub" >&2
            return 1
        fi
    done
    echo "$PRESET_TMP"
}

apply_presets() {
    local presets_dir
    presets_dir="$(resolve_presets_dir)" || exit 1
    local bandplan_dest="$PREFIX/share/sdrpp/bandplans"
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[dry-run] $SUDO mkdir -p $bandplan_dest"
        echo "[dry-run] $SUDO cp $presets_dir/bandplan_28630.json $bandplan_dest/gh0st_28630.json"
        echo "[dry-run] python3 $presets_dir/apply_presets.py --pack-dir $presets_dir (merge into ~/.config/sdrpp)"
    else
        $SUDO mkdir -p "$bandplan_dest"
        $SUDO cp "$presets_dir/bandplan_28630.json" "$bandplan_dest/gh0st_28630.json"
        log "Bandplan installed: $bandplan_dest/gh0st_28630.json"
        python3 "$presets_dir/apply_presets.py" --pack-dir "$presets_dir"
        log "Preset pack applied (Gh0st 28630)"
    fi
    if [ -n "$PRESET_TMP" ]; then
        rm -rf "$PRESET_TMP"
        PRESET_TMP=""
    fi
}

# ------------------------------------------------------------------
# Desktop shortcuts (written even in dry-run; harmless, testable)
# ------------------------------------------------------------------
write_desktop_files() {
    local bin="$PREFIX/bin/sdrpp"
    local icon="$PREFIX/share/sdrpp/icons/sdrpp.png"
    local desk_dir="$HOME/Desktop"
    local app_dir="$HOME/.local/share/applications"
    mkdir -p "$desk_dir" "$app_dir"

    cat > "$desk_dir/SDR++.desktop" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=SDR++
Comment=SDR++ (Gh0st/custom build)
Exec=$bin
Icon=$icon
Terminal=false
Categories=HamRadio;Utility;
EOF
    chmod +x "$desk_dir/SDR++.desktop"
    cp "$desk_dir/SDR++.desktop" "$app_dir/sdrpp-ghost.desktop"

    cat > "$desk_dir/SDR++ Update.desktop" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=SDR++ Update
Comment=Fetch the current installer from GitHub and rebuild SDR++
Exec=$HOME/.local/bin/sdrpp-update
Icon=$icon
Terminal=true
Categories=HamRadio;Utility;
EOF
    chmod +x "$desk_dir/SDR++ Update.desktop"
    cp "$desk_dir/SDR++ Update.desktop" "$app_dir/sdrpp-ghost-update.desktop"
    log "Desktop + menu shortcuts written (SDR++, SDR++ Update)"
}

install_update_stub() {
    # The stub is tiny and permanent; its only job is to fetch the
    # CURRENT pi/install.sh from GitHub at run time (Current Update
    # Logic -- never a stale local copy of the installer itself).
    local stub_dir="$HOME/.local/bin"
    mkdir -p "$stub_dir"
    if [ -f "$SRC_DIR/pi/update.sh" ]; then
        run cp "$SRC_DIR/pi/update.sh" "$stub_dir/sdrpp-update"
        run chmod +x "$stub_dir/sdrpp-update"
        log "Update stub installed: $stub_dir/sdrpp-update"
    else
        warn "pi/update.sh not found in the clone; update stub not installed"
    fi
}

if [ "$SHORTCUT_ONLY" -eq 1 ]; then
    write_desktop_files
    log "Shortcut-only mode: done"
    exit 0
fi

if [ "$PRESETS_ONLY" -eq 1 ]; then
    apply_presets
    log "Presets-only mode: done (no rebuild)"
    exit 0
fi

# ------------------------------------------------------------------
# Platform checks
# ------------------------------------------------------------------
ARCH="$(uname -m)"
case "$ARCH" in
    aarch64|arm64) log "Architecture: $ARCH (64-bit ARM, as expected)" ;;
    armv7l|armhf) warn "32-bit ARM OS: the build may work but is not the tested path" ;;
    *) warn "Architecture is $ARCH, not a Pi arm64 -- continuing anyway" ;;
esac

CODENAME=""
if [ -r "$OS_RELEASE_FILE" ]; then
    CODENAME="$(grep -E '^VERSION_CODENAME=' "$OS_RELEASE_FILE" | cut -d= -f2 | tr -d '"' || true)"
fi
# libvolk package name differs: bookworm ships libvolk2, newer ships libvolk
if [ "$CODENAME" = "bookworm" ]; then
    VOLK_PKG="libvolk2-dev"
else
    VOLK_PKG="libvolk-dev"
fi
log "OS codename: ${CODENAME:-unknown} -> volk package: $VOLK_PKG"

# Build jobs: all cores on a well-fed Pi, fewer when RAM is tight
if [ -z "$JOBS" ]; then
    JOBS="$(nproc 2>/dev/null || echo 2)"
    MEM_KB="$(grep -E '^MemTotal:' /proc/meminfo 2>/dev/null | awk '{print $2}' || echo 0)"
    if [ "${MEM_KB:-0}" -gt 0 ] && [ "$MEM_KB" -lt 4000000 ] && [ "$JOBS" -gt 2 ]; then
        JOBS=2
    fi
    if [ "${MEM_KB:-0}" -gt 0 ] && [ "$MEM_KB" -lt 2000000 ]; then
        JOBS=1
    fi
fi
log "Build jobs: $JOBS"

# ------------------------------------------------------------------
# Dependencies (lean, RTL-SDR-focused; list follows upstream's own
# docker_builds/debian_* scripts, minus the hardware Clint lacks)
# ------------------------------------------------------------------
# libcodec2-dev is REQUIRED by the DAB decoder (its CMakeLists does
# pkg_check_modules(codec2 REQUIRED)) even though upstream's option
# text claims the DAB decoder has no dependencies -- found live on
# the Pi, 2026-11-29: cmake died at dab_decoder without it. A full
# audit of every enabled module's CMakeLists that same night found
# codec2 is the ONLY package the lean set was missing.
DEPS="build-essential cmake git pkg-config python3 \
libfftw3-dev libglfw3-dev libglew-dev $VOLK_PKG libzstd-dev libspdlog-dev \
librtaudio-dev portaudio19-dev libcodec2-dev \
librtlsdr-dev rtl-sdr"

log "Installing build/runtime dependencies..."
# shellcheck disable=SC2086
run $SUDO apt-get update
# shellcheck disable=SC2086
run $SUDO apt-get install -y $DEPS

# ------------------------------------------------------------------
# RTL-SDR access: stop the kernel claiming the dongle as a TV tuner
# ------------------------------------------------------------------
BLACKLIST_FILE="/etc/modprobe.d/blacklist-rtlsdr.conf"
BLACKLIST_BODY="blacklist dvb_usb_rtl28xxu
blacklist dvb_usb_v2
blacklist rtl2832
blacklist rtl2830"
if [ "$DRY_RUN" -eq 1 ]; then
    echo "[dry-run] write $BLACKLIST_FILE (dvb_usb_rtl28xxu, dvb_usb_v2, rtl2832, rtl2830)"
    echo "[dry-run] write /etc/udev/rules.d/99-rtlsdr-ghost.rules + udev reload"
    echo "[dry-run] usermod -aG plugdev $USER_NAME"
else
    echo "$BLACKLIST_BODY" | $SUDO tee "$BLACKLIST_FILE" >/dev/null
    cat <<'EOF' | $SUDO tee /etc/udev/rules.d/99-rtlsdr-ghost.rules >/dev/null
# RTL-SDR (RTL2832U) -- grant plugdev access, keep it an SDR
SUBSYSTEM=="usb", ATTRS{idVendor}=="0bda", ATTRS{idProduct}=="2832", MODE="0660", GROUP="plugdev", SYMLINK+="rtl_sdr"
SUBSYSTEM=="usb", ATTRS{idVendor}=="0bda", ATTRS{idProduct}=="2838", MODE="0660", GROUP="plugdev", SYMLINK+="rtl_sdr"
SUBSYSTEM=="usb", ATTRS{idVendor}=="0bda", ATTRS{idProduct}=="2839", MODE="0660", GROUP="plugdev", SYMLINK+="rtl_sdr"
EOF
    $SUDO udevadm control --reload-rules || true
    if ! id -nG "$USER_NAME" | grep -qw plugdev; then
        $SUDO usermod -aG plugdev "$USER_NAME"
        warn "Added $USER_NAME to plugdev -- log out and back in for it to take effect"
    fi
    log "RTL-SDR blacklist + udev rules installed"
fi

REBOOT_NOTE=0
if lsmod 2>/dev/null | grep -q dvb_usb_rtl28xxu; then
    REBOOT_NOTE=1
    warn "The DVB TV driver is currently loaded for the dongle -- reboot (or replug after a reboot) before first use"
fi

# ------------------------------------------------------------------
# Source: Clint's fork, Gh0st/custom branch (public repo, no key
# needed for a read-only clone)
# ------------------------------------------------------------------
if [ -d "$SRC_DIR/.git" ]; then
    log "From scratch: resetting existing clone in $SRC_DIR to origin/$BRANCH (local changes in the clone are discarded)"
    run git -C "$SRC_DIR" fetch origin "$BRANCH"
    run git -C "$SRC_DIR" checkout -f "$BRANCH"
    run git -C "$SRC_DIR" reset --hard "origin/$BRANCH"
else
    log "Cloning $REPO_HTTPS (branch $BRANCH) into $SRC_DIR"
    run git clone -b "$BRANCH" "$REPO_HTTPS" "$SRC_DIR"
fi

# ------------------------------------------------------------------
# Build (lean module set) + install
# ------------------------------------------------------------------
if [ "$DRY_RUN" -eq 1 ]; then
    echo "[dry-run] rm -rf $SRC_DIR/build (from-scratch build)"
    echo "[dry-run] cmake configure in $SRC_DIR/build (prefix $PREFIX, RTL-SDR on; Airspy/HackRF/Pluto off; DAB + PortAudio on)"
    echo "[dry-run] make -j$JOBS && $SUDO make install && $SUDO ldconfig"
else
    log "From scratch: wiping any previous build directory"
    rm -rf "$SRC_DIR/build"
    mkdir -p "$SRC_DIR/build"
    cd "$SRC_DIR/build"
    cmake .. \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$PREFIX" \
        -DOPT_BUILD_AIRSPY_SOURCE=OFF \
        -DOPT_BUILD_AIRSPYHF_SOURCE=OFF \
        -DOPT_BUILD_HACKRF_SOURCE=OFF \
        -DOPT_BUILD_PLUTOSDR_SOURCE=OFF \
        -DOPT_BUILD_NEW_PORTAUDIO_SINK=ON \
        -DOPT_BUILD_DAB_DECODER=ON
    make -j"$JOBS"
    $SUDO make install
    $SUDO ldconfig
fi

# ------------------------------------------------------------------
# Verify the install actually landed (fail loudly, never silently)
# ------------------------------------------------------------------
if [ "$DRY_RUN" -eq 0 ]; then
    if [ ! -x "$PREFIX/bin/sdrpp" ]; then
        echo "[sdrpp-pi] ERROR: $PREFIX/bin/sdrpp missing after install" >&2
        exit 1
    fi
    if ! find "$PREFIX" -name 'rtl_sdr_source*' 2>/dev/null | grep -q .; then
        echo "[sdrpp-pi] ERROR: RTL-SDR source module not found under $PREFIX" >&2
        exit 1
    fi
    log "Verified: $PREFIX/bin/sdrpp + RTL-SDR source module present"
fi

install_update_stub
write_desktop_files
apply_presets

log "DONE -- SDR++ (Gh0st/custom) is installed."
log "Launch it from the SDR++ desktop icon, or run: $PREFIX/bin/sdrpp"
if [ "$REBOOT_NOTE" -eq 1 ] || [ "$DRY_RUN" -eq 1 ]; then
    log "Note: if the dongle was plugged in during install, replug it; if the TV driver was loaded, reboot first."
fi
