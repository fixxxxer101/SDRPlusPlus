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
#
# Fetch note: the branch name contains a slash (Gh0st/custom), which
# makes raw.githubusercontent.com ref resolution flaky (intermittent
# 404s were observed live on 2026-11-29). The GitHub contents API
# takes the branch as an explicit ?ref= parameter and was 5/5
# reliable in the same test, so it is tried first; the raw URL is
# kept as a fallback. Each is retried before giving up.

set -euo pipefail

API_URL="https://api.github.com/repos/fixxxxer101/SDRPlusPlus/contents/pi/install.sh?ref=Gh0st/custom"
RAW_URL="https://raw.githubusercontent.com/fixxxxer101/SDRPlusPlus/Gh0st/custom/pi/install.sh"

TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

fetch() {
    # $1 = url; any remaining args are passed to curl verbatim
    local url="$1"; shift
    local attempt
    for attempt in 1 2 3; do
        if curl -fsSL -H 'Cache-Control: no-cache' "$@" "$url" -o "$TMP" 2>/dev/null \
           && grep -q "SDRPlusPlus Pi installer (Gh0st/custom)" "$TMP"; then
            return 0
        fi
        sleep 3
    done
    return 1
}

if fetch "$API_URL" -H 'Accept: application/vnd.github.raw+json'; then
    :
elif fetch "$RAW_URL"; then
    :
else
    echo "[sdrpp-update] ERROR: could not fetch the current installer from GitHub; refusing to run anything" >&2
    exit 1
fi

exec bash "$TMP" "$@"
