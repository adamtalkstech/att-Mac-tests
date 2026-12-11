# ATT SSD Test Suite v1.0

**Dec 10 2026, v1.1 (the full review suite):** the same double-click now also has 6 real copies (the 100GB and 500GB folders in `~/Claude/SSD Test 100` / `SSD Test 500` to the drive, the 100GB set back too, speed every second), 7 small files (9,000 photo-library files, set made once in `~/Claude/SSD Test Small`), 8 camera recording (steady 220 / 500 / 1,000 MB/s for 10 min each, 2-second buffer, counts lost data), 9 review run (1, then 6, 7, 8, about 2.5 hours on a 2TB), 10 iPhone/iPad hand checks and 11 (6, 7, 8 for a drive whose deep test is done). Every question comes at the start and nothing waits after that. v1.2 (Dec 10): no 500GB copy back (Adam: not something we can do regularly); the 100GB set is copied back when the Mac has room. The tester (`att_ssd.c`, built into `~/.att/att_ssd`) now has a version (`att_ssd version` = `ATTSSD 2`) and rebuilds whenever it's old; the P7's first small-files and camera runs used an old build without those commands. v1.3 (Dec 10 evening): a failed camera recording run now puts the tester's own error message on the card instead of just "see errors.log". The recording itself needed no fix: its only error result was the 1:21 PM P7 run on the old tester. v1.4 (Dec 10 night): new 12, everything but the copies: 1, then 7, 8 (same order as 9), then 3 (fuller drive at 75%) last, in one walk-away. No copy folders needed (for the T9, T7 Shield and U34 Bolt on the PROLED). The fuller-drive sequential numbers get their own card line and CSV columns. The new tests live in `att-ssd-extra.zsh`; charts come from `att-ssd-chart.zsh` (per run `chart-*.csv`, plus `Charts/*-compare.csv` and `.svg` with every drive on one chart). Cards carry `SSDLOG | drive | column | value` lines. The card uploads to the Mac Tests sheet's Raw Results like every test, and the SSD sheet's Auto Log tab pulls those lines in by itself (no receiver change); the P7 and P9 rows fill from it. A NOT CLEAN card is left out. Notion "SSD Test Suite (terminal) v1.1" is the reference. The fio script below (`att-ssd-test.zsh`) is the old way and isn't needed any more.

**External drive deep test (Dec 1 2026):** `att-ssd-deep.zsh` (double-click `Double-Click Tests/20 SSD Deep Test (external drive).command`, Run Order step 21). Made for the Samsung P7 vs P9: same tester as the internal SSD test (no fio), writes far past the drive's fast cache with the speed every second, then back-to-back and cache recovery runs. Modes: 1 full deep, 2 deep fill, 3 fuller drive, 4 quick, 5 LED log. Results in `Results/<Mac>/SSD External/`.

**The Mac's own (internal) SSD:** use `att-ssd-internal.zsh` instead (Run Order step 20, Nov 22 2026). No Homebrew or fio; it builds a small tester with the Xcode tools, runs hands-off in about 15-20 minutes and logs into the Mac Tests sheet. This README is for external drives.

You run one script from Terminal. It runs the same tests with the same settings on every drive and saves the results to a CSV.

## One-time setup (per Mac)

1. Install fio: `brew install fio`
2. Optional, for drive temperatures: `brew install smartmontools`. Many USB enclosures won't report a temp, and that's fine.
3. Copy this "SSD Test" folder into the Mac's Downloads.

## Running it

```
zsh ~/Downloads/"SSD Test"/att-ssd-test.zsh
```

It lists your external drives so you can pick one. Then it asks for the drive name, port and cable. At the end it asks whether the drive works with iPhone and iPad, plus any notes.

Full version, with your copy tests:

```
zsh ~/Downloads/"SSD Test"/att-ssd-test.zsh --volume /Volumes/U35 --name "Oyen U35 Bolt Plus 4TB" \
  --source "/path/to/ATT SSD Testset 100GB" --source "/path/to/ATT SSD Testset 500GB"
```

Quick check (1 run, no sustained write, no copies, about 5 minutes):

```
zsh ~/Downloads/"SSD Test"/att-ssd-test.zsh --quick
```

It asks for your password once so it can clear the Mac's file cache between tests. Otherwise the reads would come from RAM and look fake.

## What it tests

| # | Test | What it shows | Sheet column |
|---|------|---------------|--------------|
| 1 | Sequential write + read: 5GB file, 1MB blocks, 3 runs, median logged | Same kind of number as Blackmagic and AJA | Write / Read |
| 2 | Random 4K at QD1 and QD32, 30s each | How snappy it feels for apps, libraries and lots of small files | New |
| 3 | Sustained 500GB write, speed logged every second | Where the fast cache runs out, the speed after that, and heat slowdown in the last minute | New |
| 4 | Real-world copies of your test folders (optional `--readback` copies them back too) | Your 100GB / 500GB transfer times | 100GB / 500GB Transfer |

It also records the host Mac, chip, RAM, macOS version, link speed, port, cable, file system, free space and drive temps.

## Where results go

`Desktop > ATT SSD Tests`
- `att-ssd-results.csv` gets one row per run, every drive, ready to paste into the sheet
- `runs/<date>_<drive>/` holds the summary, raw fio files, and `sustained-per-second.csv`, which is ready to chart (speed over GB written)

## Rules for official runs (so drives compare fairly)

- Use one reference Mac and the same port for every drive. The script logs both.
- Plug it in. Reboot, wait 2 minutes, and close everything else.
- Format the drive APFS and test it mostly empty. Free space gets logged.
- Use the drive's own cable when it comes with one, and log it.
- Keep the same two copy folders for every drive. They need to sit on something faster than the drive being tested, like the internal SSD of a big Mac Studio.
- Don't change the settings at the top of the script. If something has to change, bump `SUITE_VERSION` so old and new rows don't get mixed.
- Laptops: plugged in, lid open.

## Good to know

- fio numbers land close to Blackmagic but not exactly on it. Run Blackmagic once on a drive you already know (like the U34) next to this script so you know the offset before swapping the sheet over.
- On macOS a single test can only use 16 requests at a time, so QD32 runs as 4 jobs x 8.
- The script only writes inside `ATT-SSD-Test` on the drive and deletes it when it finishes, even if you stop it with Control-C. It refuses to run on internal drives.
- Spotlight indexing is turned off on the test drive during the run, then turned back on.
- A TB5 drive takes about 15 minutes total. A slow USB drive that drops to around 300 MB/s after its cache can take 30+ minutes.
- Not yet run on a Mac. The first real run is the test of the Mac-only parts (drive detection, cache clearing, Spotlight, link speed).
