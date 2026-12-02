#!/bin/zsh
# =============================================================================
#  att-models.zsh  -  move LM Studio models between Macs (v1, Nov 16 2026)
# =============================================================================
#  LM Studio keeps every model in   ~/.lmstudio/models/<publisher>/<model>/
#  e.g.  ~/.lmstudio/models/lmstudio-community/Qwen3.5-9B-MLX-4bit/
#  It only sees a model if that two-level folder layout is kept exactly
#  (that's what caused the "dependent model" error on Nov 6). This script
#  copies whole model folders and keeps the layout, so it can't go wrong.
#
#  Lives in: Adam Talks Tech Tests/AI Tests
#  Models on the LaCie: Adam Talks Tech Tests/AI Tests/LM Studio Models/
#
#  1) SAVE  (once, on the Mac that downloaded them, e.g. the Mac Studio)
#     zsh att-models.zsh save
#     Lists the models in this Mac's LM Studio, you pick which, and it copies
#     them onto the LaCie (LM Studio Models folder), keeping the layout.
#
#  2) LOAD  (on each test Mac, LaCie plugged in)
#     zsh att-models.zsh load
#     Lists the models on the LaCie, you pick which, checks free space, copies
#     them into ~/.lmstudio/models on this Mac, then lists what LM Studio sees.
#     Models load from the Mac's own SSD, so load time is a fair result.
#
#  3) CLEAN (when a loaner is about to ship, or to free space)
#     zsh att-models.zsh clean
#     Lists the models in this Mac's LM Studio and deletes the ones you pick
#     (asks first). Never touches the LaCie.
#
#  4) GET   (automatic - the test scripts call this for you)
#     zsh att-models.zsh get gemma-3-4b-it-GGUF Qwen3.5-9B-MLX-4bit ...
#     For each model folder named: if this Mac already has it, does nothing.
#     If not, finds it on the kit / any plugged-in drive and copies it in,
#     then restarts LM Studio so it sees it. No questions asked.
#     lmstudio-bench.sh and att-stacker.zsh run this first, so you never
#     have to remember a separate load step.
#
#  5) RESTORE (Dec 2 - Double-click 24 Restore AI Models)
#     zsh att-models.zsh restore
#     Puts back every model the AI tests use on a Mac this size (Qwen 9B + Gemma on
#     every Mac; + Qwen 27B 4-bit and the MoE on 24GB+), from any plugged-in drive,
#     with live progress. Replaces half-deleted copies, then checks LM Studio lists them.
#
#  Quit LM Studio before load/clean so it rescans when it opens again.
# =============================================================================

zmodload zsh/datetime
NAME="Adam Talks Tech Tests"
LOCAL="${LMS_MODELS:-$HOME/.lmstudio/models}"
DEFAULT_LOCAL="$HOME/.lmstudio/models"
HEADROOM_GB=${HEADROOM_GB:-30}
LMS_BIN=$(command -v lms 2>/dev/null); [[ -x $LMS_BIN ]] || LMS_BIN="$HOME/.lmstudio/bin/lms"

