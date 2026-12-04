# att-ui.zsh - hands-off helpers for tests that drive apps (sourced, Nov 20 2026)
# Numbers: knows when a document has opened (Numbers is scriptable).
# Final Cut: knows when the library is open, clicks "Update" on an old library,
# and clicks File > Share > Apple Devices 4K > Next > Save into a folder.
# Needs Terminal allowed in System Settings > Privacy & Security > Accessibility
# (att_ui_setup asks once, at the START of a test, never in the middle).
zmodload zsh/datetime

ATT_UI_DIR=${${(%):-%x}:A:h}   # this file's folder (Tools)
att_say() { print "  ** $*"; say -v Samantha "$*" >/dev/null 2>&1 & }

att_ui_setup() {   # call before the timed part. Returns 0 when UI control works.
  local ok
  ok=$(osascript -e 'tell application "System Events" to get UI elements enabled' 2>/dev/null)
  if [[ $ok != true ]]; then
    print "\nONE-TIME SETUP: let Terminal click buttons for you (so you don't have to mid-test)."
    print "  System Settings > Privacy & Security > Accessibility > turn ON Terminal"
    print "  (if Terminal isn't listed, click + and add Applications/Utilities/Terminal)."
    open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
    print -n "  Waiting for it (no need to press anything)"
    for i in {1..200}; do ok=$(osascript -e 'tell application "System Events" to get UI elements enabled' 2>/dev/null); [[ $ok == true ]] && break; print -n "."; sleep 3; done; print ""
    [[ $ok == true ]] || { print "  Still off. At export time the test will ask you to do File > Share > Apple Devices 4K yourself (not Export File), saved to the Export folder."; return 1; }
  fi
  # Trigger the "Terminal wants to control Numbers" prompt now instead of mid-test
  osascript -e 'tell application "Numbers" to launch' >/dev/null 2>&1
  osascript -e 'tell application "Numbers" to count documents' >/dev/null 2>&1
  osascript -e 'tell application "Numbers" to quit saving no' >/dev/null 2>&1; sleep 2
  return 0
}

