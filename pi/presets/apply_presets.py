#!/usr/bin/env python3
"""Merge the Gh0st 28630 preset pack into a user's SDR++ config.

Run by pi/install.sh (full installs and --presets-only). Stdlib only.

What it does, in ~/.config/sdrpp (or --config-dir):

  1. frequency_manager_config.json -- the pack's bookmark lists are
     merged in. Lists whose names belong to the pack are replaced
     wholesale (the pack is their source of truth); every OTHER list
     already in the file -- anything the user made themselves -- is
     preserved untouched. The file is backed up first
     (frequency_manager_config.json.bak-<timestamp>).
  2. sdrpp_config.json -- "bandPlan" is set to "Gh0st 28630",
     "bandPlanEnabled" to true, and the pack's extra band colours
     (cb / weather / utility / public_safety) are merged into
     "bandColors" without disturbing existing entries. Backed up
     first the same way. If the file does not exist yet, a minimal
     one is written -- SDR++ layers its own defaults under any keys
     the file does not set.

The bandplan FILE itself (bandplan_28630.json) is installed by
install.sh into <prefix>/share/sdrpp/bandplans/, which needs sudo;
this script only ever touches the user's own config directory.

Exits non-zero if the pack files are missing or unreadable, so the
installer fails loudly instead of half-applying the pack.
"""

import argparse
import json
import shutil
import sys
from datetime import datetime
from pathlib import Path

BANDPLAN_NAME = "Gh0st 28630"
BAND_COLORS = {
    "cb": "#FF8C00FF",             # dark orange
    "weather": "#FFD700FF",        # gold
    "utility": "#9370DBFF",        # medium purple
    "public_safety": "#FF00FFFF",  # magenta
}


def load_json(path):
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def backup(path):
    stamp = datetime.now().strftime("%Y%m%d%H%M%S")
    dest = path.with_name(path.name + f".bak-{stamp}")
    shutil.copy2(path, dest)
    return dest


def write_json_atomic(path, obj):
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_text(json.dumps(obj, indent=4, ensure_ascii=False) + "\n", encoding="utf-8")
    tmp.replace(path)


def main():
    ap = argparse.ArgumentParser(description="Merge the Gh0st 28630 presets into SDR++ config")
    ap.add_argument("--config-dir", default=str(Path.home() / ".config" / "sdrpp"))
    ap.add_argument("--pack-dir", default=str(Path(__file__).resolve().parent))
    args = ap.parse_args()

    config_dir = Path(args.config_dir)
    pack_dir = Path(args.pack_dir)
    bookmarks_path = pack_dir / "bookmarks.json"
    if not bookmarks_path.is_file():
        print(f"[presets] ERROR: pack file missing: {bookmarks_path}", file=sys.stderr)
        return 1
    try:
        pack_lists = load_json(bookmarks_path)["lists"]
    except Exception as exc:  # unreadable pack = fail loudly
        print(f"[presets] ERROR: cannot read {bookmarks_path}: {exc}", file=sys.stderr)
        return 1

    config_dir.mkdir(parents=True, exist_ok=True)

    # --- frequency manager bookmarks: merge, never clobber user lists
    fm_path = config_dir / "frequency_manager_config.json"
    if fm_path.is_file():
        print(f"[presets] backup: {backup(fm_path)}")
        try:
            fm_conf = load_json(fm_path)
        except Exception as exc:
            print(f"[presets] ERROR: existing {fm_path} is not valid JSON ({exc}); "
                  "leaving it alone", file=sys.stderr)
            return 1
    else:
        fm_conf = {"lists": {"General": {"showOnWaterfall": True, "bookmarks": {}}}}
    if not isinstance(fm_conf.get("lists"), dict):
        fm_conf["lists"] = {}
    kept = [name for name in fm_conf["lists"] if name not in pack_lists]
    fm_conf["lists"].update(pack_lists)
    write_json_atomic(fm_path, fm_conf)
    total = sum(len(lst["bookmarks"]) for lst in pack_lists.values())
    print(f"[presets] frequency manager: {len(pack_lists)} pack lists / {total} bookmarks "
          f"merged; preserved user lists: {kept if kept else 'none'}")

    # --- main config: select the bandplan + merge its extra colours
    cfg_path = config_dir / "sdrpp_config.json"
    if cfg_path.is_file():
        print(f"[presets] backup: {backup(cfg_path)}")
        try:
            cfg = load_json(cfg_path)
        except Exception as exc:
            print(f"[presets] ERROR: existing {cfg_path} is not valid JSON ({exc}); "
                  "leaving it alone", file=sys.stderr)
            return 1
    else:
        cfg = {}
    cfg["bandPlan"] = BANDPLAN_NAME
    cfg["bandPlanEnabled"] = True
    colors = cfg.get("bandColors")
    if not isinstance(colors, dict):
        colors = {}
    colors.update(BAND_COLORS)
    cfg["bandColors"] = colors
    write_json_atomic(cfg_path, cfg)
    print(f"[presets] sdrpp config: bandPlan = {BANDPLAN_NAME!r}, bandPlanEnabled = true, "
          f"band colours merged ({', '.join(sorted(BAND_COLORS))})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
