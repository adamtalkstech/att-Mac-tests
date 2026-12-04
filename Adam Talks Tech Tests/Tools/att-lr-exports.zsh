#!/bin/zsh
# =============================================================================
#  att-lr-exports.zsh  -  Lightroom Classic exports 500 / 200 / 50, back to back (v3, Dec 4 2026: menu click fixed)
# =============================================================================
#  Lightroom times ITSELF: a small Lightroom plugin ("ATT Export Test", in Lightroom Plugin/) exports
#  the first 500, 200 and 50 photos of the open catalog with fixed settings (JPEG 100, full size, sRGB,
#  no sharpening) and clocks each export inside Lightroom. No Return key, no folder watching.
#  This script installs the plugin, starts it (Library > Plug-in Extras), waits, and prints ONE card
#  that auto-logs Export Test 500 / 200 / 50 photos (Main Results).
#
#  LIGHTROOM ORDER (Adam, Dec 4 2026: "previews timing should be the first thing on Lightroom testing"):
#    1. initial previews, by hand: fresh import of the 500 RAWs (Lightroom Test/RAWs, Add, no edits), stock
#       preview settings; stopwatch from clicking Import until the top-left progress bar is completely gone
#    2. THIS script: exports 500 / 200 / 50
#    3. AI Denoise 1 photo, then 50, by hand with a stopwatch
#  BEFORE: Lightroom Classic open with that catalog (500 test RAWs, no edits, previews finished).
#  RUN:   cd ~/Downloads/"Adam Talks Tech Tests"/Tools && zsh att-lr-exports.zsh
#  One Mac at a time running Lightroom. COUNTS="500" for a single run.
#  CARD ONLY:  zsh att-lr-exports.zsh card   (Update Scripts menu 4, or "7 Log Last Lightroom Run")
#    = you clicked the plugin by hand: waits for it to finish if needed, then prints + uploads the card.
# =============================================================================
ATT_STEP=E6
source "${0:A:h}/att-card.zsh" 2>/dev/null || { print "Can't find Tools/att-card.zsh. Run Update Scripts first."; exit 1; }
zmodload zsh/datetime
TOOLS=${0:A:h}; ROOT=${TOOLS:h}
[[ $ROOT == $HOME/Downloads/"Adam Talks Tech Tests" ]] || { print "Run this from ~/Downloads/Adam Talks Tech Tests (the plugin writes its results there)."; exit 1; }
MAC=$(scutil --get ComputerName 2>/dev/null); MAC=${MAC:-$(hostname -s)}
COUNTS=(${=COUNTS:-500 200 50})
STAMP=$(strftime %Y-%m-%d_%H-%M $EPOCHSECONDS)
OUT="$ROOT/Results/$MAC/Lightroom"; mkdir -p "$OUT" "$ROOT/Export"
CARD="$OUT/lr-exports_$STAMP.txt"
RES="$ROOT/Export/att-lr-results.txt"
MODE=${1:-run}
# Nov 30: a run started by hand (results file still growing, no DONE) must never be wiped
if [[ $MODE != card && -s $RES ]] && ! grep -q '^DONE|' "$RES" && (( EPOCHSECONDS - $(stat -f %m "$RES") < 300 )); then
  print "A Lightroom export run is already going (started by hand). Not starting another: waiting for it, then the card."
  MODE=card
fi
if [[ $MODE == card ]]; then
  [[ -s $RES ]] || { print "No Lightroom export results on this Mac yet. Run the test first (menu 2)."; exit 1; }
  [[ -s $ROOT/Export/att-lr-counts.txt ]] && COUNTS=($(<"$ROOT/Export/att-lr-counts.txt"))
  print "Last run started $(sed -n 's/^START|//p' "$RES"). Making its card..."
else
print "LIGHTROOM ORDER: 1) time the initial previews FIRST (fresh import of the 500 RAWs, stock preview settings,"
print "   stopwatch from clicking Import until the top-left bar is completely gone), 2) these exports, 3) AI Denoise 1 + 50."
if [[ -t 0 ]]; then
  read -r "?Previews timed on this Mac already? Press Return to start the exports (Ctrl-C to stop and time previews first). "