# Dec 2 (MacBook Air): the model files were on the Mac but LM Studio didn't list them, so every AI test
# skipped with "isn't downloaded". LM Studio's Settings can move its models folder, so use the folder
# LM Studio is actually set to (from its settings file) instead of assuming ~/.lmstudio/models.
lms_models_dir() {
  local s="$HOME/.lmstudio/settings.json" d
  [[ -r $s ]] || return 1
  d=$(jq -r '[paths(scalars) as $p | {k: ($p|map(tostring)|join(".")), v: getpath($p)}
        | select((.k|test("downloadsFolder|modelsDir|modelsFolder|modelsDirectory|models_dir";"i")) and (.v|type)=="string")
        | .v][0] // empty' "$s" 2>/dev/null)
  d=${d/#\~/$HOME}
  [[ -n $d && -d $d ]] && print -r -- "$d"
}
if [[ -z $LMS_MODELS ]]; then _D=$(lms_models_dir); [[ -n $_D ]] && LOCAL=$_D; fi

# Find the LaCie copy of LM Studio Models
# Model source: the "LM Studio Models" folder next to this script if it has models
# (folder dragged into ~/Downloads), otherwise the copy on a plugged-in drive.
LACIE=""
_HERE=${0:A:h}
[[ -n "$(print -l "$_HERE/LM Studio Models"/*/*(N/))" ]] && LACIE="$_HERE/LM Studio Models"
[[ -z $LACIE ]] && for d in /Volumes/*/"$NAME"/"AI Tests"/"LM Studio Models"(N/); do LACIE=$d; break; done

size_gb() { du -sk "$1" 2>/dev/null | awk '{printf "%.1f", $1/1048576}'; }
free_kb() { df -k "$1" | awk 'NR==2{print $4}'; }

# List model folders (publisher/model) under a root
list_models() {
  local root=$1 p m
  for p in "$root"/*(N/); do
    for m in "$p"/*(N/); do print -r -- "${p:t}/${m:t}"; done
  done
}

pick() {   # $1 = root; prints chosen relative paths, one per line
  local root=$1 i n
  local -a models chosen
  models=("${(@f)$(list_models "$root")}")
  [[ -z ${models[1]} ]] && { print -u2 "No models found in $root"; return 1; }
  for (( i = 1; i <= ${#models}; i++ )); do
    printf "  %2d) %-60s %6s GB\n" $i "${models[$i]}" "$(size_gb "$root/${models[$i]}")" >&2
  done
  print -n -u2 "Which? (numbers with spaces, or a = all): "; read -r ans
  if [[ $ans == a ]]; then chosen=($models)
  else for n in ${=ans}; do [[ $n == <1-> && $n -le ${#models} ]] && chosen+=("${models[$n]}"); done; fi
  print -l -- $chosen
}

copy_models() {   # $1 from root, $2 to root, rest = relative model paths
  local from=$1 to=$2 rel need have pid done_kb t0 pct
  shift 2
  for rel in "$@"; do
    [[ -d "$to/$rel" ]] && { print "  Already there: $rel (skipped)"; continue; }
    need=$(du -sk "$from/$rel" | awk '{print $1}')
    have=$(free_kb "$to")
    if (( have - need < HEADROOM_GB * 1048576 )); then
      print "  !! Not enough room for $rel ($(size_gb "$from/$rel") GB). Keeps ${HEADROOM_GB}GB spare."; continue
    fi
    print "  Copying $rel ($(size_gb "$from/$rel") GB)..."
    mkdir -p "$to/${rel:h}"
    t0=$EPOCHSECONDS
    # Dec 2 (Adam: live progress): copy in the background, show GB copied every 2 s
    ditto "$from/$rel" "$to/$rel" & pid=$!
    while kill -0 $pid 2>/dev/null; do
      done_kb=$(du -sk "$to/$rel" 2>/dev/null | awk '{print $1+0}')
      (( need > 0 )) && pct=$(( done_kb * 100 / need )) || pct=0
      (( pct > 100 )) && pct=100
      printf "\r    copying... %5.1f of %.1f GB  (%3d%%)  %ds " $(( done_kb / 1048576.0 )) $(( need / 1048576.0 )) $pct $(( EPOCHSECONDS - t0 ))
      sleep 2
    done
    wait $pid || { print "\n  !! Copy failed: $rel"; rm -rf -- "$to/$rel"; continue; }
    print "\r    copied $(size_gb "$to/$rel") GB in $(( EPOCHSECONDS - t0 ))s                       "
  done
}

# Dec 2: a model folder only counts if its weight files are really there. The MacBook Air had model
# folders left after a space clear with the weights gone, so LM Studio listed nothing and the tests
# skipped. With a drive copy to compare, it also has to be at least 98% of the drive copy's size.
model_complete() {   # $1 = local model folder, $2 = drive copy (optional)
  local w=( "$1"/**/*.(gguf|safetensors)(N.L+1048576) )
  (( ${#w} )) || return 1
  [[ -n $2 && -d $2 ]] && (( $(du -sk "$1" | awk '{print $1}') < $(du -sk "$2" | awk '{print $1}') * 98 / 100 )) && return 1
  return 0
}

# Every place a kit/drive copy of the models could be (kit folder next to this script first)
all_sources() {
  local d
  for d in "$_HERE/LM Studio Models"(N/) \
           /Volumes/*/"$NAME"/"AI Tests"/"LM Studio Models"(N/) \
           /Volumes/*/*/"$NAME"/"AI Tests"/"LM Studio Models"(N/) \
           /Volumes/*/*/*/"$NAME"/"AI Tests"/"LM Studio Models"(N/) \
           /Volumes/*/"ATT Spare (not copied)"/"AI Tests"/"LM Studio Models"(N/); do
    print -r -- "$d"
  done
}

# Find publisher/model for a model folder name (case-insensitive) under a root
find_rel() {   # $1 root  $2 name
  local m
  for m in "$1"/*/*(N/); do [[ ${(L)m:t} == ${(L)2} ]] && { print -r -- "${m:h:t}/${m:t}"; return 0; }; done
  return 1
}

lms_up() { local i; for i in {1..30}; do "$LMS_BIN" ls --json >/dev/null 2>&1 && return 0; sleep 2; done; return 1; }
lms_lists() {   # $1 model folder name -> 0 if LM Studio's own model list has it
  "$LMS_BIN" ls --json 2>/dev/null | jq -e --arg n "$1" '(if type=="array" then . else (.models // .llms // []) end)
    | any(.[]; ((.path // "") + " " + (.modelKey // .key // "")) | ascii_downcase | contains($n|ascii_downcase))' >/dev/null 2>&1
}
# Dec 2: after the files are in place, make sure LM Studio actually lists each one. If not: restart it so it
# rescans, check again, and if it still can't see them say exactly that (instead of the tests saying
# "isn't downloaded" and skipping).
ensure_listed() {
  [[ -x $LMS_BIN ]] || return 0
  local n; local -a hidden still
  pgrep -xq "LM Studio" || { open -ga "LM Studio"; sleep 8; }
  lms_up
  for n in "$@"; do find_rel "$LOCAL" "$n" >/dev/null && ! lms_lists "$n" && hidden+=($n); done
  (( ${#hidden} )) || return 0
  print "  LM Studio doesn't list ${(j:, :)hidden} yet. Restarting it so it rescans its models folder..."
  "$LMS_BIN" server stop >/dev/null 2>&1; osascript -e 'quit app "LM Studio"' >/dev/null 2>&1
  local i; for i in {1..30}; do pgrep -xq "LM Studio" || break; sleep 1; done
  open -ga "LM Studio"; sleep 15; lms_up
  for n in $hidden; do lms_lists "$n" || still+=($n); done
  (( ${#still} )) || { print "  LM Studio sees them now."; return 0; }
  local ver=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "/Applications/LM Studio.app/Contents/Info.plist" 2>/dev/null)
  print ""
  print "  !! LM Studio ${ver:+$ver }still doesn't list: ${(j:, :)still}"
  print "     The files ARE on this Mac, in: $LOCAL"
  print "     Fix: 1) update LM Studio (the other Macs are on 0.4.28)  2) open LM Studio > My Models"
  print "          3) if they're still missing, check LM Studio's Settings for the models folder: it should be $LOCAL"
  print "     Then rerun. Tests that need these models will skip and log nothing."
  print ""
  return 1
}

restart_lmstudio() {
  pgrep -xq "LM Studio" || return 0
  print "  Restarting LM Studio so it sees the new model(s)..."
  osascript -e 'quit app "LM Studio"' >/dev/null 2>&1
  local i; for i in {1..30}; do pgrep -xq "LM Studio" || break; sleep 1; done
  open -ga "LM Studio"; sleep 12
}

get_models() {   # model folder names -> exit codes: 0 ok, 10 copied, 1 missing, 3 LM Studio can't see
  local want rel src s slabel copied=0 missing=0 hidden=0 drv
  mkdir -p "$LOCAL"
  for want in "$@"; do
    # find a drive copy first (used to check the local copy is complete)
    src=""; drv=""
    for s in "${(@f)$(all_sources)}"; do [[ -n $s ]] && drv=$(find_rel "$s" "$want") && { src=$s; break; }; done
    if rel=$(find_rel "$LOCAL" "$want"); then
      if model_complete "$LOCAL/$rel" "${src:+$src/$drv}"; then print "  On this Mac: $rel"; continue; fi
      if [[ -n $src ]]; then
        print "  $rel is on this Mac but incomplete (weights missing or partly deleted). Replacing it..."
        rm -rf -- "$LOCAL/$rel"
      else
        print "  !! $rel is on this Mac but incomplete, and no plugged-in drive has a copy. Plug in the test drive and rerun."
        missing=1; continue
      fi
    fi
    # LM Studio's folder was moved in its Settings, but an older copy sits in ~/.lmstudio/models: move it over
    if [[ $LOCAL != $DEFAULT_LOCAL ]] && rel=$(find_rel "$DEFAULT_LOCAL" "$want") && model_complete "$DEFAULT_LOCAL/$rel"; then
      mkdir -p "$LOCAL/${rel:h}" && mv "$DEFAULT_LOCAL/$rel" "$LOCAL/$rel" 2>/dev/null \
        && { print "  Moved $rel into LM Studio's models folder ($LOCAL)"; copied=1; continue; }
    fi
    if [[ -z $src ]]; then
      print "  !! $want isn't on this Mac or any plugged-in drive. Plug in the test drive and rerun."; missing=1; continue
    fi
    [[ $src == /Volumes/* ]] && slabel=${${src#/Volumes/}%%/*} || slabel="the test folder"
    print "  Copying $want from $slabel..."
    HEADROOM_GB=${GET_HEADROOM_GB:-5} copy_models "$src" "$LOCAL" "$drv"
    [[ -d "$LOCAL/$drv" ]] && copied=1 || { missing=1
      print "     Free space with: zsh att-models.zsh clean (or att-get.zsh free), then rerun."; }
  done
  (( copied )) && restart_lmstudio
  ensure_listed "$@" || hidden=1
  (( missing )) && return 1
  (( hidden )) && return 3
  (( copied )) && return 10
  return 0
}

case ${1:-} in
  park)
    # park <keep-folder> <name-glob>: move every other model folder matching the glob out of
    # LM Studio's folder (to ~/.lmstudio/parked-models, nothing deleted) so LM Studio can only
    # pick the build we want. Used for Gemma: LM Studio lists the MLX and GGUF builds under
    # one name and loads the MLX one. Put them back with: att-models.zsh unpark
    keep=$2; glob=$3; PARK="$HOME/.lmstudio/parked-models"; moved=0
    for m in "$LOCAL"/*/*(N/); do
      [[ ${(L)m:t} == ${(L)~glob} && ${(L)m:t} != ${(L)keep} ]] || continue
      mkdir -p "$PARK/${m:h:t}"
      mv "$m" "$PARK/${m:h:t}/" && { print "  Set aside (not deleted): ${m:h:t}/${m:t} -> ~/.lmstudio/parked-models"; moved=1; }
    done
    (( moved )) && { restart_lmstudio; exit 10; }
    exit 0
    ;;
  unpark-hub)
    # Nov 30: put back the LM Studio hub manifest(s) that lmstudio-bench.sh set aside to split the 27B builds
    PH="$HOME/.lmstudio/parked-hub"
    for d in "$PH"/**/(model.yaml|manifest.json)(N.:h); do t="$HOME/.lmstudio${d#$PH}"; mkdir -p "${t:h}"; mv "$d" "$t" && print "  Put back: ${t#$HOME/}"; done
    restart_lmstudio; exit 0
    ;;
  unpark)
    PARK="$HOME/.lmstudio/parked-models"
    for m in "$PARK"/*/*(N/); do mkdir -p "$LOCAL/${m:h:t}"; mv "$m" "$LOCAL/${m:h:t}/" && print "  Put back: ${m:h:t}/${m:t}"; done
    restart_lmstudio; exit 0
    ;;
  get)
    shift
    get_models "$@"; exit $?
    ;;
  restore)
    # Dec 2 (Adam: "make a script that copies those, it keeps deleting models"): every model the AI
    # tests load on a Mac this size, from any plugged-in drive, with progress.
    RAM=$(( $(sysctl -n hw.memsize) / 1073741824 ))
    want=(Qwen3.5-9B-MLX-4bit gemma-3-4b-it-GGUF)
    (( RAM >= 24 )) && want+=(Qwen3-30B-A3B-MLX-4bit Qwen3.8-27B-MLX-4bit)
    print "ATT AI models for this Mac (${RAM}GB): ${(j:, :)want}"
    [[ -n "$(all_sources)" ]] || { print "\n!! No test drive with AI Tests/LM Studio Models is plugged in."
      print "   Plug in the LaCie, Extreme Pro or PROBLADE (not the OWC: it has no models) and run this again."; exit 1; }
    print "Free on this Mac: $(( $(free_kb "$HOME") / 1048576 )) GB\n"
    get_models $want; rc=$?
    rmdir "$LOCAL"/*(N/^F) 2>/dev/null   # empty publisher folders left by an old space clear
    print "\nLM Studio lists:"
    "$LMS_BIN" ls 2>/dev/null | sed 's/^/  /' || list_models "$LOCAL" | sed 's/^/  /'
    case $rc in
      0|10) print "\nAll set. Qwen 9B and Gemma are protected from Free Up Space now, so they stay put." ;;
      3)    print "\n!! The files are on this Mac but LM Studio still doesn't list them. Photo this window for Claude." ;;
      *)    print "\n!! Some models couldn't be copied (see the !! lines above). Photo this window for Claude." ;;
    esac
    exit $rc
    ;;
  save)
    [[ -n $LACIE ]] || { print "Plug in the LaCie (can't find $NAME/AI Tests/LM Studio Models)."; exit 1; }
    [[ -d $LOCAL ]] || { print "No LM Studio models on this Mac ($LOCAL)."; exit 1; }
    print "Models in this Mac's LM Studio:"
    sel=("${(@f)$(pick "$LOCAL")}") ; [[ -z ${sel[1]} ]] && exit 0
    copy_models "$LOCAL" "$LACIE" $sel
    print "\nOn the LaCie now:"; list_models "$LACIE" | sed 's/^/  /'
    ;;
  load)
    [[ -n $LACIE ]] || { print "Plug in the LaCie (can't find $NAME/AI Tests/LM Studio Models)."; exit 1; }
    pgrep -xq "LM Studio" && print "Tip: quit LM Studio first so it picks up the new models when it reopens."
    mkdir -p "$LOCAL"
    print "Models on the LaCie (free on this Mac: $(( $(free_kb "$HOME") / 1048576 )) GB):"
    sel=("${(@f)$(pick "$LACIE")}") ; [[ -z ${sel[1]} ]] && exit 0
    copy_models "$LACIE" "$LOCAL" $sel
    print "\nLM Studio on this Mac now has:"
    if [[ -x $HOME/.lmstudio/bin/lms ]]; then "$HOME/.lmstudio/bin/lms" ls 2>/dev/null | sed 's/^/  /'
    else list_models "$LOCAL" | sed 's/^/  /'; fi
    ;;
  clean)
    [[ -d $LOCAL ]] || { print "No LM Studio models on this Mac."; exit 0; }
    pgrep -xq "LM Studio" && print "Quit LM Studio first." && exit 1
    print "Models on THIS Mac:"
    sel=("${(@f)$(pick "$LOCAL")}") ; [[ -z ${sel[1]} ]] && exit 0
    for rel in $sel; do
      [[ -n $rel && -d "$LOCAL/$rel" && "$LOCAL/$rel" == "$LOCAL/"*/* ]] || continue
      print -n "  Delete $rel from this Mac? (y/n) "; read -r yn
      [[ $yn == [yY]* ]] && rm -rf -- "$LOCAL/$rel" && print "  Deleted."
    done
    rmdir "$LOCAL"/*(N/^F) 2>/dev/null   # drop empty publisher folders
    print "Free now: $(( $(free_kb "$HOME") / 1048576 )) GB"
    ;;
  *)
    print "Usage: zsh att-models.zsh save | load | clean | restore | get <model folder>...   (see the top of this file)"; exit 1 ;;
esac