# Seconds from now until Numbers has a document open and readable (max $1 s, default 600)
att_numbers_wait() {
  local t0=$EPOCHREALTIME max=${1:-600} r
  while (( EPOCHREALTIME - t0 < max )); do
    whence att_clear_dialogs >/dev/null && att_clear_dialogs Numbers 2   # Nov 22: welcome / newer-version boxes
    r=$(att_osa_capped 5 'tell application "Numbers"
      if (count of documents) is 0 then return "no"
      try
        tell sheet 1 of document 1 to set n to count of tables
        return "yes"
      on error
        return "no"
      end try
    end tell')
    [[ $r == yes ]] && { printf "%.1f" $(( EPOCHREALTIME - t0 )); return 0; }
    sleep 0.5
  done
  return 1
}

# Run an AppleScript but never let it hang a test: killed after $1 seconds (Nov 22).
att_osa_capped() { local secs=$1 out=$(mktemp -t attosa) pid w=0 rc=0; shift
  osascript -e "$1" > "$out" 2>/dev/null & pid=$!
  while kill -0 $pid 2>/dev/null && (( w < secs * 2 )); do sleep 0.5; (( w++ )); done
  if kill -0 $pid 2>/dev/null; then kill $pid 2>/dev/null; sleep 0.5; kill -9 $pid 2>/dev/null; rc=124
  else wait $pid 2>/dev/null; rc=$?; fi
  cat "$out"; rm -f "$out"; return $rc; }

# Nov 30: the master Test Library was copied to the drives while it was open on the Mac Studio, so every copy
# carries the Studio's lock (.lock / .lock-info: hostname adams-mac-studio.local). On another Mac, Final Cut
# then treats the library as "in use by another computer" and the project never opens. A test Mac's own copy
# is never shared, so with Final Cut not running, any lock in it is stale: remove it before opening.
att_fcp_unlock() {   # $1 = library path
  local lib=$1; [[ -d $lib ]] || return 0
  [[ -n $(att_fcp_pid 2>/dev/null) ]] && return 0      # Final Cut is running: leave its own lock alone
  local had=0; [[ -e "$lib/.lock" || -e "$lib/.lock-info" || -e "$lib/.lock-dir" ]] && had=1
  rm -rf "$lib/.lock" "$lib/.lock-info" "$lib/.lock-dir" 2>/dev/null
  (( had )) && print "  Cleared a stale Final Cut lock in ${lib:t} (copied from another Mac)."
  return 0
}

# Wait until Final Cut has the library open and has settled. $1 app name, $2 library path
# The real process name of Final Cut (the Creator Studio version isn't called "Final Cut Pro"). Nov 21.
# Dec 4 (14" M5 Max, Adam: "Final Cut has no project open ... but I had opened the project"): both of these
# took the FIRST Final Cut process they found. On the 14" that one had no windows at all (the browser search
# said "no windows", every Share item read off, and Adam's hand-opened project was never seen). Now every
# Final Cut process is listed, and the one with windows (then the biggest) is used. att_fcp_diag prints them.
att_fcp_list() {   # one line per Final Cut process: pid<TAB>name<TAB>windows<TAB>frontmost<TAB>background-only<TAB>bundle id
  att_osa_capped 8 'tell application "System Events"
    set out to {}
    repeat with p in (every process whose bundle identifier starts with "com.apple.FinalCut")
      set c to -1
      try
        set c to count of windows of p
      end try
      set end of out to ((unix id of p) as text) & tab & (name of p) & tab & (c as text) & tab & ((frontmost of p) as text) & tab & ((background only of p) as text) & tab & (bundle identifier of p)
    end repeat
    set AppleScript'"'"'s text item delimiters to linefeed
    return out as text
  end tell'
}
att_fcp_best() {   # "pid<TAB>name" of the Final Cut process to drive (has windows, then biggest)
  local l pid nm win fr bg bid rss best="" bw=-2 br=-1
  while IFS=$'\t' read -r pid nm win fr bg bid; do
    [[ $pid == <-> && $bg != true ]] || continue
    rss=$(ps -o rss= -p $pid 2>/dev/null | tr -d ' '); rss=${rss:-0}
    if (( win > bw || (win == bw && rss > br) )); then bw=$win; br=$rss; best="$pid"$'\t'"$nm"; fi
  done <<< "$(att_fcp_list)"
  print -r -- "$best"
}
att_fcp_proc() {
  local b=$(att_fcp_best); print -r -- "${${b#*$'\t'}:-$1}"
}
att_fcp_pid() {
  local b=$(att_fcp_best)
  [[ -n $b ]] && { print -r -- "${b%%$'\t'*}"; return; }
  pgrep -f "Final Cut[^/]*\.app/Contents/MacOS/" | head -1
}
att_fcp_diag() {   # what the script sees of Final Cut, for the log
  local l pid nm win fr bg bid n=0
  print "  Final Cut as the script sees it:"
  while IFS=$'\t' read -r pid nm win fr bg bid; do
    [[ $pid == <-> ]] || continue; (( n++ ))
    print "    pid $pid '$nm' ($bid): $win window(s), frontmost $fr, background $bg, $(ps -o rss= -p $pid 2>/dev/null | awk '{printf "%.1f GB", $1/1048576}'), $(ps -o comm= -p $pid 2>/dev/null | sed 's#/Contents/MacOS/.*##')"
    (( win > 0 )) && print "      windows: $(att_osa_capped 8 "tell application \"System Events\" to get name of every window of (first process whose unix id is $pid)" | cut -c1-160)"
  done <<< "$(att_fcp_list)"
  (( n )) || print "    (no Final Cut process found)"
  (( n > 1 )) && print "    !! More than one Final Cut process is running."
  print "    other Final Cut-looking processes: $(pgrep -lf 'Final Cut' | grep -v -e grep -e '/XPCServices/' | awk '{print $1}' | tr '\n' ' ')"
}

