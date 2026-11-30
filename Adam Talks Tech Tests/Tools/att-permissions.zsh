#!/bin/zsh
# =============================================================================
#  att-permissions.zsh  -  let Final Cut + Lightroom open the test files in Downloads (v1, Nov 30 2026)
# =============================================================================
#  Why: when a SCRIPT hands Final Cut the Test Library in ~/Downloads (or the Lightroom plugin writes its
#  results there), macOS needs the app to have permission for the Downloads folder. Without it the app
#  just sits there with no window (Final Cut stuck at ~0.1 GB: App RAM / Real Day creator / stacker all
#  skipped Final Cut). Opening the library by hand works because File > Open counts as you choosing it.
#  macOS never lets a script grant this itself, so this opens the right Settings page, shows you the two
#  apps to drag in, then CHECKS that Final Cut now opens the library on its own.
#  Run once per test Mac:  double-click Double-Click Tests/0 Permissions (Final Cut + Lightroom)
# =============================================================================
ROOT=${0:A:h:h}
LIB="$ROOT/Final Cut Test/Test Library rev.fcpbundle"
FCPAPP=$(print -l /Applications/Final\ Cut\ Pro\ Creator\ Studio.app(N) /Applications/Final\ Cut*.app(N) | head -1)
LRAPP=$(print -l /Applications/Adobe\ Lightroom\ Classic/*.app(N) /Applications/*Lightroom\ Classic*.app(N) | head -1)
# Nov 30: Numbers (hung 47 min in App RAM on the 32GB) and Logic open test files from Downloads too
NUMAPP=$(print -l /Applications/Numbers\ Creator\ Studio.app(N) /Applications/Numbers*.app(N) | head -1)
LOGAPP=$(print -l /Applications/Logic\ Pro\ Creator\ Studio.app(N) /Applications/Logic\ Pro*.app(N) | head -1)
print "================ ATT permissions: Final Cut + Lightroom + Numbers + Logic ================"
print "Final Cut:  ${FCPAPP:-not installed}"
print "Lightroom:  ${LRAPP:-not installed}"
print "Numbers:    ${NUMAPP:-not installed}"
print "Logic:      ${LOGAPP:-not installed}"
n=$(print -l /Applications/Final\ Cut*.app(N) | wc -l | tr -d ' ')
(( n > 1 )) && print "!! $n copies of Final Cut in Applications. Keep only Final Cut Pro Creator Studio (the scripts can open the wrong one)."
print "========================================================================"

# Quit both: macOS only applies a new permission when the app starts
for a in "${FCPAPP:t:r}" "${LRAPP:t:r}" "${NUMAPP:t:r}" "${LOGAPP:t:r}"; do
  [[ -n $a ]] && pgrep -xq "$a" && { print "Quitting $a..."; osascript -e "tell application \"$a\" to quit" >/dev/null 2>&1; sleep 5; pkill -x "$a" 2>/dev/null; }
done

print "\n1. Opening System Settings > Privacy & Security > Full Disk Access."
print "2. Finder shows Final Cut, Lightroom, Numbers and Logic: DRAG each one into that list (or click +, pick it),"
print "   and make sure every switch is ON. (Type your password if it asks.)"
open "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
sleep 2
[[ -n $FCPAPP ]] && open -R "$FCPAPP"
[[ -n $LRAPP ]] && { sleep 1; open -R "$LRAPP"; }
[[ -n $NUMAPP ]] && { sleep 1; open -R "$NUMAPP"; }
[[ -n $LOGAPP ]] && { sleep 1; open -R "$LOGAPP"; }
print ""
read -r "?Press Return when they are all ON in Full Disk Access... "

# Check: does Final Cut open the library the way the scripts do?
if [[ -n $FCPAPP && -e $LIB ]]; then
  print "\nChecking: opening the Test Library in Final Cut the way the tests do (up to 90 s, hands off)..."
  rm -rf "$LIB/.lock" "$LIB/.lock-info" "$LIB/.lock-dir" 2>/dev/null
  open -a "$FCPAPP" "$LIB"
  proc=""; ok=0
  for i in {1..45}; do
    sleep 2
    proc=$(osascript -e 'tell application "System Events" to get name of first process whose bundle identifier starts with "com.apple.FinalCut"' 2>/dev/null)
    [[ -n $proc ]] || continue
    w=$(osascript -e "tell application \"System Events\" to count windows of process \"$proc\"" 2>/dev/null)
    mb=$(ps -o rss= -p $(pgrep -f "Final Cut[^/]*\.app/Contents/MacOS/" | head -1) 2>/dev/null | awk '{printf "%d", $1/1024}')
    (( ${w:-0} > 0 && ${mb:-0} > 400 )) && { ok=1; break; }
  done
  if (( ok )); then
    print "OK: Final Cut opened the library by itself (${mb} MB, window up). The Final Cut tests should work on this Mac now."
    print "   (If the 3-min project isn't in the timeline, double-click 'universal control on mac 3 min' once, then quit.)"
  else
    print "!! Final Cut still didn't come up by itself (${mb:-?} MB, ${w:-0} windows)."
    print "   Look at the screen: is there a box waiting (sign-in, update library, 'allow access')? Photo it for Claude."
  fi
else
  print "\n(Final Cut or the Test Library isn't on this Mac, so Final Cut wasn't checked.)"
fi
print "\nLightroom: double-click '2 Lightroom Exports 500-200-50' to confirm the plugin can write its results now."
