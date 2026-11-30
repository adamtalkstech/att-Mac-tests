#!/bin/zsh
source "${0:A:h:h}/Tools/att-card.zsh" 2>/dev/null || source "${0:A:h}/att-card.zsh" 2>/dev/null || { att_card_start() { print "\n===== $* ====="; }; att_card_end() { :; }; att_cooldown() { :; }; }
# =============================================================================
#  att-puget.zsh  -  Puget Bench for Creators helper (v1.2, Nov 20 2026)
# =============================================================================
#  Puget Bench keeps its test files in
#     ~/Library/Application Support/com.puget.benchmark/  (assets + benchmarks)
#  Puget's user guide says to copy those two folders to the other Mac so it
#  doesn't download them again. This does that, applies the press license,
#  and runs the benchmarks from Terminal with results saved to the test folder.
#
#  Lives in: Adam Talks Tech Tests/Puget Test   (assets go in Puget Test/Assets)
#
#  zsh att-puget.zsh save      once, on the Mac that downloaded the assets
#                               (open Puget, let it download each benchmark's
#                               assets first) -> copies them to the LaCie
#  zsh att-puget.zsh load      on each test Mac (Puget installed, quit) ->
#                               copies the assets from the LaCie into Puget
#  zsh att-puget.zsh collect   copies every Puget result CSV on this Mac (app or
#                               script runs) to Results/<Mac>/Puget and to the drive
#  zsh att-puget.zsh license   applies the press key from LICENSES - keep private.txt
#  zsh att-puget.zsh run "Photoshop"   runs one benchmark, Standard preset
#     (v1.1: run copies the test files in from the drive by itself if this Mac
#      is missing them, and saves new ones back to the drive after a good run)
#     apps: "Photoshop" "Premiere Pro" "After Effects" "Lightroom Classic" "DaVinci Resolve"
#     zsh att-puget.zsh run all        runs all five, one after another
#     PRESET=Extended zsh att-puget.zsh run "Lightroom Classic"   (masking/AI tests)
#
#  Results: Adam Talks Tech Tests/Results/<Mac name>/Puget/<app>_<date>.csv
#  Rules: name it in full on screen ("Puget Bench for Photoshop") and link
#  Puget Systems in written content. Cool start before Lightroom. After Effects:
#  run it twice and log the 2nd. Resolve: Super Scale under ~5 fps = rerun.
# =============================================================================

NAME="Adam Talks Tech Tests"
HERE=${0:A:h}
ROOT=$HERE
while [[ $ROOT != / && ${ROOT:t} != $NAME ]]; do ROOT=${ROOT:h}; done
[[ $ROOT == / ]] && ROOT=$HERE
MACNAME=$(scutil --get ComputerName 2>/dev/null); MACNAME=${MACNAME:-$(hostname -s)}
LOCAL="$HOME/Library/Application Support/com.puget.benchmark"
APP="/Applications/PugetBench for Creators.app/Contents/MacOS/PugetBench for Creators"
PRESET=${PRESET:-Standard}

# Asset copy: "Assets" next to this script if it has them (folder dragged into
# ~/Downloads), otherwise the copy on a plugged-in test drive.
LACIE=""
[[ -d "$HERE/Assets/assets" ]] && LACIE="$HERE/Assets"
[[ -z $LACIE ]] && for d in /Volumes/*/"$NAME"/"Puget Test"(N/); do LACIE="$d/Assets"; break; done
DRIVE=""   # a plugged-in drive's Puget Test/Assets (for auto-save)
for d in /Volumes/*/"$NAME"/"Puget Test"(N/); do DRIVE="$d/Assets"; break; done
has_files() { [[ -n "$(print -l "$1"/**/*(N.[1]))" ]]; }

# Before a run: make sure this Mac has Puget's test files.
ensure_assets() {
  if has_files "$LOCAL/assets"; then
    if [[ -n $LACIE ]] && has_files "$LACIE/assets"; then   # top up anything missing
      mkdir -p "$LOCAL"
      for f in assets benchmarks; do
        [[ -d "$LACIE/$f" ]] && rsync -a --ignore-existing "$LACIE/$f/" "$LOCAL/$f/" 2>/dev/null
      done
    fi
    return 0
  fi
  if [[ -n $LACIE ]] && has_files "$LACIE/assets"; then
    puget_running && { print "Quit Puget Bench first."; return 1; }
    print "Copying Puget's test files from $LACIE ($(size_gb "$LACIE") GB)..."
    mkdir -p "$LOCAL"
    for f in assets benchmarks; do
      [[ -d "$LACIE/$f" ]] && { ditto "$LACIE/$f" "$LOCAL/$f" || { print "!! Copy failed: $f"; return 1; }; }
    done
    return 0
  fi
  att_card_start "PUGET NEEDS ITS TEST FILES FIRST"
  print "This Mac has no Puget test files, and no test drive has a copy yet."
  print "1. Open PugetBench for Creators"
  print "2. Click each app you'll test (DaVinci Resolve, Lightroom Classic, ...)"
  print "   and let it download the assets. Wait for every download to finish."
  print "3. Quit Puget, plug in a test drive, and run this same command again."
  print "   After the first good run the files are saved to the drive automatically."
  att_card_end
  return 1
}

