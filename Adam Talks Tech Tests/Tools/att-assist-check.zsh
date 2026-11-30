#!/bin/zsh
# att-assist-check.zsh - can the scripts take over AFTER you open Final Cut / Numbers / Logic by hand? (Nov 30 2026)
# Before building "assist mode" (you open the file, the script does the rest), this checks every piece the
# scripts need from an app you opened yourself. Read-only: it never clicks Share or changes anything.
zmodload zsh/datetime
TOOLS=${0:A:h}; source "$TOOLS/att-ui.zsh"
print "================ ATT assist check ================"
print "FIRST, by hand (any or all of them):"
print "  Final Cut: open the Test Library, double-click 'universal control on mac 3 min' so it's in the timeline"
print "  Numbers:   double-click Memory Test/ATT Stack Test Workbook"
print "  Logic:     open the NewLogicBenchmarkTest project"
read -r "?Press Return when they're open (leave them alone while this runs, ~30 s)... "
ok=0; bad=0
pass() { print "  OK  $*"; (( ++ok )); return 0; }
fail() { print "  !!  $*"; (( ++bad )); return 0; }

print "\nTerminal control (Accessibility):"
[[ $(att_osa_capped 6 'tell application "System Events" to get UI elements enabled') == true ]] && pass "Terminal can click buttons" || fail "Accessibility is OFF for Terminal (System Settings > Privacy & Security > Accessibility)"

print "\nFinal Cut:"
if [[ -n $(att_fcp_pid) ]]; then
  t0=$EPOCHREALTIME; att_fcp_alive && pass "answers the script ($(printf %.1f $(( EPOCHREALTIME - t0 ))) s)" || fail "running but NOT answering the script (frozen or stuck on a box)"
  app=$(att_fcp_proc "Final Cut Pro"); print "      process: $app   memory: $(ps -o rss= -p $(att_fcp_pid) | awk '{printf "%.1f GB", $1/1048576}')"
  w=$(att_osa_capped 8 "tell application \"System Events\" to get name of every window of process \"$app\"")
  [[ -n $w ]] && pass "script can see its windows: $w" || fail "script can't see any Final Cut window"
  att_fcp_has_project "$app" && pass "a project is open in the timeline (Share is enabled)" || fail "no project open in the timeline (Share is greyed out)"
  items=$(att_fcp_share_items "$app")
  [[ $items == *"Apple Devices 4K"*"=true"* && $items =~ "Apple Devices 4K[^,]*=true" ]] && pass "File > Share > Apple Devices 4K is there and enabled (the timed export can run)" || fail "no enabled 'Apple Devices 4K' in File > Share (found: ${items:-nothing})"
else print "  --  not open (skipped)"; fi

print "\nNumbers:"
if pgrep -xq Numbers; then
  t0=$EPOCHREALTIME; r=$(att_osa_capped 10 'tell application "Numbers" to get name of every document')
  if [[ -n $r ]]; then pass "answers the script in $(printf %.1f $(( EPOCHREALTIME - t0 ))) s, open: $r"
  else fail "NOT answering the script after 10 s (frozen like the 32GB at 11:43)"; fi
  print "      memory: $(ps -o rss= -p $(pgrep -x Numbers | head -1) | awk '{printf "%.1f GB", $1/1048576}')"
  t0=$EPOCHREALTIME; r=$(att_osa_capped 15 'tell application "Numbers" to tell sheet 1 of document 1 to count of tables')
  [[ -n $r ]] && pass "can read the workbook ($r tables on sheet 1, $(printf %.1f $(( EPOCHREALTIME - t0 ))) s)" || fail "can't read the workbook (busy or frozen)"
else print "  --  not open (skipped)"; fi

print "\nLogic:"
lp=$(pgrep -x "Logic Pro" || pgrep -f "Logic Pro[^/]*\.app/Contents/MacOS/" | head -1)
if [[ -n $lp ]]; then
  ln=$(att_osa_capped 6 'tell application "System Events" to get name of first process whose bundle identifier starts with "com.apple.logic"')
  w=$(att_osa_capped 8 "tell application \"System Events\" to get name of every window of process \"${ln:-Logic Pro}\"")
  [[ -n $w ]] && pass "script can see its windows: $w" || fail "script can't see any Logic window (process: ${ln:-?})"
  m=$(att_osa_capped 8 "tell application \"System Events\" to tell process \"${ln:-Logic Pro}\" to get name of menu item 1 of menu \"File\" of menu bar 1")
  [[ -n $m ]] && pass "script can use its menus" || fail "script can't reach Logic's menus"
else print "  --  not open (skipped)"; fi

print "\n=================================================="
print "RESULT: $ok OK, $bad problem(s).  PHOTO THIS FOR CLAUDE."
(( bad == 0 && ok > 1 )) && print "Assist mode will work on this Mac: you open the files, the scripts take it from there."
