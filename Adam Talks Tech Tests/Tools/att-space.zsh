#!/bin/zsh
# =============================================================================
#  att-space.zsh - free up SSD space on a TEST Mac (v3, Dec 4 2026)
# =============================================================================
#  zsh att-space.zsh            full cleanup: one y/n for the safe stuff, then asks item by item
#  zsh att-space.zsh auto       no questions: things the tests rebuild, models this Mac can't run,
#                               duplicate copies; then, if still under 45 GB, big test folders that a
#                               plugged-in drive has a full copy of and this run doesn't need. The
#                               walk-away queue runs this by itself when the Mac is under 45 GB free.
#  zsh att-space.zsh report     only shows what's taking space, deletes nothing
#
#  v2 (Adam: "make it very robust to clear the files"):
#   - quits the test apps first (Final Cut, Logic, LM Studio, Xcode, Simulator...) so files aren't in use
#   - checks every delete actually happened and says what failed and why (locked files are unlocked;
#     "Operation not permitted" = Terminal needs Full Disk Access, it tells you where to turn it on)
#   - a big test folder is only offered as "safe" when a plugged-in test drive has a full copy of it
#     (size checked); without a drive it warns you that you'd have to copy it back by hand
#   - more places tests leave junk: Xcode DeviceSupport/Archives/caches, every Final Cut library's
#     render files, Whisper/pip/Hugging Face caches, duplicate model copies, old copies of the test kit,
#     macOS installers in Applications, Time Machine snapshots (one by one, then re-checked)
#   - writes what it freed to Results/space-log.txt
#  v3 (Dec 4, MacBook Air showed 26 GB free after Adam erased a bunch and restarted): says how much the
#   Internal SSD test (step 20) needs on THIS Mac (25% of the drive, at least 85 GB: 125 GB on a 512GB Mac),
#   says up front that erased files stay on the Mac while Trash or Time Machine local snapshots hold them,
#   also offers Draw Things models and Lightroom test previews, and whenever the Mac is still short it
#   lists the biggest space users with what each one is and whether it's safe to delete.
#  Never touches: Results, the scripts, Photos, Mail, Documents/Desktop, anything on a drive.
# =============================================================================
MODE=${1:-ask}; [[ $MODE == (ask|auto|report) ]] || { print "Use:  zsh att-space.zsh   |   auto   |   report"; exit 1; }
ROOT=${0:A:h:h}
[[ -d "$ROOT/Tools" && $ROOT == $HOME/* ]] || { print "Can't find the test folder (got: $ROOT). Run this from inside Adam Talks Tech Tests/Tools."; exit 1; }
RAM=$(( $(sysctl -n hw.memsize) / 1073741824 ))
# Dec 2 (Adam: "it keeps deleting models"): the two small models every Mac's AI and RAM tests load
# (~10 GB together) are never cleared, in any mode. On the MacBook Air the auto clear kept offloading
# them, and the next AI run skipped everything. Double-click 24 Restore AI Models puts them back.
CORE_MODELS=(Qwen3.5-9B-MLX-4bit gemma-3-4b-it-GGUF)
core_model() { [[ ${CORE_MODELS[(I)$1]} -gt 0 ]]; }
gb()  { df -k / | awk 'NR==2{printf "%.0f", $4/1048576}'; }
kb()  { du -skx "$@" 2>/dev/null | awk '{s+=$1} END{print s+0}'; }
fmt() { awk -v k=$1 'BEGIN{printf "%.1f", k/1048576}'; }
START=$(gb); FREED=0; typeset -a FAILED DONE
# Dec 4: the Internal SSD test (step 20) only counts at 75% full or less, and the walk-away aims for
# 25% of the drive free, at least 85 GB (same math as att-queue.zsh): 125 GB on a 512GB Mac.
SSDGB=$(( $(df -k / | awk 'NR==2{print int($2/1048576)}') / 4 + 2 )); (( SSDGB < 85 )) && SSDGB=85
print "ATT space check on $(scutil --get ComputerName 2>/dev/null) (${RAM}GB RAM): ${START} GB free   [mode: $MODE]"
(( START < SSDGB )) && print "The Internal SSD test (step 20) needs ${SSDGB} GB free on this Mac: $(( SSDGB - START )) GB to go."
TN=$(tmutil listlocalsnapshotdates / 2>/dev/null | grep -cE '^[0-9]{4}-'); TK=$(du -skx $HOME/.Trash 2>/dev/null | awk '{print $1+0}')
(( TN || TK > 1048576 )) && print "Erased files still take space while they sit in the Trash ($(awk -v k=${TK:-0} 'BEGIN{printf "%.1f", k/1048576}') GB) or in Time Machine local snapshots (${TN} on this Mac). A restart clears neither; this tool clears both (snapshots ask for your Mac password)."
print ""

# ---- safety: only ever delete inside home or the test folder, never Results/scripts/personal folders ----
okpath() {
  local p=${1:A}
  [[ $p == $HOME/* ]] || [[ $p == /Applications/Install\ macOS*.app ]] || return 1
  [[ $p == "$ROOT" || $p == "$ROOT/Results"* || $p == "$ROOT/Tools"* || $p == "$ROOT/Experiments"* ]] && return 1
  [[ $p == $HOME/(Pictures|Documents|Desktop|Library/Mail|Library/Mobile\ Documents)(|/*) ]] && return 1
  [[ $p == /Volumes/* ]] && return 1
  return 0
}

# ---- the delete itself: unlock, delete, check it's gone, explain a failure ----
NEEDFDA=0
zap() {   # $1 label, rest = paths
  local label=$1; shift; local p before after left
  for p; do okpath "$p" || { FAILED+=("$label: refused (protected place) ${p/#$HOME/~}"); return 1; }; done
  before=$(kb "$@")
  for p; do
    [[ -e $p || -L $p ]] || continue
    chflags -R nouchg,noschg "$p" 2>/dev/null; chmod -R u+w "$p" 2>/dev/null
    rm -rf "$p" 2>/tmp/att-space.err
    if [[ -e $p ]]; then   # second try: whatever is left, file by file
      find "$p" -depth -mindepth 0 -exec rm -rf {} + 2>>/tmp/att-space.err
    fi
  done
  after=0; for p; do [[ -e $p ]] && (( after += $(kb "$p") )); done
  (( FREED += before - after ))
  if (( after > 102400 )); then
    grep -qi "not permitted" /tmp/att-space.err && NEEDFDA=1
    FAILED+=("$label: $(fmt $after) GB couldn't be deleted ($(head -1 /tmp/att-space.err | sed 's/^rm: //' | cut -c1-80))")
    print "    !! only part deleted, $(fmt $after) GB left"
    return 1
  fi
  DONE+=("$label $(fmt $before) GB"); print "    deleted ($(fmt $before) GB)"
}
ask() {   # $1 label, rest = paths. Asks in ask mode; never deletes in report mode.
  local label=$1; shift; local k=$(kb "$@"); (( k < 51200 )) && return   # skip under 50 MB
  case $MODE in
    report) printf "  %6s GB  %s\n" $(fmt $k) "$label";;
    auto)   printf "  %6s GB  %s\n" $(fmt $k) "$label"; zap "$label" "$@";;
    ask)    printf "  Delete %-62s %6s GB ? (y/n) " "$label" $(fmt $k); read -r yn; [[ $yn == [yY]* ]] && zap "$label" "$@";;
  esac
}

# ---- 0. quit the apps that hold test files open ----
if [[ $MODE != report ]]; then
  for a in "Final Cut Pro" "Final Cut Pro Creator Studio" "Logic Pro" "LM Studio" "Xcode" "Simulator" "Blender" "HandBrake" "Lightroom Classic" "Compressor" "Docker Desktop"; do
    pgrep -xq "$a" || continue
    print "Quitting $a (it may have test files open)..."; osascript -e "quit app \"$a\"" >/dev/null 2>&1 &
    for i in {1..20}; do pgrep -xq "$a" || break; sleep 1; done
    pgrep -xq "$a" && pkill -x "$a" 2>/dev/null
  done
  pkill -f "llama-server|lms server" 2>/dev/null
fi

# ---- 1. SAFE: the tests rebuild all of these on their own ----
typeset -a SAFE SAFELBL
safe() { local l=$1; shift; local p; for p; do [[ -e $p ]] && { SAFE+=("$p"); SAFELBL+=("$l"); }; done; }
safe "SSD test scratch (a run was stopped)"        $HOME/.att/ssdtest(N/) $HOME/.att/ssd-*(N)
safe "Xcode build folders"                          $HOME/Library/Developer/Xcode/DerivedData/*(N/) "$ROOT/Xcode Test"/**/DerivedData-run*.noindex(N/)
safe "Xcode device support files"                   $HOME/Library/Developer/Xcode/*DeviceSupport/*(N/)
safe "Xcode caches"                                 $HOME/Library/Caches/com.apple.dt.Xcode(N/) $HOME/Library/Developer/CoreSimulator/Caches/*(N/)
safe "Final Cut render files"                       "$ROOT"/**/*.fcpbundle/*/"Render Files"(N/) $HOME/Movies/**/*.fcpbundle/*/"Render Files"(N/)
safe "Final Cut cache"                              $HOME/Library/Caches/com.apple.FinalCut*(N/)
safe "test exports"                                 "$ROOT/Export"/*(N) "$ROOT/_To Delete"(N/) "$ROOT"/*/(Output|Exports|output)/*(N)
safe "finished Whisper downloads"                   $HOME/.att/whisper-dl(N/)
safe "Python and Whisper download caches"           $HOME/Library/Caches/pip(N/) $HOME/.cache/pip(N/) $HOME/.cache/whisper(N/)
safe "Homebrew download cache"                      $HOME/Library/Caches/Homebrew(N/)
safe "Blender cache"                                $HOME/Library/Caches/org.blenderfoundation.blender(N/) $HOME/Library/Caches/Blender(N/)
# keep only finished Whisper downloads: if the Whisper build isn't done, keep its download
grep -q CPUAndNeuralEngine "$ROOT/AI Tests/whisper-test/BUILD-INFO.txt" 2>/dev/null || { i=${SAFE[(i)$HOME/.att/whisper-dl]}; (( i <= ${#SAFE} )) && { SAFE[$i]=(); SAFELBL[$i]=(); }; }
# duplicate model copies: a model in the test folder that LM Studio also has in its own folder
for m in "$ROOT/AI Tests/LM Studio Models"/*/*(N/); do
  twin=$HOME/.lmstudio/models/${m:h:t}/${m:t}
  [[ -d $twin ]] && (( $(kb "$twin") >= $(kb "$m") * 98 / 100 )) && safe "duplicate model copy (LM Studio has its own)" "$m"
done
[[ -d $HOME/.cache/lm-studio/models && -d $HOME/.lmstudio/models ]] && for m in $HOME/.cache/lm-studio/models/*/*(N/); do
  [[ -d $HOME/.lmstudio/models/${m:h:t}/${m:t} ]] && safe "old LM Studio folder duplicate" "$m"
done
# models this Mac can't run (the tests skip them by RAM)
for m in $HOME/.lmstudio/models/*/*(N/); do
  n=${m:t}; why=""
  [[ $n =~ '27[Bb]' && $n =~ '(5|6|8)[-_]?bit' ]] && (( RAM < 32 )) && why="27B ladder build, 32GB+ only"
  [[ -z $why && $n =~ '27[Bb]' ]] && (( RAM < 24 )) && why="27B, 24GB+ only"
  [[ -z $why && $n =~ '(30[Bb]|A3[Bb]|[Mm]o[Ee])' ]] && (( RAM < 24 )) && why="30B-class, 24GB+ only"
  [[ -n $why ]] && safe "model $n (can't run here: $why)" "$m"
done
# old extra copies of the test kit (Downloads/"Adam Talks Tech Tests 2", zips of it) - never the live one
for d in $HOME/Downloads/"Adam Talks Tech Tests"*(N/) $HOME/Desktop/"Adam Talks Tech Tests"*(N/); do
  [[ ${d:A} == ${ROOT:A} ]] && continue
  [[ -d $d/Results && -n $(ls -A "$d/Results" 2>/dev/null) ]] && continue   # has results: leave it
  safe "old extra copy of the test kit" "$d"
done
safe "zipped copy of the test kit" $HOME/Downloads/Adam\ Talks\ Tech\ Tests*.(zip|tgz|tar.gz)(N.)

SNAPS=( ${(f)"$(tmutil listlocalsnapshotdates / 2>/dev/null | grep -E '^[0-9]{4}-')"} )
print "SAFE (the tests remake these or a copy exists):"
typeset -A SEEN; TOT=0
for (( i = 1; i <= ${#SAFE}; i++ )); do
  k=$(kb "${SAFE[$i]}"); (( k < 51200 )) && continue; (( TOT += k ))
  printf "  %6s GB  %s  %s\n" $(fmt $k) "${SAFELBL[$i]}" "${${SAFE[$i]}/#$HOME/~}"
done
(( ${#SNAPS} )) && print "     ?? GB  ${#SNAPS} Time Machine local snapshot(s) (hold deleted files; size unknown)"
command -v xcrun >/dev/null && print "     ?? GB  Xcode simulators that can't run anymore"
print "  ------\n  $(fmt $TOT) GB+ total"
go=0
case $MODE in auto) go=1;; ask) print -n "\nClear all of the SAFE list? (y/n) "; read -r yn; [[ $yn == [yY]* ]] && go=1;; esac
if (( go )); then
  for (( i = 1; i <= ${#SAFE}; i++ )); do [[ -e ${SAFE[$i]} ]] || continue; print "  ${SAFELBL[$i]}: ${${SAFE[$i]}:t}"; zap "${SAFELBL[$i]}" "${SAFE[$i]}"; done
  command -v xcrun >/dev/null && xcrun simctl delete unavailable >/dev/null 2>&1
  command -v brew >/dev/null && brew cleanup -s --prune=all >/dev/null 2>&1
  if (( ${#SNAPS} )); then
    if [[ $MODE == auto ]] && ! sudo -n true 2>/dev/null; then
      print "  (skipped ${#SNAPS} Time Machine snapshot(s): needs your password, run att-space.zsh by hand)"
    else
      print "  Time Machine snapshots (your Mac password):"
      for s in $SNAPS; do sudo tmutil deletelocalsnapshots "$s" >/dev/null 2>&1; done
      left=$(tmutil listlocalsnapshotdates / 2>/dev/null | grep -cE '^[0-9]{4}-')
      (( left )) && { sudo tmutil thinlocalsnapshots / 999999999999 4 >/dev/null 2>&1; left=$(tmutil listlocalsnapshotdates / 2>/dev/null | grep -cE '^[0-9]{4}-'); }
      (( left )) && FAILED+=("Time Machine: $left snapshot(s) still there (macOS may be backing up right now; try again later)") || DONE+=("${#SNAPS} Time Machine snapshot(s)")
    fi
  fi
  print "  Now $(gb) GB free."
fi

# ---- 1b. AUTO, still under 45 GB: offload big test folders a plugged-in drive has a FULL copy of,
#      but never one this run's tests need (the queue passes them in ATT_KEEP, "|"-separated).
#      The queue copies a folder back by itself the next time a test needs it.
if [[ $MODE == auto ]] && (( $(gb) < ${ATT_SPACE_TARGET:-45} )); then
  ADRV=( /Volumes/*/"Adam Talks Tech Tests"(N/) )
  if (( ${#ADRV} )); then
    print "\nStill under ${ATT_SPACE_TARGET:-45} GB: offloading test folders the drive has a full copy of"
    for rel in "AI Tests/LM Studio Models" "Puget Test/Assets" "Lightroom Test" "Image Gen Test" "Logic Test - Big Session" "Final Cut Test" "Logic Test" "HandBrake Test" "WebKit Test" "Blender Test" "Xcode Test/XcodeBenchmark-master" "AI Tests/Whisper Test" "Apps & Installers"; do
      (( $(gb) >= ${ATT_SPACE_TARGET:-45} )) && break
      p="$ROOT/$rel"; [[ -e $p ]] || continue; (( $(kb "$p") < 1048576 )) && continue
      [[ "|${ATT_KEEP}|" == *"|$rel|"* ]] && { print "  keeping $rel (a test in this run needs it)"; continue; }
      have=0; for d in $ADRV; do [[ -d "$d/$rel" ]] && (( $(kb "$d/$rel") >= $(kb "$p") * 98 / 100 )) && { have=1; break; }; done
      (( have )) || { print "  keeping $rel (no full copy on the drive)"; continue; }
      print "  $rel ($(fmt $(kb "$p")) GB, copy on ${${d#/Volumes/}%%/*})"; zap "offloaded $rel" "$p"
    done
    # Nov 30: LM Studio's installed models are the biggest thing left on a 256GB Mac. Offload any the drive
    # has a full copy of, except the ones this run loads (ATT_KEEP "model:<name>"); att-models.zsh get puts
    # them back from the drive when a test needs them.
    if (( $(gb) < ${ATT_SPACE_TARGET:-45} )) && [[ "|${ATT_KEEP}|" != *"|AI Tests/LM Studio Models|"* ]]; then
      for m in $HOME/.lmstudio/models/*/*(N/); do
        (( $(gb) >= ${ATT_SPACE_TARGET:-45} )) && break
        core_model ${m:t} && continue
        [[ "|${ATT_KEEP}|" == *"|model:${m:t}|"* ]] && { print "  keeping model ${m:t} (a test in this run loads it)"; continue; }
        (( $(kb "$m") < 1048576 )) && continue
        mdrv=""; for d in /Volumes/*/"Adam Talks Tech Tests"/"AI Tests"/"LM Studio Models"/${m:h:t}/${m:t}(N/); do
          (( $(kb "$d") >= $(kb "$m") * 98 / 100 )) && { mdrv=${${d#/Volumes/}%%/*}; break; }; done
        [[ -n $mdrv ]] || { print "  keeping model ${m:t} (no full copy on the drive)"; continue; }
        print "  model ${m:t} ($(fmt $(kb "$m")) GB, copy on $mdrv)"; zap "offloaded model ${m:t}" "$m"
      done
      rmdir $HOME/.lmstudio/models/*(N/^F) 2>/dev/null   # no empty publisher folders left behind
    fi
    G="$HOME/Downloads/Adam Talks Tech Games"
    if (( $(gb) < ${ATT_SPACE_TARGET:-45} )) && [[ -d $G && "|${ATT_KEEP}|" != *"|Games|"* ]]; then
      for d in /Volumes/*/"Adam Talks Tech Games"(N/); do
        (( $(kb "$d") >= $(kb "$G") * 98 / 100 )) && { print "  games folder ($(fmt $(kb "$G")) GB, copy on ${${d#/Volumes/}%%/*})"; zap "offloaded games folder" "$G"; break; }
      done
    fi
  else
    print "\nStill under ${ATT_SPACE_TARGET:-45} GB and no test drive plugged in: plug one in so big test folders can be offloaded."
  fi
fi

# ---- 2. BIG ITEMS (never in auto mode): test folders with a drive copy are cleared, everything else asked ----
if [[ $MODE != auto ]]; then
  print "\nBIG ITEMS:"
  DRIVES=( /Volumes/*/"Adam Talks Tech Tests"(N/) )
  (( ${#DRIVES} )) && print "  (test drive plugged in: ${${DRIVES[1]#/Volumes/}%%/*}, copies get checked)" || print "  (no test drive plugged in: test folders can't be checked against a copy)"
  oncopy() {   # is a full copy of $1 (relative path) on a plugged-in drive?
    local d; for d in $DRIVES; do [[ -d "$d/$1" ]] && (( $(kb "$d/$1") >= $(kb "$ROOT/$1") * 98 / 100 )) && { print -r -- "${${d#/Volumes/}%%/*}"; return 0; }; done; return 1
  }
  for rel in "Final Cut Test" "Logic Test" "Logic Test - Big Session" "Lightroom Test" "Puget Test/Assets" "Image Gen Test" "WebKit Test" "Xcode Test/XcodeBenchmark-master" "Blender Test" "HandBrake Test" "Apps & Installers" "AI Tests/LM Studio Models" "AI Tests/Whisper Test"; do
    p="$ROOT/$rel"; [[ -e $p ]] || continue; (( $(kb "$p") < 1048576 )) && continue
    # Nov 29: Run This Next passes the folders its walk-away run needs (ATT_KEEP), so they aren't offered
    [[ "|${ATT_KEEP}|" == *"|$rel|"* ]] && { print "  keeping $rel (the tests about to run need it)"; continue; }
    # Nov 29 (Adam: "just do more of it automatically if they are these test files, that's why we have
    # so many SSDs"): a test folder with a verified full copy on a plugged-in drive is cleared with no y/n.
    # Only folders with NO copy still get asked. Report mode still only lists.
    if drv=$(oncopy "$rel"); then
      if [[ $MODE == report ]]; then ask "test folder: $rel (full copy on $drv)" "$p"
      else print "  clearing $rel ($(fmt $(kb "$p")) GB, full copy on $drv, comes back by itself)"; zap "offloaded $rel" "$p"; fi
    else ask "test folder: $rel (NO full copy on a plugged-in drive!)" "$p"; fi
  done
  for m in $HOME/.lmstudio/models/*/*(N/); do
    [[ ${SAFE[(I)$m]} -gt 0 ]] && continue; (( $(kb "$m") < 1048576 )) && continue
    core_model ${m:t} && { print "  keeping model ${m:t} (every Mac's AI tests use it)"; continue; }
    [[ "|${ATT_KEEP}|" == *"|AI Tests/LM Studio Models|"* || "|${ATT_KEEP}|" == *"|model:${m:t}|"* ]] && { print "  keeping model ${m:t} (the AI tests about to run need it)"; continue; }
    ask "model ${m:t}" "$m"
  done
  [[ -d $HOME/.cache/huggingface ]] && ask "Hugging Face cache (image gen models, redownload)" $HOME/.cache/huggingface
  # Dec 4: Draw Things models (re-download in Draw Things; test 11 needs its one model back first) and
  # Lightroom preview caches in the test folder (Lightroom remakes them on the next import)
  DTM=$HOME/Library/Containers/com.liuliu.draw-things/Data/Documents/Models
  [[ -d $DTM && "|${ATT_KEEP}|" != *"|drawthings|"* ]] && ask "Draw Things models (re-download in Draw Things before test 11)" "$DTM"
  for f in "$ROOT/Lightroom Test"/**/*Previews.lrdata(N/); do ask "Lightroom previews ${f:t} (remade on the next import)" "$f"; done
  G="$HOME/Downloads/Adam Talks Tech Games"
  if [[ -d $G && "|${ATT_KEEP}|" != *"|Games|"* ]]; then
    gdrv=""; for d in /Volumes/*/"Adam Talks Tech Games"(N/); do (( $(kb "$d") >= $(kb "$G") * 98 / 100 )) && { gdrv=${${d#/Volumes/}%%/*}; break; }; done
    if [[ -n $gdrv && $MODE != report ]] && (( $(kb "$G") >= 51200 )); then print "  clearing games folder ($(fmt $(kb "$G")) GB, full copy on $gdrv)"; zap "offloaded games folder" "$G"
    else ask "games folder (Cyberpunk, War Thunder$([[ -z $gdrv ]] && print "; NO full copy on a plugged-in drive!"))" "$G"; fi
  fi
  for g in "$HOME/Library/Application Support/Steam/steamapps/common"/*(N/); do ask "Steam game ${g:t}" "$g"; done
  for f in $HOME/Downloads/*.(dmg|pkg|zip|iso|xip)(N.) /Applications/Install\ macOS*.app(N/); do
    (( $(kb "$f") > 488281 )) && ask "installer ${f:t}" "$f"
  done
  [[ -d "$HOME/Music/Logic Pro Library.bundle" ]] && ask "Logic sound library (Logic redownloads it; the Alchemy experiment needs it)" "$HOME/Music/Logic Pro Library.bundle"
  [[ -d "/Library/Application Support/Logic" ]] && (( $(kb "/Library/Application Support/Logic") > 1048576 )) && print "  (Logic's system sounds: $(fmt $(kb "/Library/Application Support/Logic")) GB, remove in Logic > Sound Library > Manage)"
  # Trash: Finder empties it even when Terminal isn't allowed to read it
  t=$(kb $HOME/.Trash); tn=$(ls -A $HOME/.Trash 2>/dev/null | wc -l | tr -d ' ')
  if (( t > 51200 )) || [[ $tn == 0 && ! -r $HOME/.Trash ]]; then
    if [[ $MODE == report ]]; then printf "  %6s GB  Trash\n" $(fmt $t)
    else
      printf "  Empty the Trash (%s GB)? (y/n) " $(fmt $t); read -r yn
      if [[ $yn == [yY]* ]]; then
        osascript -e 'tell application "Finder" to empty trash' >/dev/null 2>&1 || rm -rf $HOME/.Trash/*(DN) 2>/dev/null
        print "    emptied"; DONE+=("Trash $(fmt $t) GB")
      fi
    fi
  fi
fi

# ---- 3. what happened ----
END=$(gb)
print "\nFree space: ${START} GB -> ${END} GB  (+$(( END - START )) GB)"
print "SPACE | ${START} -> ${END} GB free | cleared: ${#DONE} item(s)$( (( ${#FAILED} )) && print ", ${#FAILED} couldn't (run att-space.zsh by hand to see)")"
if (( ${#FAILED} )); then
  print "\nCOULDN'T CLEAR:"; for f in $FAILED; do print "  - $f"; done
  (( NEEDFDA )) && print "  FIX: System Settings > Privacy & Security > Full Disk Access > turn on Terminal, quit Terminal, run this again."
fi
(( END - START < $(( FREED / 1048576 )) - 3 )) && print "Note: macOS can take a minute to show freed space (APFS frees it in the background). Finder may show more 'available' than this: that's purgeable space macOS only frees when something asks for it."
if (( END < SSDGB )); then
  # Dec 4: biggest space users with what each is and whether it's safe to delete (nothing here is deleted)
  print "\nStill $(( SSDGB - END )) GB short of the ${SSDGB} GB the Internal SSD test (step 20) needs. Biggest space users:"
  what() {   # $1 path -> what it is and whether it's safe
    local p=$1
    case $p in
      $HOME/.Trash) print "Trash: safe, empty it";;
      $HOME/.lmstudio/models/*) core_model ${p:t} && print "AI model every Mac's tests use: keep" || print "AI model: safe, the walk-away copies it back from the test drive (or 24 Restore AI Models)";;
      $HOME/.lmstudio*|$HOME/.cache/lm-studio*) print "LM Studio models: safe except Qwen 9B + Gemma 4B (24 Restore AI Models puts them back)";;
      *com.liuliu.draw-things*) print "Draw Things models: safe, re-download in Draw Things before test 11";;
      *Previews.lrdata) print "Lightroom previews: safe, remade on the next import";;
      "$ROOT"|"$ROOT/Results"*|"$ROOT/Tools"*) print "test kit + results: keep";;
      "$ROOT"/*) print "test files: safe if a test drive has a copy (plug it in and run this again, it clears it by itself)";;
      $HOME/Downloads/"Adam Talks Tech Games"*) print "games: safe if the test drive has a copy";;
      $HOME/Library/Developer*) print "Xcode files: safe, rebuilt by the tests";;
      $HOME/Library/Caches*) print "caches: safe";;
      $HOME/Library/Containers*|$HOME/Library/Application\ Support*|$HOME/Library/Group\ Containers*) print "app data: check which app before deleting";;
      $HOME/Library/Mobile\ Documents*) print "iCloud Drive files kept on this Mac: yours, check by hand";;
      $HOME/Library/Messages*|$HOME/Library/Mail*) print "Messages/Mail: yours, not touched";;
      $HOME/Downloads*) print "Downloads: yours, check by hand";;
      $HOME/(Movies|Pictures|Music|Documents|Desktop)*) print "your files: check by hand, this tool never deletes them";;
      *) print "check by hand";;
    esac
  }
  du -skx $HOME/.Trash $HOME/*(N/) $HOME/Downloads/*(N/) "$ROOT"/*(N/) "$ROOT/AI Tests"/*(N/) $HOME/.lmstudio/models/*/*(N/) \
      $HOME/Library/*(N/) $HOME/Library/Containers/*(N/) $HOME/Library/Group\ Containers/*(N/) $HOME/Library/Application\ Support/*(N/) \
      $HOME/Library/Containers/com.liuliu.draw-things/Data/Documents/Models(N/) "$ROOT/Lightroom Test"/**/*Previews.lrdata(N/) $HOME/Movies/*(N/) 2>/dev/null \
    | sort -rn | awk '$1 >= 524288' | head -15 | while read -r k p; do printf "  %6.1f GB  %-58s %s\n" $(( k / 1048576.0 )) "${p/#$HOME/~}" "$(what "$p")"; done
  (( TN )) && print "  ${TN} Time Machine local snapshot(s): hold files you erased (size unknown); this tool deletes them (Mac password)"
  print "  Finder's 'available' can be higher than this: it counts purgeable space macOS frees only when something asks for it. The SSD test goes by real free space."
fi
if [[ $MODE != report ]]; then
  mkdir -p "$ROOT/Results"
  print -r -- "$(date '+%Y-%m-%d %H:%M') | $(scutil --get ComputerName 2>/dev/null) | $MODE | ${START} -> ${END} GB | ${(j:; :)DONE}$( (( ${#FAILED} )) && print " | FAILED: ${(j:; :)FAILED}")" >> "$ROOT/Results/space-log.txt"
fi
rm -f /tmp/att-space.err