fi
print -l $COUNTS > "$ROOT/Export/att-lr-counts.txt"
rm -f "$RES"

LRAPP=$(print -l /Applications/Adobe\ Lightroom\ Classic/*.app(N) /Applications/*Lightroom\ Classic*.app(N) | head -1)
[[ -n $LRAPP ]] || { print "Lightroom Classic isn't installed in /Applications."; exit 1; }
LRPROC="${${LRAPP:t}%.app}"

# 1. Install / update the plugin (Lightroom loads plugins from its Modules folder at launch)
SRC="$ROOT/Lightroom Plugin/ATT Export Test.lrplugin"
DST="$HOME/Library/Application Support/Adobe/Lightroom/Modules/ATT Export Test.lrplugin"
[[ -d $SRC ]] || { print "Missing Lightroom Plugin/ATT Export Test.lrplugin. Run Update Scripts."; exit 1; }
changed=0; diff -rq "$SRC" "$DST" >/dev/null 2>&1 || changed=1
if (( changed )); then
  mkdir -p "${DST:h}"; rm -rf "$DST"; cp -R "$SRC" "$DST"; print "Installed the ATT Export Test plugin."
  if pgrep -xq "$LRPROC"; then
    print "Restarting Lightroom so it loads the plugin (your catalog reopens by itself)..."
    osascript -e "tell application \"$LRPROC\" to quit" >/dev/null 2>&1
    for i in {1..60}; do pgrep -xq "$LRPROC" || break; sleep 1; done
  fi
fi
if ! pgrep -xq "$LRPROC"; then open -a "$LRAPP"; print "Opening Lightroom (it opens your last catalog)..."; sleep 25; fi
print "Waiting for the Mac to cool down and go idle (Lightroom loading the catalog can make this take a few minutes)..."

# 1b. Nov 30: the set stays 497 photos (3 RAW files are empty); undo an earlier fill if there was one
zsh "$TOOLS/att-lr-fill.zsh"

# 2. Cool, quiet Mac (other apps quit, heat back to Nominal), then start the test from the menu (or ask once)
ATT_KEEP="$LRPROC${ATT_KEEP:+,$ATT_KEEP}" att_cooldown   # Nov 30: the Clean vs Loaded test keeps Safari + LM Studio open
print "Starting: File > Plug-in Extras > ATT Export Test (500 / 200 / 50)"
# Nov 30: after a restart Lightroom takes a while to open the catalog; keep trying the menu for up to 3 min
# Dec 4 (Adam: "the Lightroom test still doesnt work with clicking the thing"): the menu path was missing
#  "menu bar item", so the click never worked. Now tries File > Plug-in Extras (there in every module)
#  then Library > Plug-in Extras (Library module only), and says why if macOS blocks the click.
LRERR=""
for try in {1..36}; do
  [[ -s $RES ]] && break   # already started (e.g. clicked by hand): never start a second run
  osascript -e "tell application \"$LRPROC\" to activate" >/dev/null 2>&1; sleep 1
  LRERR=$(osascript 2>&1 >/dev/null <<OSA
tell application "System Events" to tell process "$LRPROC"
  set itemName to "ATT Export Test (500 / 200 / 50)"
  try
    click menu item itemName of menu 1 of menu item "Plug-in Extras" of menu 1 of menu bar item "File" of menu bar 1
  on error
    click menu item itemName of menu 1 of menu item "Plug-in Extras" of menu 1 of menu bar item "Library" of menu bar 1
  end try
end tell
OSA
)
  for i in {1..4}; do [[ -s $RES ]] && break 2; sleep 1; done
done
[[ ! -s $RES && $LRERR == *(-1719|-25211|assistive|not allowed)* ]] && \
  print "** macOS blocked the click: System Settings > Privacy & Security > Accessibility > Terminal ON, then Cmd-Q Terminal and run it again."
if [[ ! -s $RES ]]; then
  afplay /System/Library/Sounds/Sosumi.aiff 2>/dev/null
  print "** Couldn't click the menu. In Lightroom: File > Plug-in Extras > ATT Export Test (500 / 200 / 50)."
  print "   (Plug-in not there? File > Plug-in Manager > Add, pick ${DST/#$HOME/~}.) Waiting..."
  for i in {1..600}; do [[ -s $RES ]] && break; sleep 1; done
fi
[[ -s $RES ]] || { print "The test never started. Nothing logged."; exit 1; }
fi   # end of install/start (skipped in card mode)
print "Running. Hands off Lightroom until the card prints (about 3-4 min on a fast Mac)."

# 3. Wait for DONE (up to 60 min), show progress
t0=$EPOCHSECONDS; seen=0
while ! grep -q '^DONE|' "$RES" 2>/dev/null; do
  n=$(grep -c '^RUN|' "$RES"); (( n > seen )) && { grep '^RUN|' "$RES" | sed -n "${n}p" | awk -F'|' '{printf "  %s photos: %.2f s\n",$2,$3}'; seen=$n; }
  (( EPOCHSECONDS - t0 > 3600 )) && { print "!! Still not done after 60 min."; break; }
  sleep 2
done
whence att_resume_bg >/dev/null && att_resume_bg

fmt() { local s=$1 m; [[ -z $s ]] && { print "?"; return; }; m=$(( ${s%.*} / 60 )); if (( m > 0 )); then printf "%dm %.2fs" $m $(( s - m * 60 )); else printf "%.2fs" $s; fi; }
LRVER=$(sed -n 's/^DONE|//p' "$RES")
NPH=$(sed -n 's/^PHOTOS|//p' "$RES")
{
  att_card_start "Lightroom Classic exports ${(j:/:)COUNTS} (JPEG 100, back to back, Lightroom's own clock)"
  print "Lightroom Classic: ${LRVER:-?}   (other Macs: 16.0)   Photos in catalog: ${NPH:-?}$( [[ -n $(sed -n 's/^ADDED|//p' "$RES") && $(sed -n 's/^ADDED|//p' "$RES") != 0 ]] && print " (added $(sed -n 's/^ADDED|//p' "$RES") missing test photos first)")"
  (( ${NPH:-0} > 497 )) && print "!! The catalog has ${NPH} photos: the test set is 497 on every Mac. Remove the extra photos and rerun before logging."
  grep '^ERROR|' "$RES" | sed 's/^ERROR|/!! /'
  grep -q '^DONE|' "$RES" || print "!! The plugin didn't finish: rerun before logging."
  total=0
  for n in $COUNTS; do
    line=$(grep "^RUN|$n|" "$RES" | tail -1); s=$(print -r -- "$line" | cut -d'|' -f3); f=$(print -r -- "$line" | cut -d'|' -f4)
    if [[ -z $s ]]; then print "!! No time for the $n run."; continue; fi
    printf "  %3s photos:  %-12s (%s files)\n" $n "$(fmt $s)" "$f"
    want=$n; (( n >= 500 && ${NPH:-0} < n && ${NPH:-0} >= n - 5 )) && want=$NPH   # the 500 set is 497 real photos (3 empty files)
    (( f < want )) && print "!! Only $f of $want files for the $n run: rerun before logging."
    (( want != n )) && print "     ($n run = all $want photos in the catalog; 3 of the 500 RAW files are empty and never import, same on every Mac)"
    total=$(( total + s ))
    case $n in
      500) att_log "Main Results" "Export Test 500 photos" "$(fmt $s)" ;;
      200) att_log "Main Results" "200 photos" "$(fmt $s)" ;;
      50)  att_log "Main Results" "50 photos" "$(fmt $s)" ;;
    esac
  done
  print "  Session (all runs): $(fmt $total)"
  att_card_end
} | tee "$CARD"
cp "$RES" "$OUT/lr-exports_${STAMP}_raw.txt" 2>/dev/null
print "Saved: ${CARD/#$HOME/~}"
print "The exported JPGs are in Export/LR-500, LR-200, LR-50 (att-space.zsh clears them)."
afplay /System/Library/Sounds/Glass.aiff 2>/dev/null
