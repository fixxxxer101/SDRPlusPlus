# SDR++ on the Portable Pi 5 — Gh0st/custom

SDR++ for Clint's two R820T2 / RTL2832U ("cheap blue") RTL-SDR
dongles, installed on the **portable Pi 5** from his fork
`fixxxxer101/SDRPlusPlus`. The laptop already runs stock SDR++;
this is the Pi build, with room to strap Clint's own stuff on top.

## Branch structure (do not break this)

- `master` — clean mirror of upstream `AlexandreRouma/SDRPlusPlus`.
  **Never commit to it.** That is what keeps GitHub's *Sync fork*
  a one-click fast-forward when upstream moves.
- `Gh0st/custom` — everything of Clint's lives here: this `pi/`
  folder, future modules, and the local preset pack when it lands.
  It also carries **one patched upstream file**:
  `decoder_modules/dab_decoder/src/dab_dsp.h` — upstream passes
  `phaseDelta` by value to Volk ≥3.1's `rotator2`, which takes a
  `const lv_32fc_t*`; the patch passes `&phaseDelta`, exactly as
  SDR++'s own core `frequency_xlator.h` does. Without it the DAB
  decoder cannot compile on Debian Trixie (Volk 3.x). The patch is
  marked in the file; if upstream fixes the same line, a future
  merge resolves trivially.

Update flow: Sync fork (`master`) → merge `master` into
`Gh0st/custom` → run the update stub on the Pi.

## First install (one terminal command, once)

The fork is public, so the Pi needs **no key or login** to install:

```sh
curl -fsSL -H "Accept: application/vnd.github.raw+json" "https://api.github.com/repos/fixxxxer101/SDRPlusPlus/contents/pi/install.sh?ref=Gh0st/custom" | bash
```

(That's the GitHub contents API form, on purpose: the branch name
contains a slash, which makes `raw.githubusercontent.com` URLs
intermittently 404. The API takes the branch as an explicit
`?ref=` parameter and is reliable. If a run ever does fail with a
404, just run the same command again.)

After that, everything is desktop icons — no terminal:

- **SDR++** — the radio itself
- **SDR++ Update** — fetches the *current* installer from GitHub
  and rebuilds (see Current Update Logic below)

## What the installer does

`pi/install.sh` is idempotent — and, per Clint's order while the
build is being proven, it **starts from scratch every run**: the
clone is reset `--hard` to the `Gh0st/custom` head (local changes
inside `~/SDRPlusPlus` are discarded — the repo is the source of
truth, not the Pi's copy) and the build directory is wiped before
configuring. No stale objects, no half-configured cache, nothing
carried over between runs. This can be relaxed to incremental
builds once the build is proven right.

1. Checks the platform (arm64, Debian/Raspberry Pi OS codename) and
   picks the right `libvolk` package (`libvolk2-dev` on Bookworm,
   `libvolk-dev` on Trixie and later).
2. Installs a **lean** dependency set (following upstream's own
   `docker_builds/debian_*` lists, minus hardware Clint doesn't
   own) and builds SDR++ from source — there is no official
   arm64 `.deb`, so a source build is the only route on a 64-bit Pi.
3. **Module choices:** RTL-SDR source ON (the dongles), DAB
   decoder ON, new PortAudio sink ON; Airspy / AirspyHF / HackRF /
   PlutoSDR sources OFF. Shorter, cooler build, fewer failure
   points. Flip an option in `install.sh` if hardware is added.
   Note: the DAB decoder needs `libcodec2-dev` (its CMakeLists
   requires codec2, despite upstream's option text saying it has
   no dependencies) — the installer includes it; a full audit of
   every enabled module's requirements on 2026-11-29 confirmed
   codec2 was the only missing package in the lean set.
4. Stops the kernel claiming the dongle as a TV tuner:
   blacklists `dvb_usb_rtl28xxu` / `dvb_usb_v2` / `rtl2832` /
   `rtl2830`, installs a udev rule granting `plugdev` access to
   RTL2832U devices (`0bda:2832/2838/2839`), and adds the user to
   `plugdev`. If the TV driver was already loaded, **reboot before
   first use** — the installer says so when it applies.
5. Clones (or fast-forwards) the fork at `~/SDRPlusPlus`, branch
   `Gh0st/custom`, builds with an install prefix of `/usr/local`,
   and **verifies** afterwards that `bin/sdrpp` and the RTL-SDR
   source module actually landed — it fails loudly if not.
6. Installs the update stub to `~/.local/bin/sdrpp-update` and
   writes the **SDR++** and **SDR++ Update** desktop + menu
   shortcuts.

Build time on the Pi 5 is a while, and it will get warm — that's
the compile, not a fault. Jobs auto-scale down if RAM is tight;
override with `SDRPP_JOBS=N`.

Useful flags: `--dry-run` (print every system/build command, change
nothing except the shortcut files), `--shortcut-only`,
`--jobs N`.

## Current Update Logic

`pi/update.sh` is a permanent generic stub. It contains no install
logic: every run downloads the current `pi/install.sh` from GitHub
(cache-busted, with a marker check before it executes anything)
and runs that. The updater is therefore never one update behind.

## Honest limits of the dongles (established 2026-11-29)

- **FM** 88–108 MHz: excellent, incl. RDS; HD Radio via `nrsc5`
  is a separate app, not part of this build.
- **Airband AM** 118–137 MHz and **CB** 26.965–27.405 MHz: in
  range. CB needs a real antenna — the stock whip is nearly deaf
  at 27 MHz.
- **AM broadcast / shortwave**: below the R820T2's ~24 MHz floor.
  No software in this repo fixes that; it needs an upconverter.
- **TV**: US broadcast is ATSC (6 MHz wide); the dongle sees
  ~2.8 MHz and was made for European DVB-T. It cannot watch US TV.
- **DAB**: no DAB broadcasts in the US. The decoder is built
  anyway (it costs nothing) — HD Radio is the US equivalent.

## Not in this build (yet)

- The local preset pack (FM stations for 28630, NOAA weather,
  CB 1–40 labelled, airband, FRS/GMRS, ham repeaters, Caldwell
  County public safety notes) — a separate piece of work on this
  branch, as config the installer will seed once it exists.
- No automatic sync watcher. Updates happen when Clint taps the
  SDR++ Update icon, per his standing rule.
