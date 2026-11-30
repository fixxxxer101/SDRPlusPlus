#!/usr/bin/env python3
"""Generate the SDR++ bandplan + frequency-manager bookmark pack.

Reads frequencies.json (the verified 28630 source dataset sitting next
to this file) and writes, next to it:

  bandplan_28630.json -- one SDR++ bandplan ("Gh0st 28630") whose bands
                         shade the waterfall by service. Band types are
                         SDR++ colour keys; the non-stock types (cb,
                         weather, utility, public_safety) get colours
                         merged into sdrpp_config.json by
                         apply_presets.py.
  bookmarks.json      -- {"lists": {...}} in the exact shape SDR++'s
                         frequency_manager module stores in
                         frequency_manager_config.json: each list is
                         {"showOnWaterfall": true, "bookmarks":
                         {name: {"frequency": Hz, "bandwidth": Hz,
                         "mode": int}}}.

SDR++ radio mode enum (decoder_modules/radio/src/radio_interface.h):
NFM=0, WFM=1, AM=2, DSB=3, USB=4, CW=5, LSB=6, RAW=7.

Bookmarks deliberately EXCLUDE anything the R820T2 dongle cannot hear:
entries below its ~24 MHz floor (AM broadcast locals, the two NDB
beacons) and entries whose name starts with "DEAD" (the NOAA APT
satellites decommissioned in 2025). Those stay on the printed chart
and in frequencies.json -- they are just not bookmarks.
"""

import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
FLOOR_HZ = 24_000_000
MODES = {"NFM": 0, "WFM": 1, "AM": 2, "DSB": 3, "USB": 4, "CW": 5, "LSB": 6, "RAW": 7}

# (name, type, start Hz, end Hz) -- ranges follow the verified dataset.
BANDS = [
    ("AM Broadcast", "broadcast", 530_000, 1_700_000),
    ("NDB Beacons", "aviation", 190_000, 530_000),
    ("CB Radio", "cb", 26_965_000, 27_405_000),
    ("6m Ham", "amateur", 50_000_000, 54_000_000),
    ("FM Broadcast", "broadcast", 88_000_000, 108_000_000),
    ("VOR / ILS Beacons", "aviation", 108_000_000, 118_000_000),
    ("Airband Voice", "aviation", 118_000_000, 137_000_000),
    ("Weather Satellites", "weather", 137_000_000, 138_000_000),
    ("2m Ham", "amateur", 144_000_000, 148_000_000),
    ("MURS", "utility", 151_820_000, 154_600_000),
    ("Marine VHF", "marine", 156_000_000, 162_000_000),
    ("Railroad", "utility", 160_209_000, 161_565_000),
    ("NOAA Weather Radio", "weather", 162_400_000, 162_550_000),
    ("1.25m Ham", "amateur", 219_000_000, 225_000_000),
    ("70cm Ham", "amateur", 420_000_000, 450_000_000),
    ("ISM Sensors 433", "utility", 433_050_000, 434_790_000),
    ("FRS / GMRS (462)", "utility", 462_537_500, 462_737_500),
    ("FRS (467)", "utility", 467_537_500, 467_737_500),
    ("TV (ATSC)", "broadcast", 470_000_000, 608_000_000),
    ("NC VIPER Public Safety", "public_safety", 851_000_000, 869_000_000),
    ("ISM / LoRa 915", "utility", 902_000_000, 928_000_000),
    ("ADS-B Aircraft", "aviation", 1_089_500_000, 1_090_500_000),
]


def hz(mhz):
    return int(round(mhz * 1_000_000))


def make_list(bookmarks):
    return {"showOnWaterfall": True, "bookmarks": bookmarks}


def main():
    data = json.loads((HERE / "frequencies.json").read_text(encoding="utf-8"))
    lists = {}

    for group in data["groups"]:
        gname = group["name"]
        if gname.startswith("AM Radio"):
            continue  # whole group is below the dongle floor -- chart only
        mode = MODES[group["mode"]]
        bookmarks = {}
        for entry in group["entries"]:
            freq = int(entry["freq"])
            name = entry["name"]
            if freq < FLOOR_HZ or name.startswith("DEAD"):
                continue
            bm_mode, bm_bw = mode, int(group["bandwidth"])
            if name.startswith("ADS-B"):
                # Pulse transponders: RAW mode + wide bandwidth is the
                # useful bookmark; decoding itself is dump1090's job.
                bm_mode, bm_bw = MODES["RAW"], 1_500_000
            bookmarks[name] = {"frequency": freq, "bandwidth": bm_bw, "mode": bm_mode}
        if bookmarks:
            lists[gname] = make_list(bookmarks)

    cb_notes = data.get("cb_notes", {})
    cb = {}
    for ch, mhz in data["cb_channels"]:
        label = f"CB Ch {ch:02d} — {mhz:.3f} MHz"
        note = cb_notes.get(str(ch))
        if note:
            label += f" — {note}"
        cb[label] = {"frequency": hz(mhz), "bandwidth": 10_000, "mode": MODES["AM"]}
    lists["CB Radio — All 40 Channels"] = make_list(cb)

    frs = {}
    for ch, mhz in data["frs_gmrs_channels"]:
        label = f"FRS/GMRS Ch {ch:02d} — {mhz:.4f} MHz"
        if ch == 20:
            label += " — unofficial travel / emergency"
        frs[label] = {"frequency": hz(mhz), "bandwidth": 12_500, "mode": MODES["NFM"]}
    lists["FRS / GMRS — All 22 Channels"] = make_list(frs)

    murs = {}
    for ch, mhz in data["murs_channels"]:
        murs[f"MURS Ch {ch} — {mhz:.3f} MHz"] = {
            "frequency": hz(mhz),
            "bandwidth": 12_500,
            "mode": MODES["NFM"],
        }
    lists["MURS — All 5 Channels"] = make_list(murs)

    bandplan = {
        "name": "Gh0st 28630",
        "country_name": "United States (28630 — Granite Falls / Lenoir / Hickory, NC)",
        "country_code": "US",
        "author_name": "Gh0st / Vox",
        "author_url": "https://github.com/fixxxxer101/SDRPlusPlus",
        "bands": [
            {"name": name, "type": btype, "start": start, "end": end}
            for name, btype, start, end in BANDS
        ],
    }

    (HERE / "bookmarks.json").write_text(
        json.dumps({"lists": lists}, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    (HERE / "bandplan_28630.json").write_text(
        json.dumps(bandplan, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    total = sum(len(lst["bookmarks"]) for lst in lists.values())
    print(f"lists: {len(lists)}  bookmarks: {total}  bands: {len(BANDS)}")
    for name, lst in lists.items():
        print(f"  {name}: {len(lst['bookmarks'])}")


if __name__ == "__main__":
    main()
