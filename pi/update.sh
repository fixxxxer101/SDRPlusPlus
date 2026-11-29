#!/bin/bash
# SDR++ update stub -- Gh0st/custom (Current Update Logic)
#
# This stub is permanent and tiny on purpose: it NEVER contains the
# install logic itself. Every run fetches the CURRENT pi/install.sh
# from GitHub (branch Gh0st/custom) and executes that, so the update
# logic that runs is always the latest one, never one update behind.
#
# Installed by pi/install.sh as ~/.local/bin/sdrpp-update and run by
# the "SDR++ Update" desktop shortcut. Any arguments are passed
# through to the installer (e.g. sdrpp-update --dry-run).

set -euo pipefail

URL="https://raw.githubusercontent.com/fixxxxer101/SDRPlusPlus/refs/heads/Gh0st/custom/pi/install.sh"

TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

# Cache-busting query so a CDN copy can never serve a stale installer
curl -fsSL -H 'Cache-Control: no-cache' "${URL}?t=$(date +%s)" -o "$TMP"

# Refuse to execute whatever came back unless it is recognisably
# the SDR++ Pi installer
if ! grep -q "SDRPlusPlus Pi installer (Gh0st/custom)" "$TMP"; then
    echo "[sdrpp-update] ERROR: fetched file is not the SDR++ Pi installer; refusing to run it" >&2
    exit 1
fi

exec bash "$TMP" "$@"
