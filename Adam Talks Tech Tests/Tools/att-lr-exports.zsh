#!/bin/zsh
# =============================================================================
#  att-lr-exports.zsh  -  Lightroom Classic exports 500 / 200 / 50, back to back (v1, Nov 30 2026)
# =============================================================================
#  One command for the whole Lightroom export test (Main Results: "Export Test 500 photos",
#  "200 photos", "50 photos"). It makes an empty folder for each run (Export/LR-500, LR-200,
#  LR-50; anything left in them from an earlier run is moved to _To Delete, which att-space.zsh
#  clears), tells you what to select before each run, times each export with
#  att-export-timer.zsh, and ends with ONE card that auto-logs all three times.
#
#  BEFORE (once per Mac):
#   - Lightroom Classic (same version as the other Macs; the card prints it).
#   - New catalog. Import all 500 RAWs from Adam Talks Tech Tests/Lightroom Test/RAWs with "Add"
#     (don't copy). Let the import and previews finish. No edits.
#   - Export settings: JPEG, quality 100, full size (Resize off), no sharpening, no watermark.
#     Tip: save them as an export preset ("ATT 100 JPG") so each run is the same.
#
#  RUN
#    cd ~/Downloads/"Adam Talks Tech Tests"/Tools && zsh att-lr-exports.zsh
#    COUNTS="500 200 50" is the default; e.g. COUNTS="500" for one run.
#  One Mac at a time running Lightroom (same rule as Puget Bench for Lightroom Classic).
# =============================================================================
ATT_STEP=E6
source "${0:A:h}/att-card.zsh" 2>/dev/null || { print "Can't find Tools/att-card.zsh. Run Update Scripts first."; exit 1; }
zmodload zsh/datetime
TOOLS=${0:A:h}; ROOT=${TOOLS:h}
[[ $ROOT == /Volumes/* ]] && { print "This is on an external drive. Run it from ~/Downloads/Adam Talks Tech Tests."; exit 1; }
MAC=$(scutil --get ComputerName 2>/dev/null); MAC=${MAC:-$(hostname -s)}
COUNTS=(${=COUNTS:-500 200 50})
STAMP=$(strftime %Y-%m-%d_%H-%M $EPOCHSECONDS)
OUT="$ROOT/Results/$MAC/Lightroom"; mkdir -p "$OUT"
CARD="$OUT/lr-exports_$STAMP.txt"
EXCSV="$ROOT/Results/$MAC/Exports/exports.csv"

LRAPP=$(print -l /Applications/Adobe\ Lightroom\ Classic/*.app(N) /Applications/*Lightroom\ Classic*.app(N) | head -1)
LRVER=$( [[ -n $LRAPP ]] && defaults read "$LRAPP/Contents/Info" CFBundleShortVersionString 2>/dev/null )

# Empty folder per run; old JPGs go to _To Delete (att-space.zsh clears it)
for n in $COUNTS; do
  d="$ROOT/Export/LR-$n"; mkdir -p "$d"
  if [[ -n $(print -l "$d"/*(ND)) ]]; then
    mkdir -p "$ROOT/_To Delete/lr-exports-$STAMP"; mv "$d" "$ROOT/_To Delete/lr-exports-$STAMP/LR-$n"; mkdir -p "$d"
    print "Moved the old files in Export/LR-$n to _To Delete (att-space.zsh clears it)."
  fi
done

print "================ ATT Lightroom exports ================"
print "Mac:       $MAC"
print "Lightroom: ${LRVER:-not found in /Applications}"
print "Runs:      ${(j: / :)COUNTS} photos, back to back (no break between)"
print "Before you start: new catalog with the 500 RAWs (Add, no edits), previews finished,"
print "export settings = JPEG quality 100, full size."
print "======================================================="

typeset -A SECS FILES
i=0
for n in $COUNTS; do
  (( i++ ))
  d="$ROOT/Export/LR-$n"
  print "\n---------------- Run $i of ${#COUNTS}: $n photos ----------------"
  case $n in
    500) print "In Lightroom: select ALL 500 photos (Cmd-A in Grid)." ;;
    *)   print "In Lightroom: select the FIRST $n photos (click photo 1, Shift-click photo $n)." ;;
  esac
  print "File > Export, Export To: Specific folder ->  ${d/#$HOME/~}"
  print "   (Put in Subfolder OFF). Then click Export and press Return below at the same moment."
  ATT_STEP_OVERRIDE=1 NOUPLOAD=1 ATT_NOSYNC=1 zsh "$TOOLS/att-export-timer.zsh" "" "Lightroom $n" COUNT=$n FOLDER="$d" || { print "!! Run $i didn't finish (export timer stopped)."; break; }
  row=$(tail -1 "$EXCSV" 2>/dev/null)
  SECS[$n]=$(print -r -- "$row" | awk -F, '{print $5}')
  FILES[$n]=$(print -r -- "$row" | awk -F, '{print $7}')
done

fmt() { local s=$1 m; [[ -z $s ]] && { print "?"; return; }; m=$(( ${s%.*} / 60 )); if (( m > 0 )); then printf "%dm %.2fs" $m $(( s - m * 60 )); else printf "%.2fs" $s; fi; }
{
  att_card_start "Lightroom Classic exports ${(j:/:)COUNTS} (JPEG 100, back to back)"
  print "Lightroom Classic: ${LRVER:-?}   (other Macs: 16.0)"
  total=0
  for n in $COUNTS; do
    s=${SECS[$n]}; f=${FILES[$n]}
    printf "  %3s photos:  %-12s (%s files)\n" $n "$(fmt $s)" "${f:-?}"
    [[ -n $s ]] && total=$(( total + s ))
    [[ -n $f && $f -lt $n ]] && print "!! Only $f of $n files for the $n run: check it, rerun before logging."
    [[ -z $s ]] && print "!! The $n run has no time: rerun before logging."
  done
  print "  Session (all runs): $(fmt $total)"
  for n in $COUNTS; do
    [[ -n ${SECS[$n]} ]] || continue
    case $n in
      500) att_log "Main Results" "Export Test 500 photos" "$(fmt ${SECS[$n]})" ;;
      200) att_log "Main Results" "200 photos" "$(fmt ${SECS[$n]})" ;;
      50)  att_log "Main Results" "50 photos" "$(fmt ${SECS[$n]})" ;;
    esac
  done
  att_card_end
} | tee "$CARD"
print "Saved: ${CARD/#$HOME/~}"
afplay /System/Library/Sounds/Glass.aiff 2>/dev/null