# Nov 23 (Adam: "the M5 Pro locked up again", in App RAM's Final Cut step): never let a busy Final Cut take
# the run (or the Mac) down with it. Every UI call to Final Cut is capped, and a Final Cut that stops
# answering for ATT_FCP_HANG seconds (default 90) is force-quit, System Events is reset, and the step is skipped.
att_fcp_alive() {   # does Final Cut itself answer a trivial Apple event within 6 s?
  local p=$(att_fcp_pid) ap bid; [[ -n $p ]] || return 1
  ap=$(ps -o comm= -p $p 2>/dev/null); ap=${ap%%/Contents/MacOS/*}
  bid=$(defaults read "$ap/Contents/Info" CFBundleIdentifier 2>/dev/null); [[ -n $bid ]] || return 0
  [[ -n $(att_osa_capped 6 "tell application id \"$bid\" to get version") ]]
}
att_fcp_rescue() {   # $1 = why
  print "  !! Final Cut stopped responding ($1): force-quitting it and skipping this Final Cut step."
  pkill -9 -f "Final Cut[^/]*\.app/Contents/MacOS/" 2>/dev/null
  killall -9 "System Events" 2>/dev/null   # drop any UI request still queued against Final Cut
  sleep 3; ATT_FCP_HUNG=1
}
att_fcp_watch() {   # returns 1 (and rescues) if Final Cut has been unresponsive for ATT_FCP_HANG s
  local t0=$EPOCHSECONDS
  while ! att_fcp_alive; do
    [[ -z $(att_fcp_pid) ]] && return 1
    (( EPOCHSECONDS - t0 >= ${ATT_FCP_HANG:-90} )) && { att_fcp_rescue "${1:-busy}"; return 1; }
    sleep 3
  done
  return 0
}

att_fcp_wait() {
  local app=$1 lib=$2 t0=$EPOCHSECONDS quiet=0 cpu pid
  while (( EPOCHSECONDS - t0 < 600 )); do
    app=$(att_fcp_proc "$1")
    att_osa_capped 8 "tell application \"System Events\" to tell process \"$app\"
      repeat with w in windows
        -- Nov 30: the library-update prompt's button isn't always exactly \"Update\" (Update All, Update Library...)
        try
          repeat with b in buttons of w
            if name of b starts with \"Update\" then click b
          end repeat
        end try
        try
          repeat with s in sheets of w
            repeat with b in buttons of s
              if name of b starts with \"Update\" then click b
            end repeat
          end repeat
        end try
      end repeat
    end tell" >/dev/null
    (( EPOCHSECONDS - t0 > 60 )) && ! att_fcp_watch "opening the library" && return 2
    if lsof -c "Final Cut" 2>/dev/null | grep -q "${lib:t}"; then
      pid=$(att_fcp_pid)
      cpu=$(ps -o %cpu= -p $pid 2>/dev/null | awk '{printf "%d", $1}')
      if (( ${cpu:-100} < 40 )); then (( quiet++ )); else quiet=0; fi
      (( quiet >= 5 )) && { print "  Final Cut has the library open (settled after $(( EPOCHSECONDS - t0 ))s)."; return 0; }
    fi
    sleep 1
  done
  print "  Final Cut didn't settle in 10 min, carrying on."; return 1
}

# Is a project open in Final Cut's timeline? (= a File > Share destination is enabled)
# Nov 29: it only looked for "Apple Devices 4K". A Mac without that destination always read "no project",
# even with the project open. Now ANY enabled Share destination counts (Add Destination is always on, so
# it's ignored), and att_fcp_share_items lists them for the log.
# Dec 4: checks EVERY Final Cut process (by pid), not only the first one System Events lists, so a second,
# windowless Final Cut process can't hide the one with the project open.
att_fcp_has_project() {
  local pid
  for pid in ${(f)"$(att_fcp_list | awk -F'\t' '$5 != "true" {print $1}')"}; do
    [[ $pid == <-> ]] || continue
    [[ $(att_osa_capped 8 "tell application \"System Events\" to tell (first process whose unix id is $pid)
      try
        repeat with mi in menu items of menu 1 of menu item \"Share\" of menu \"File\" of menu bar 1
          set n to name of mi
          if n is not missing value and n does not start with \"Add Destination\" then
            if enabled of mi then return \"true\"
          end if
        end repeat
      end try
      return \"false\"
    end tell") == true ]] && return 0
  done
  return 1
}
att_fcp_share_items() {   # "name=on/off, ..." of every Share destination (diagnostics)
  local app=$(att_fcp_proc "$1")
  att_osa_capped 8 "tell application \"System Events\" to tell process \"$app\"
    set out to {}
    try
      repeat with mi in menu items of menu 1 of menu item \"Share\" of menu \"File\" of menu bar 1
        set n to name of mi
        if n is not missing value then set end of out to (n & \"=\" & (enabled of mi as text))
      end repeat
    end try
    set AppleScript's text item delimiters to \", \"
    return out as text
  end tell"
}
# Make sure project $2 is open in the timeline BEFORE anything is timed (Nov 21: Final Cut reopened the
# library with no project in the timeline, so Share was greyed out at export time). Tries to open it
# itself (browser search + AXOpen); if that doesn't work, asks you once, right now, and waits.
att_fcp_open_project() {
  local name=$2 app i
  app=$(att_fcp_proc "$1")
  att_fcp_watch "before opening the project" || return 2
  att_osa_capped 8 "tell application \"System Events\" to tell process \"$app\" to set frontmost to true
    delay 0.5
    tell application \"System Events\" to keystroke \"2\" using command down" >/dev/null
  sleep 2
  att_fcp_has_project "$1" && { print "  Project is open in the timeline."; return 0; }
  # Opening a library doesn't open its project (Adam, Nov 21), so open it ourselves.
  # Nov 22 (Adam: "Final Cut locking things up"): the old way asked Final Cut for the "entire contents"
  # of its window, which can be tens of thousands of items and beachballs Final Cut for minutes.
  # Now: menus + keys only (cheap), and any UI lookup is capped at 15 s and killed if it runs long.
  local clk=$HOME/.att/att-click pos
  [[ -x $clk ]] || { mkdir -p ${clk:h}; swiftc -O "$ATT_UI_DIR/att-click.swift" -o "$clk" 2>/dev/null; }
  # 1. Filter the browser to the project: Cmd-1 (browser), Cmd-F (search field), type, Return
  att_osa_capped 15 "tell application \"System Events\" to tell process \"$app\"
    set frontmost to true
    keystroke \"1\" using command down
    delay 1
    keystroke \"f\" using command down
    delay 0.5
    keystroke \"a\" using command down
    keystroke \"$name\"
    delay 0.5
    keystroke return
  end tell" >/dev/null
  sleep 3
  # 2. Select what's left in the browser and open it from the Clip menu (no window crawling)
  att_osa_capped 15 "tell application \"System Events\" to tell process \"$app\"
    set frontmost to true
    keystroke \"1\" using command down
    delay 0.5
    keystroke \"a\" using command down
    delay 0.5
    repeat with mname in {\"Open in Timeline\", \"Open Clip\", \"Open Project\"}
      try
        click menu item (mname as text) of menu 1 of menu bar item \"Clip\" of menu bar 1
        exit repeat
      end try
    end repeat
  end tell" >/dev/null
  sleep 4
  att_fcp_watch "searching the browser" || return 2
  att_fcp_has_project "$1" && { print "  Opened '$name' in the timeline."; return 0; }
  # 2b. Nov 23: Real Day creator never got a project open (export "?"). Find the project's tile with a
  # fast in-process Accessibility search (capped at 25 s, no Final Cut beachball) and double-click it.
  local axf=$HOME/.att/att-axfind fpid
  [[ -x $axf && ! $ATT_UI_DIR/att-axfind.swift -nt $axf ]] || swiftc -O "$ATT_UI_DIR/att-axfind.swift" -o "$axf" 2>/dev/null
  fpid=$(att_fcp_pid)
  if [[ -x $axf && -n $fpid ]]; then
    # Dec 4 (M6 16GB mini: it found the tile, double-clicked, then gave up 4 s later): under load the project
    # can take longer to open. Wait up to 16 s after each double-click, and double-click a second time.
    local dc
    for dc in 1 2; do
      print "  Looking for '$name' in Final Cut's browser: $("$axf" $fpid "$name" 25)"
      for i in {1..8}; do sleep 2; att_fcp_has_project "$1" && { print "  Opened '$name' in the timeline (double-clicked it)."; return 0; }; done
      att_fcp_watch "after the browser search" || return 2
    done
  fi
  # (Nov 23: the old step 3, an AppleScript "whose" search of Final Cut's browser, is gone: Final Cut kept
  #  working on it after the 15 s cap killed osascript, which is how the M5 Pro mini locked up.)
  [[ -x $clk ]] || print "  (Couldn't build the click helper: needs Xcode or the Command Line Tools.)"
  print "  (Couldn't open '$name' by itself. Share menu: $(att_fcp_share_items "$1" | cut -c1-200))"
  att_fcp_diag
  if [[ -n $ATT_UNATTENDED ]]; then   # walk-away run: never sit waiting for a person
    print "  ** Skipping the Final Cut part: no project in the timeline. (Fix once: open the library, double-click '$name', quit Final Cut.)"
    return 1
  fi
  whence att_say >/dev/null && att_say "Final Cut needs you once. Double click the project, $name."
  print "  ** Final Cut has no project in the timeline. Double-click '$name' in the Final Cut browser now."
  print "     (Nothing is being timed yet; the test carries on by itself once it's open.)"
  for i in {1..300}; do att_fcp_has_project "$1" && { print "  Got it, project open."; return 0; }; sleep 2; done
  print "  Still no project after 10 min, carrying on."; att_fcp_diag; return 1
}

# Share the timeline with Apple Devices 4K into folder $2. Sets SHARE_START (epoch) on success.
att_fcp_share() {
  local app=$1 dir=$2 r i
  SHARE_START=""
  # Dec 4 (M6 MBP, Adam: "I hit export file"): on a loaded Mac the Share clicks can take minutes, and a person
  # finishing it by hand while the script was still clicking got the master file timed. Say it's hands off.
  whence att_say >/dev/null && att_say "Hands off. The script is exporting from Final Cut. It will tell you if it needs you."
  open -a "$app"; sleep 2
  app=$(att_fcp_proc "$app")
  # Nov 21 fix: under the stacker's load Final Cut is slow to put focus on the timeline, so the
  # Share item read DISABLED one second after Cmd-2. Retry for up to ~60 s: raise the main window,
  # Cmd-1 then Cmd-2 (browser, then timeline), wait, check again.
  local try
  for try in {1..12}; do
  r=$(att_osa_capped 15 "tell application \"System Events\" to tell process \"$app\"
    set frontmost to true
    try
      perform action \"AXRaise\" of window 1
    end try
    delay 1
    keystroke \"1\" using command down
    delay 0.5
    keystroke \"2\" using command down
    delay 2
    set target to missing value
    repeat with mi in menu items of menu 1 of menu item \"Share\" of menu \"File\" of menu bar 1
      try
        if (name of mi) starts with \"Apple Devices 4K\" then set target to contents of mi
      end try
    end repeat
    if target is missing value then return \"NODEST\"
    if not (enabled of target) then return \"DISABLED\"
    click target
    return \"OK\"
  end tell" 2>&1)
  [[ $r == OK || $r == NODEST ]] && break
  print "  Share menu: $r (Final Cut still busy, try $try of 12. Hands off: it will ask you if it needs you)"; sleep 3
  done
  [[ $r == OK ]] || { print "  Share menu: $r"; return 1; }
  # Share window: click Next. Dec 4: only on ONE Share window, and never on an Export File one (the M6 MBP's
  # 8.7 GB master file: the old loop clicked Next on whatever Share window had a Next button).
  for i in {1..40}; do
    r=$(att_osa_capped 15 "tell application \"System Events\" to tell process \"$app\"
      set hits to {}
      repeat with w in windows
        try
          if (count of (buttons of w whose name starts with \"Next\")) > 0 then set end of hits to contents of w
        end try
      end repeat
      if (count of hits) is 0 then return \"no\"
      if (count of hits) > 1 then return \"MANY\"
      set w to item 1 of hits
      set t to \"\"
      try
        set t to (name of w) as text
      end try
      try
        repeat with s in static texts of w
          try
            set t to t & \" | \" & ((value of s) as text)
          end try
        end repeat
      end try
      if t contains \"Export File\" or t contains \"Master File\" then return \"WRONG \" & t
      click item 1 of (buttons of w whose name starts with \"Next\")
      if t contains \"Apple Devices 4K\" then return \"OK\"
      return \"OK? \" & t
    end tell")
    [[ $r == OK* || $r == WRONG* || $r == MANY ]] && break; sleep 0.5
  done
  [[ $r == WRONG* ]] && { print "  !! The open Share window is Export File, not Apple Devices 4K (${r#WRONG }). Not touching it."; return 1; }
  [[ $r == MANY ]] && { print "  !! More than one Share window is open in Final Cut. Not touching them."; return 1; }
  [[ $r == "OK? "* ]] && print "  (Share window name: ${${r#OK? }:0:120})"
  [[ $r == OK* ]] && r=OK
  [[ $r == OK ]] || { print "  Couldn't find the Next button."; return 1; }
  sleep 2
  # Save sheet: go to the folder, then Save
  att_osa_capped 15 "tell application \"System Events\" to tell process \"$app\"
    keystroke \"g\" using {command down, shift down}
    delay 1
    keystroke \"$dir\"
    delay 0.7
    keystroke return
    delay 1.5
  end tell" >/dev/null 2>&1 || return 1
  SHARE_START=$EPOCHREALTIME
  local mark=$(mktemp); touch "$mark"
  att_osa_capped 15 "tell application \"System Events\" to tell process \"$app\" to keystroke return" >/dev/null 2>&1 || return 1
  # Confirm it really started: a file shows up within 90 s. Final Cut sometimes ignores the
  # Go-to-folder step and saves to its last/default folder (Documents or Movies), so look there too.
  ATT_EXPORT_DIR="$dir"
  local d f
  for i in {1..90}; do
    [[ -n $(print -l "$dir"/*(N.)) ]] && { rm -f "$mark"; return 0; }
    for d in $HOME/Downloads $HOME/Documents $HOME/Movies $HOME/Desktop; do   # Dec 4: Downloads too (Adam saves there by hand)
      f=$(find "$d" -maxdepth 1 -type f -newer "$mark" \( -iname '*.mp4' -o -iname '*.mov' -o -iname '*.m4v' \) 2>/dev/null | head -1)
      [[ -n $f ]] && { ATT_EXPORT_DIR=$d; ATT_EXPORT_FILE=$f; print "  Final Cut saved to ${d:t} instead of Export: timing it there."; rm -f "$mark"; return 0; }
    done
    sleep 1
  done
  rm -f "$mark"; print "  Nothing showed up in Export, Downloads, Documents, Movies or Desktop."; SHARE_START=""; return 1
}

# Dec 4 (M6 MBP Real Day creator, Adam: "I hit export file"): when the script can't do the Share clicks, ask
# for them by hand with the exact option and folder, then wait for the file. Sets ATT_EXPORT_DIR and HAND_FIRST
# (epoch the first file showed up), plus ATT_EXPORT_FILE if it was saved outside $1.
# 0 = an export showed up, 1 = assist mode off / walk-away run / nobody exported within ATT_ASSIST_MAX s.
att_fcp_share_prompt() {
  print "\n  ############################################################"
  print "  ## YOUR TURN: export from Final Cut by hand"
  print "  ##   1. If a Share window is already open in Final Cut, click Cancel."
  print "  ##   2. File > Share > Apple Devices 4K...   (NOT Export File)"
  print "  ##   3. Click Next."
  print "  ##   4. Save it in Downloads > Adam Talks Tech Tests > Export."
  print "  ## Nothing to press in Terminal: the clock starts when the file appears."
  print "  ############################################################"
}
att_fcp_share_by_hand() {   # $1 = Export folder
  local dir=$1 t0=$EPOCHSECONDS last=-999 k=0 mark d f
  [[ ${ATT_ASSIST:-1} == 0 || -n $ATT_UNATTENDED ]] && return 1
  mkdir -p "$dir"; mark=$(mktemp); touch "$mark"
  ATT_EXPORT_DIR=$dir; ATT_EXPORT_FILE=""; HAND_FIRST=""
  att_fcp_share_prompt
  while (( EPOCHSECONDS - t0 < ${ATT_ASSIST_MAX:-600} )); do
    if (( EPOCHSECONDS - last >= 60 )); then
      afplay /System/Library/Sounds/Glass.aiff 2>/dev/null &
      att_say "Your turn in Final Cut. File, Share, Apple Devices 4K, not Export File. Click Next, then save it in the Export folder."
      last=$EPOCHSECONDS
    fi
    [[ -n $(print -l "$dir"/*(N.)) ]] && { HAND_FIRST=$EPOCHREALTIME; rm -f "$mark"; print "  Got it. Hands off, timing the export."; return 0; }
    if (( k++ % 8 == 0 )); then
      for d in $HOME/Downloads $HOME/Documents $HOME/Movies $HOME/Desktop; do
        f=$(find "$d" -maxdepth 1 -type f -newer "$mark" \( -iname '*.mp4' -o -iname '*.mov' -o -iname '*.m4v' \) 2>/dev/null | head -1)
        [[ -n $f ]] && { HAND_FIRST=$EPOCHREALTIME; ATT_EXPORT_DIR=$d; ATT_EXPORT_FILE=$f; rm -f "$mark"
          print "  It's saving to ${d:t}, not Export. Timing it there this once (hands off)."; return 0; }
      done
    fi
    sleep 0.25
  done
  rm -f "$mark"; print "  !! No export showed up in $(( ${ATT_ASSIST_MAX:-600} / 60 )) min: no Final Cut time this run."; return 1
}

# ---------- Nov 30: ASSIST MODE ----------
# Scripts can drive Final Cut / Numbers / Logic fine once a file is open (8 Assist Check: all OK on the 32GB),
# they just can't get the file to OPEN by themselves on macOS 27. So when the automatic open fails, the test
# beeps, says what to open, waits (up to ATT_ASSIST_MAX s, default 600) and carries on by itself once it's open.
# ATT_ASSIST=0 turns it off (old behaviour: skip that part and leave the cell blank).
att_assist_open() {   # $1 = fcp | numbers | logic   $2 = what to tell Adam   -> 0 once it's open, 1 if it never was
  [[ ${ATT_ASSIST:-1} == 0 ]] && return 1
  local kind=$1 what=$2 t0=$EPOCHSECONDS last=-999 ok=0
  print "\n  ############################################################"
  print "  ## YOUR TURN (assist mode): $what"
  print "  ## The test waits here and carries on by itself once it's open."
  print "  ############################################################"
  while (( EPOCHSECONDS - t0 < ${ATT_ASSIST_MAX:-600} )); do
    if (( EPOCHSECONDS - last >= 60 )); then
      afplay /System/Library/Sounds/Glass.aiff 2>/dev/null &
      att_say "Your turn. $what"; last=$EPOCHSECONDS
    fi
    case $kind in
      fcp)     att_fcp_has_project && ok=1 ;;
      numbers) [[ $(att_osa_capped 5 'tell application "Numbers" to count documents') == <1-> ]] && ok=1 ;;
      logic)   [[ -n $(att_osa_capped 6 'tell application "System Events" to get name of every window of (first process whose bundle identifier starts with "com.apple.logic")' | grep NewLogicBenchmark) ]] && ok=1 ;;
    esac
    (( ok )) && { print "  Got it ($(( EPOCHSECONDS - t0 ))s). Hands off again, the test takes it from here."; sleep 5; return 0; }
    sleep 3
  done
  print "  !! Nobody opened it in $(( ${ATT_ASSIST_MAX:-600} / 60 )) min: skipping this part (left blank so it reruns)."
  [[ $kind == fcp ]] && att_fcp_diag
  return 1
}

# Nov 30 4:30 PM (Adam: the 24/512 and 24/256 Test Libraries opened empty after today's force-quits).
# att_fcp_lib_check <library path>: before a Final Cut test, compare this Mac's Test Library with a plugged-in
# test drive's copy. If it's missing, marked broken by an earlier run (<lib>.broken), or clearly smaller than the
# drive's (database or media gone), replace it with the drive's copy, no questions. Needs a drive plugged in.
att_fcp_lib_check() {
  local lib=$1 rel="Final Cut Test/${1:t}" src d bad="" lk dk
  for d in /Volumes/*/"Adam Talks Tech Tests"(N/); do [[ -d "$d/$rel" && "$d/$rel" != "$lib" ]] && { src="$d/$rel"; break; }; done
  if [[ ! -d $lib ]]; then bad="not on this Mac"
  elif [[ -e "$lib.broken" ]]; then bad="an earlier run couldn't open it"
  elif [[ ! -s "$lib/CurrentVersion.flexolibrary" ]]; then bad="its database file is missing"
  elif [[ -n $src ]]; then
    lk=$(du -sk "$lib" 2>/dev/null | cut -f1); dk=$(du -sk "$src" 2>/dev/null | cut -f1)
    (( lk < dk * 9 / 10 )) && bad="it's $(( lk / 1048576 )) GB vs $(( dk / 1048576 )) GB on the drive"
  fi
  [[ -z $bad ]] && return 0
  if [[ -z $src ]]; then print "  !! Test Library looks broken ($bad) and no test drive is plugged in to replace it."; return 1; fi
  print "  Test Library looks broken ($bad): replacing it with the copy on ${${src#/Volumes/}%%/*} (~$(( $(du -sk "$src" | cut -f1) / 1048576 )) GB)..."
  pkill -9 -f "Final Cut[^/]*\.app/Contents/MacOS/" 2>/dev/null; sleep 2
  rm -rf "$lib" "$lib.broken"
  local t0=$EPOCHSECONDS
  ditto "$src" "$lib" && { print "  Fresh Test Library copied ($(( EPOCHSECONDS - t0 ))s)."; return 0; }
  print "  !! Copy failed."; return 1
}