# After a good run: save any new test files to the plugged-in drive.
save_assets() {
  [[ -n $DRIVE ]] && has_files "$LOCAL/assets" || return 0
  print "Saving Puget's test files to the drive for the next Macs (only what's new)..."
  mkdir -p "$DRIVE"
  for f in assets benchmarks; do
    [[ -d "$LOCAL/$f" ]] && rsync -a --ignore-existing "$LOCAL/$f/" "$DRIVE/$f/" 2>/dev/null
  done
}

size_gb() { du -sk "$1" 2>/dev/null | awk '{printf "%.1f", $1/1048576}'; }
puget_running() { pgrep -fq "PugetBench for Creators"; }
puget_key() {
  local lic=$(print -l "$ROOT/_Read Me First/LICENSES - keep private.txt"(N.) /Volumes/*/"$NAME"/"_Read Me First"/"LICENSES - keep private.txt"(N.) | head -1)
  awk '/PUGET BENCH/{f=1} f&&/Key:/{print $2; exit}' "$lic" 2>/dev/null
}

case ${1:-} in
  save)
    [[ -n $LACIE ]] || { print "Plug in the LaCie (needs $NAME/Puget Test on it)."; exit 1; }
    for f in assets benchmarks; do
      [[ -d "$LOCAL/$f" ]] || { print "No $f folder in $LOCAL. Open Puget and download the assets first."; exit 1; }
    done
    puget_running && { print "Quit Puget Bench first."; exit 1; }
    mkdir -p "$LACIE"
    for f in assets benchmarks; do
      print "Copying $f ($(size_gb "$LOCAL/$f") GB) to the LaCie..."
      ditto "$LOCAL/$f" "$LACIE/$f" || { print "!! Copy failed: $f"; exit 1; }
    done
    print "Saved to: $LACIE"
    ;;
  load)
    [[ -n $LACIE && -d "$LACIE/assets" ]] || { print "No Puget assets on the LaCie yet. Run 'save' on the Mac that has them."; exit 1; }
    [[ -x $APP ]] || { print "Install PugetBench for Creators first (Apps & Installers)."; exit 1; }
    puget_running && { print "Quit Puget Bench first."; exit 1; }
    need=$(du -sk "$LACIE" | awk '{print $1}'); have=$(df -k "$HOME" | awk 'NR==2{print $4}')
    (( have - need < 30 * 1048576 )) && { print "Not enough room: needs $(size_gb "$LACIE") GB and keeps 30GB spare."; exit 1; }
    mkdir -p "$LOCAL"
    for f in assets benchmarks; do
      print "Copying $f ($(size_gb "$LACIE/$f") GB) into Puget on this Mac..."
      ditto "$LACIE/$f" "$LOCAL/$f" || { print "!! Copy failed: $f"; exit 1; }
    done
    print "Done. Open Puget: the benchmarks should show as ready, with no downloads."
    ;;
  license)
    [[ -x $APP ]] || { print "Install PugetBench for Creators first."; exit 1; }
    KEY=$(puget_key)
    [[ -n $KEY ]] || { print "Couldn't read the Puget key from the LICENSES file. Paste it in Puget > Settings > License instead."; exit 1; }
    "$APP" --license "$KEY" && touch "$HOME/.att-puget-licensed" && print "Puget press license applied on this Mac."
    ;;
  run)
    [[ -x $APP ]] || { print "Install PugetBench for Creators first."; exit 1; }
    shift
    typeset -a apps
    if [[ ${1:-} == all ]]; then apps=("Lightroom Classic" "Photoshop" "Premiere Pro" "After Effects" "DaVinci Resolve")
    else apps=("$@"); fi
    (( ${#apps} )) || { print 'Which app? e.g. zsh att-puget.zsh run "Photoshop"  (or: run all)'; exit 1; }
    # Puget: --license can't be combined with other arguments, so apply it once
    # per Mac on its own (marker file), then run without it.
    if [[ ! -e $HOME/.att-puget-licensed ]]; then
      KEY=$(puget_key)
      if [[ -n $KEY ]]; then
        "$APP" --license "$KEY" >/dev/null 2>&1 && touch "$HOME/.att-puget-licensed"
      fi
    fi
    ensure_assets || exit 1
    OUT="$ROOT/Results/$MACNAME/Puget"; mkdir -p "$OUT"
    for a in $apps; do
      f="$OUT/${a// /-}_${PRESET}_$(date +%Y-%m-%d_%H%M).csv"
      att_cooldown
      print "\n=== Puget Bench for $a ($PRESET) on $MACNAME ==="
      print "(First run of this app on this Mac? macOS may ask for your password. Type it.)"
      touch "$TMPDIR/att-puget-start"
      "$APP" --app "$a" --preset "$PRESET" --rerun_count 1 2>&1 | tee "$OUT/${f:t:r}_console.txt"
      # newest CSV Puget wrote during this run
      # Puget prints "CSV has been saved to: <path>" (path has spaces, so read it whole)
      newest=$(grep -o 'CSV has been saved to: .*' "$OUT/${f:t:r}_console.txt" | tail -1 | sed 's/^CSV has been saved to: //; s/[[:space:]]*$//')
      [[ -f $newest ]] || newest=$(print -l "$LOCAL"/csv/*.csv(N.om[1]) "$LOCAL"/**/*.csv(N.om[1]) | head -1)
      [[ -n $newest && $newest -nt "$TMPDIR/att-puget-start" ]] || newest=""
      [[ -n $newest ]] && cp -p "$newest" "$f"
      if [[ -s $f ]]; then
        save_assets
        att_card_start "Puget Bench for $a ($PRESET)"
        grep -iE 'Overall Score' "$OUT/${f:t:r}_console.txt" | tail -1
        grep -iE 'score|version|error' "$f" | head -30 | cut -c1-120
        print "File: ${f:t}"
        att_card_end
      else
        att_card_start "Puget Bench for $a: NO RESULT"
        print "Puget didn't write a result. Last lines from Puget:"
        tail -8 "$OUT/${f:t:r}_console.txt" | cut -c1-120
        print "If it mentions a license: zsh att-puget.zsh license, then run again."
        print "Otherwise run this app once from the Puget app, then use Terminal again."
        att_card_end
      fi
    done
    print "\nSend Claude the result files (or just say they're done; they're in Results/$MACNAME/Puget)."
    ;;
  collect)
    # Gather every Puget result CSV on this Mac (app runs and script runs) and
    # copy them to Results/<Mac>/Puget here and on every plugged-in test drive.
    OUT="$ROOT/Results/$MACNAME/Puget"; mkdir -p "$OUT"
    typeset -a found dests
    while IFS= read -r f; do found+=("$f"); done < <(
      find "$LOCAL" "$HOME/Documents" "$HOME/Desktop" "$HOME/Downloads" \
           "$HOME/Library/Application Support/PugetBench for Creators" \
           -maxdepth 6 -iname '*.csv' -not -path "*/Results/*" 2>/dev/null |
      while IFS= read -r f; do
        [[ $f == *[Pp]uget* ]] && { print -r -- "$f"; continue; }
        head -c 4000 "$f" 2>/dev/null | grep -qi 'puget' && print -r -- "$f"
      done)
    print "Found ${#found} Puget CSV(s) outside the Results folder."
    for f in $found; do
      # Nov 30: plain cp (new file time), so the upload's "newer than last upload" check picks it up
      [[ -e "$OUT/${f:t}" ]] || { cp "$f" "$OUT/" && print "  + ${f:t}"; }
    done
    dests=(/Volumes/*/"$NAME"(N/))
    (( ${#dests} )) || print "No test drive plugged in, so they're only in $OUT"
    for d in $dests; do
      mkdir -p "$d/Results/$MACNAME/Puget"
      rsync -a --ignore-existing "$OUT/" "$d/Results/$MACNAME/Puget/" && print "Copied to ${d:h:t}: Results/$MACNAME/Puget"
    done
    att_card_start "PUGET CSVs on $MACNAME"
    ls -1t "$OUT" | head -20
    att_card_end
    ;;
  *) print 'Usage: zsh att-puget.zsh save | load | license | run "App" | run all | collect'; exit 1 ;;
esac
