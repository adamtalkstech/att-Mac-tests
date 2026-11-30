#!/bin/zsh
ATT_STEP=17L
source "${0:A:h:h}/Tools/att-card.zsh" 2>/dev/null || { print "Can't find Tools/att-card.zsh. Run Update Scripts first."; exit 1; }
source "${0:A:h:h}/Tools/att-appmem.zsh"
# =============================================================================
#  att-loaded.zsh  -  Clean vs Loaded: does more RAM make your work faster?  (v1, Nov 30 2026)
# =============================================================================
#  Replaces App RAM / the stacker / Real Day creator as THE RAM test (those depended on scripts
#  driving Final Cut, Logic and Numbers, which macOS 27 keeps breaking). Only uses apps that
#  script reliably: Apple's RAW engine (sips), HandBrakeCLI, LM Studio, Safari. No Adobe.
#
#  CLEAN run  (nothing else open):  200 RAW photos -> JPEG (Apple RAW engine, no Adobe), HandBrake 4K->1080p (VideoToolbox),
#                                   Qwen 9B writing speed (Roman 10 prompt)
#  LOADED run (memory full like a real day: the same 80 Safari tabs + Qwen 9B loaded the whole time):
#                                   the same three tasks
#  Card: each task clean -> loaded and how much slower, plus swap, worst memory pressure, SSD written
#  and memory used during the loaded run. Same load on every Mac, so the 16 vs 24 vs 32GB gap is RAM.
#
#  No Adobe (2-Mac sign-in limit): the photo task uses macOS's own RAW engine.
#  RUN:    double-click "10 Clean vs Loaded (RAM test)". About 25-30 min, hands off.
#  Options in front: SKIP="photos hb media qwen"  TABS=80
# =============================================================================
zmodload zsh/datetime
HERE=${0:A:h}; ROOT=${HERE:h}; TOOLS="$ROOT/Tools"
[[ $ROOT == $HOME/Downloads/"Adam Talks Tech Tests" ]] || { print "Run this from ~/Downloads/Adam Talks Tech Tests."; exit 1; }
MACNAME=$(scutil --get ComputerName 2>/dev/null); MACNAME=${MACNAME:-$(hostname -s)}
RAM_GB=$(( $(sysctl -n hw.memsize) / 1073741824 ))
TABS=${TABS:-80}
OUT="$ROOT/Results/$MACNAME/Memory"; mkdir -p "$OUT"
STAMP=$(date +%Y-%m-%d_%H-%M)
CARD="$OUT/loaded_${STAMP}.txt"; SAMPLES="$OUT/loaded_${STAMP}_samples.csv"; LOGF="$OUT/loaded_${STAMP}_log.txt"
want() { [[ " $SKIP " != *" $1 "* ]]; }
say_() { local nl=$'\n'; print -r -- "${*//\\n/$nl}" | tee -a "$LOGF"; }   # Nov 30: "\n" printed literally before

# ---------- what this Mac has ----------
SITES=("${(@f)$(sed -n "/^SITES=(/,/^)/p" "$HERE/att-tabtest.zsh" | grep -o "https://[^']*")}")
(( ${#SITES} >= TABS )) || { print "Couldn't read the $TABS test sites from att-tabtest.zsh."; exit 1; }
LMS=$(command -v lms 2>/dev/null); [[ -z $LMS ]] && LMS="$HOME/.lmstudio/bin/lms"
key_for() { "$LMS" ls --json 2>/dev/null | jq -r --arg p "$1" '(if type=="array" then . else (.models // .llms // []) end)
  | [ .[] | select((((.path // "") + " " + (.modelKey // .key // "")) | test($p; "i"))) ][0] | (.modelKey // .key) // empty' 2>/dev/null; }
Q9=""; [[ -x $LMS ]] && { Q9=$(key_for 'qwen3\.5-9b-mlx-4bit'); [[ -z $Q9 ]] && Q9=$(key_for 'qwen3\.5-9b'); }
if [[ -z $Q9 ]] && [[ -f "$ROOT/AI Tests/att-models.zsh" ]]; then
  zsh "$ROOT/AI Tests/att-models.zsh" get Qwen3.5-9B-MLX-4bit >/dev/null 2>&1; Q9=$(key_for 'qwen3\.5-9b')
fi
HB=""; for c in "$ROOT/HandBrake Test/HandBrakeCLI" /opt/homebrew/bin/HandBrakeCLI /usr/local/bin/HandBrakeCLI; do [[ -x $c ]] && { HB=$c; break; }; done
[[ -z $HB ]] && HB=$(command -v HandBrakeCLI 2>/dev/null)
SRC=""; for f in "$ROOT/HandBrake Test"/*.(mov|mp4|mkv|m4v|MOV|MP4)(N) /Volumes/*/"Adam Talks Tech Tests"/"HandBrake Test"/*.(mov|mp4|MOV|MP4)(N); do SRC=$f; break; done
[[ -z $HB ]] && for c in /Volumes/*/"Adam Talks Tech Tests"/"HandBrake Test"/HandBrakeCLI(N); do HB=$c; break; done
# Nov 30 (Adam: "it should be going with the run order"): no HandBrakeCLI on this Mac = set it up here,
# same as the HandBrake test does (dmg from Apps & Installers / a drive, else HandBrake's GitHub, v1.11.2).
if [[ -z $HB ]]; then
  _dmg=$(print -l "$ROOT/Apps & Installers"/HandBrakeCLI-*.dmg(N) /Volumes/*/"Adam Talks Tech Tests"/"Apps & Installers"/HandBrakeCLI-*.dmg(N) | head -1)
  if [[ -z $_dmg ]]; then
    print "Setting up HandBrakeCLI (one time): downloading 1.11.2 from HandBrake's GitHub..."
    curl -fsL -o "$TMPDIR/HandBrakeCLI-1.11.2.dmg" "https://github.com/HandBrake/HandBrake/releases/download/1.11.2/HandBrakeCLI-1.11.2.dmg" && _dmg="$TMPDIR/HandBrakeCLI-1.11.2.dmg"
  fi
  if [[ -n $_dmg ]]; then
    _mnt=$(mktemp -d); mkdir -p "$ROOT/HandBrake Test"
    if hdiutil attach -nobrowse -readonly -mountpoint "$_mnt" "$_dmg" >/dev/null 2>&1; then
      cp "$_mnt/HandBrakeCLI" "$ROOT/HandBrake Test/HandBrakeCLI" 2>/dev/null; hdiutil detach "$_mnt" -quiet
      chmod +x "$ROOT/HandBrake Test/HandBrakeCLI" 2>/dev/null; xattr -d com.apple.quarantine "$ROOT/HandBrake Test/HandBrakeCLI" 2>/dev/null
      [[ -x "$ROOT/HandBrake Test/HandBrakeCLI" ]] && { HB="$ROOT/HandBrake Test/HandBrakeCLI"; print "  HandBrakeCLI set up."; }
    fi
  fi
fi
# Nov 30: a Mac without the big test files (a laptop for a quick check) can run straight off a plugged-in test drive
[[ $SRC == /Volumes/* ]] && NOTE+=("Test movie read from the drive (${${SRC#/Volumes/}%%/*}): fine for a check; the queue copies it onto the Mac for real runs.")
[[ -z $SRC ]] && SKIP="$SKIP media"
[[ -z $HB || -z $SRC ]] && { SKIP="$SKIP hb"; NOTE+=("!! HandBrakeCLI couldn't be set up (no dmg on a drive, no internet) or no Tears of Steel file: HandBrake part skipped, card held."); }
[[ -z $Q9 ]] && { SKIP="$SKIP qwen"; NOTE+=("Qwen 9B isn't on this Mac and couldn't be copied: the load and the Qwen part use Safari only."); }

print "================ ATT Clean vs Loaded (RAM test) ================" | tee "$LOGF"
print "Mac: $MACNAME | $(sysctl -n machdep.cpu.brand_string) | ${RAM_GB}GB" | tee -a "$LOGF"
print "Tasks: $(want photos && print '200 RAW photos to JPEG (Apple RAW engine), ')$(want hb && print 'HandBrake VideoToolbox, ')$(want media && print 'Apple media-engine exports (4K HEVC, ProRes 422, heavy clip), ')$(want qwen && print 'Qwen 9B speed')" | tee -a "$LOGF"
print "Load: $TABS Safari tabs$([[ -n $Q9 ]] && print ' + Qwen 9B loaded') the whole loaded run" | tee -a "$LOGF"
print "Hands off, about 20 min. Don't use the Mac." | tee -a "$LOGF"
[[ -n $ATT_EXPERIMENT ]] && print "EXPERIMENT: this Mac's results print EXP lines and never go in the sheet." | tee -a "$LOGF"
(( ${#NOTE} )) && print -l "  ${^NOTE}" | tee -a "$LOGF"
print "================================================================" | tee -a "$LOGF"
sudo -v 2>/dev/null   # (optional) lets the background-service wake-up reach the root ones

# ---------- memory sampler (every 5 s): phase, swap GB, pressure level, memory used GB, compressed GB ----------
ssd_written_bytes() { ioreg -c IOBlockStorageDriver -r -w0 2>/dev/null | grep -o '"Bytes (Write)"=[0-9]*' | cut -d= -f2 | awk '{s+=$1} END{printf "%.0f", s}'; }
swap_gb() { sysctl -n vm.swapusage 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="used"){v=$(i+2); u=substr(v,length(v)); v+=0; if(u=="G")v*=1024; printf "%.2f", v/1024}}'; }
print "time,phase,swap_GB,pressure_level,mem_used_GB,compressed_GB" > "$SAMPLES"
( trap 'exit 0' TERM
  while true; do
    m=$(att_mem_used)
    print "$(date +%H:%M:%S),$(cat /tmp/att-loaded-phase 2>/dev/null),$(swap_gb),$(sysctl -n kern.memorystatus_vm_pressure_level 2>/dev/null),${m%%|*},$(print $m | cut -d'|' -f4)" >> "$SAMPLES"
    sleep 5
  done ) &!
SAMPLER=$!
# Nov 30: these REPLACED att-card's traps, so paused background services (Spotlight, Photos, etc.) were never
# woken after a run or a Control-C, and Final Cut wouldn't open afterward. Now they chain to att-card's.
trap 'kill $SAMPLER 2>/dev/null; rm -f /tmp/att-loaded-phase; att_resume_bg; att_sync_results; att_upload_results; att_refresh_next' EXIT
trap 'print "\nStopped."; tick_stop; kill $SAMPLER 2>/dev/null; rm -f /tmp/att-loaded-phase; att_resume_bg; att_sync_results; att_upload_results; exit 130' INT TERM HUP
phase() { print -r -- "$1" > /tmp/att-loaded-phase; }

# Nov 30 (Adam: "I like when the terminal shows progress"): while a task runs, show a live
# "working... 0:45" counter on the same line (screen only, not the log). Extra info per task via $1.
TICK_PID=""
tick_start() { ( local t0=$EPOCHSECONDS e; while sleep 5; do e=$(( EPOCHSECONDS - t0 )); printf "\r    working... %d:%02d %s   " $(( e / 60 )) $(( e % 60 )) "$($1 2>/dev/null)"; done ) &! TICK_PID=$!; }
tick_stop() { [[ -n $TICK_PID ]] && kill $TICK_PID 2>/dev/null; TICK_PID=""; printf "\r%60s\r" ""; }
jpg_count() { print "($(ls "$TMPDIR/att-loaded-jpg" 2>/dev/null | wc -l | tr -d ' ') of 200 photos)"; }
mem_now() { local m=$(att_mem_used 2>/dev/null); [[ -n $m ]] && print "(memory used ${m%%|*} GB, swap $(swap_gb) GB)"; }
# ---------- the three tasks ----------
typeset -A T   # T[clean:lr] = seconds etc.
# Nov 30 (Adam: "can't use Adobe at all"): Adobe allows 2 signed-in Macs, so the RAM test uses no Adobe.
# Photo task = 200 of the test RAWs converted to full-size JPEG by Apple's own RAW engine (sips: the same
# Core Image RAW decoder Photos and Preview use), 6 at a time. Built into macOS, no sign-in, never hangs.
# Nov 30: Adam's own open-gate clip (5088x3392 10-bit HEVC, 2:34) downscaled to 4K HEVC = the heavy export where RAM shows
SIXK=""; for f in "$ROOT/Memory Test"/(Heavy|6K)\ test\ clip.*(N) /Volumes/*/"Adam Talks Tech Tests"/"Memory Test"/(Heavy|6K)\ test\ clip.*(N); do SIXK=$f; break; done
# Nov 30 (Adam: "we want the heavy clip on all of them"): copy it onto this Mac the first time a drive has it
# (3.6 GB, needs 20 GB free), so later runs don't need the drive. No clip anywhere = the card is held.
if [[ -n $SIXK && $SIXK == /Volumes/* && $SIXK != "$ROOT"/* && -d "$ROOT/Memory Test" ]]; then
  if (( $(df -k "$ROOT" | awk 'NR==2{print $4}') > 20971520 )); then :
  else print "Not enough free space to copy the heavy clip onto this Mac: using it straight from the drive."; fi
  if (( $(df -k "$ROOT" | awk 'NR==2{print $4}') > 20971520 )); then
    print "Copying the heavy test clip onto this Mac (one time, ~3.6 GB)..."
    _c0=$EPOCHREALTIME
    if cp "$SIXK" "$ROOT/Memory Test/${SIXK:t}.part" && mv "$ROOT/Memory Test/${SIXK:t}.part" "$ROOT/Memory Test/${SIXK:t}"; then
      SIXK="$ROOT/Memory Test/${SIXK:t}"; printf "  Heavy clip copied (%.0fs). Next runs on this Mac skip this.\n" $(( EPOCHREALTIME - _c0 ))
    else rm -f "$ROOT/Memory Test/${SIXK:t}.part"; print "  Copy failed: using the clip straight from the drive this time."; fi
  fi
fi
[[ -z $SIXK ]] && { print "\n!! Heavy test clip not found: plug in a test drive that has Memory Test/Heavy test clip.mov."; print "   The run goes on, but the card will be held (not logged) until it's rerun with the clip.\n"; afplay /System/Library/Sounds/Sosumi.aiff 2>/dev/null; } | tee -a "$LOGF"
RAWDIR="$ROOT/Lightroom Test/RAWs"
if [[ ! -d $RAWDIR ]] || (( $(ls "$RAWDIR" 2>/dev/null | wc -l) < 200 )); then
  for d in /Volumes/*/"Adam Talks Tech Tests"/"Lightroom Test"/RAWs(N/); do RAWDIR=$d; break; done
fi
run_photos() {
  want photos || return 0
  [[ -d $RAWDIR ]] || { say_ "  !! No Lightroom Test/RAWs folder on this Mac: photo task skipped."; return 0; }
  say_ "\n[$(date +%H:%M:%S)] $1: 200 RAW photos -> JPEG with Apple's RAW engine (6 at a time)..."
  local out="$TMPDIR/att-loaded-jpg"; rm -rf "$out"; mkdir -p "$out"
  local -a raws; raws=("$RAWDIR"/*.(ARW|arw|RW2|rw2|CR3|cr3|NEF|nef|DNG|dng)(N.L+1000000om))   # skip the 3 empty files
  raws=(${${(o)raws}[1,200]})
  (( ${#raws} >= 200 )) || say_ "  (only ${#raws} RAW files found)"
  local t0=$EPOCHREALTIME
  tick_start jpg_count
  print -l -- $raws | xargs -P 6 -I{} sh -c 'sips -s format jpeg -s formatOptions 100 "$1" --out "$2/$(basename "$1").jpg" >/dev/null 2>&1' _ {} "$out"
  tick_stop
  local s=$(( EPOCHREALTIME - t0 )) n=$(ls "$out" | wc -l | tr -d ' ')
  if (( n >= ${#raws} - 2 && n > 0 )); then T[${1}:photos]=$(printf "%.2f" $s); say_ "  RAW -> JPEG: ${T[${1}:photos]}s ($n files)"
  else say_ "  !! Only $n of ${#raws} photos converted."; fi
  rm -rf "$out"
}
run_hb() {
  want hb || return 0
  say_ "\n[$(date +%H:%M:%S)] $1: HandBrake 4K -> 1080p, VideoToolbox H.265..."
  local out="$TMPDIR/att-loaded-hb.mp4" t0=$EPOCHREALTIME
  tick_start mem_now
  "$HB" -i "$SRC" -o "$out" --preset "Fast 1080p30" -e vt_h265 > "$OUT/.hb_$1.log" 2>&1
  local rc=$? s=$(( EPOCHREALTIME - t0 )); tick_stop
  if (( rc == 0 )) && [[ -s $out ]]; then T[${1}:hb]=$(printf "%.2f" $s); say_ "  HandBrake: ${T[${1}:hb]}s"
  else say_ "  !! HandBrake failed (exit $rc)."; fi
  rm -f "$out"
}
# Nov 30 (Adam: "make it use the media encoders for video"): Apple's own export pipeline (AVFoundation,
# the frameworks Final Cut and Compressor export through) via macOS's built-in avconvert: the first 3 min of
# the 4K test movie (like the 3-min Final Cut export) to 4K HEVC and to ProRes 422, both on the media engine.
typeset -A AVWAY   # which avconvert way worked per export (mov / mp4 / whole), so loaded matches clean
run_media() {   # $1 = clean|loaded
  want media || return 0
  local preset label key out t0 rc s way
  local keys=(hevc prores); [[ -n $SIXK ]] && keys+=(sixk)
  for key in $keys; do
    local src=$SRC
    case $key in
      sixk)   preset=PresetHEVC3840x2160; src=$SIXK; label="Open gate 5K -> 4K HEVC (heavy)" ;;
      hevc)   preset=PresetHEVC3840x2160;       label="4K HEVC (media engine)" ;;
      prores) preset=PresetAppleProRes422LPCM;  label="ProRes 422 (media engine)" ;;
    esac
    # Nov 30: no mdls here: Spotlight (mds) is paused for the test, so mdls hung forever on every Mac
    local what="3 min of 4K"; [[ $key == sixk ]] && what="heavy clip (whole 2:34)"
    say_ "\n[$(date +%H:%M:%S)] $1: Apple export, $what -> $label..."
    local dur=(--start 0 --duration 180); [[ $key == sixk ]] && dur=()   # heavy clip: whole clip
    # Nov 30: HEVC from Tears of Steel failed on the MacBook (exit 205, "completed with error:1") while
    # ProRes and the heavy clip worked. Try fallbacks in order; the loaded phase reuses whatever worked clean.
    local -a tries; tries=(${(s:;:)${AVWAY[$key]:-mov;mp4;whole;hq}})
    rc=1
    [[ ${AVWAY[$key]} == none ]] && { say_ "  (skipped: failed in the clean phase too)"; continue; }
    for way in $tries; do
      local ext=mov d=($dur) pr=$preset; [[ $way == mp4 ]] && ext=mp4; [[ $way == whole ]] && d=()
      # Nov 30: both M5 Pro Macs failed all 3 ways on Tears of Steel -> 3840x2160 HEVC (the M6 iMac did it in 42 s).
      # Last try: HEVC at the movie's own size (no scaling), same 3 minutes.
      [[ $way == hq ]] && pr=PresetHEVCHighestQuality
      out="$TMPDIR/att-loaded-$key.$ext"; rm -f "$out"
      t0=$EPOCHREALTIME
      tick_start mem_now
      avconvert --source "$src" --preset $pr --output "$out" $d --replace > "$OUT/.av_${1}_$key.log" 2>&1
      rc=$?; tick_stop; s=$(( EPOCHREALTIME - t0 ))
      if (( rc == 0 )) && [[ -s $out ]]; then AVWAY[$key]=$way; break; fi
      say_ "  (avconvert $key as $way failed, exit $rc: $(tail -1 "$OUT/.av_${1}_$key.log" | tr -d '\n'))"
      rm -f "$out"
    done
    if (( rc == 0 )) && [[ -s $out ]]; then T[${1}:$key]=$(printf "%.2f" $s)
      local how=""; [[ ${AVWAY[$key]} == mp4 ]] && how=" (as .mp4)"; [[ ${AVWAY[$key]} == whole && $key != sixk ]] && how=" (whole movie, 3-min trim failed)"; [[ ${AVWAY[$key]} == hq ]] && how=" (HEVC at source size: 4K preset failed on this Mac)"
      say_ "  $label: ${T[${1}:$key]}s$how"
    # Nov 30 5:15 PM: Tears of Steel -> HEVC fails all 4 ways on every M5 Pro (works on M6). A plain 4K HEVC
    # failure is noted, not a hold: the heavy clip is the HEVC number that counts. Other exports still hold.
    elif [[ $key == hevc ]]; then AVWAY[$key]=none; say_ "  (4K HEVC export fails on this Mac every way: left out, the heavy clip covers HEVC. Card still logs.)"
    else AVWAY[$key]=none; say_ "  !! avconvert $key failed every way (exit $rc): $(tail -2 "$OUT/.av_${1}_$key.log" | tr '\n' ' ')"; fi
    rm -f "$out"
  done
}
ROMAN10="Write exactly 10 paragraphs about the history of the Roman Empire, from its founding to the fall of the Western Empire."
run_qwen() {
  want qwen || return 0
  say_ "\n[$(date +%H:%M:%S)] $1: Qwen 9B writing speed (Roman 10, thinking off)..."
  "$LMS" server start >/dev/null 2>&1
  "$LMS" ps 2>/dev/null | grep -qi "qwen3.5-9b" || "$LMS" load "$Q9" --yes --context-length 8192 >/dev/null 2>&1
  local p="$TMPDIR/att-loaded-q.json" r="$TMPDIR/att-loaded-r.json" tps
  jq -n --arg m "$Q9" --arg q "$ROMAN10" '{model:$m, prompt:("<|im_start|>user\n"+$q+"<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n"), max_tokens:1500, temperature:0, stream:false, stop:["<|im_end|>","<|endoftext|>"]}' > "$p"
  tick_start mem_now
  curl -s -m 900 http://localhost:1234/api/v0/completions -H 'Content-Type: application/json' -d @"$p" > "$r"
  tick_stop
  tps=$(jq -r '.stats.tokens_per_second // empty' "$r" 2>/dev/null)
  if [[ -n $tps ]]; then T[${1}:qwen]=$(printf "%.2f" $tps); say_ "  Qwen 9B: ${T[${1}:qwen]} tok/s"
  else say_ "  !! Qwen didn't answer (LM Studio). $(head -c 200 "$r" 2>/dev/null)"; fi
}

# ---------- CLEAN ----------
"$LMS" unload --all >/dev/null 2>&1
osascript -e 'tell application "Safari" to close every window' >/dev/null 2>&1; att_quit_hard Safari 2>/dev/null
att_cooldown
phase clean; W0=$(ssd_written_bytes)
run_photos clean
run_hb clean
run_media clean
run_qwen clean
"$LMS" unload --all >/dev/null 2>&1
W1=$(ssd_written_bytes)

# ---------- LOAD the Mac: same tabs + Qwen 9B on every Mac ----------
phase filling
say_ "\n[$(date +%H:%M:%S)] Filling memory: $TABS Safari tabs (3 s apart)$([[ -n $Q9 ]] && print ' + Qwen 9B loaded')..."
for (( i = 1; i <= TABS; i++ )); do open -a Safari "${SITES[$i]}"; printf "\r    tab %d of %d   " $i $TABS; sleep 3; done; print ""
[[ -n $Q9 ]] && { "$LMS" server start >/dev/null 2>&1; "$LMS" load "$Q9" --yes --context-length 8192 >/dev/null 2>&1; }
say_ "  Settling 60 s..."; tick_start mem_now; sleep 60; tick_stop
LOADED_START_SWAP=$(swap_gb)
phase loaded; W2=$(ssd_written_bytes)
run_photos loaded
run_hb loaded
run_media loaded
run_qwen loaded
W3=$(ssd_written_bytes)
phase done

# ---------- clean up ----------
"$LMS" unload --all >/dev/null 2>&1
osascript -e 'tell application "Safari" to close every window' >/dev/null 2>&1; att_quit_hard Safari 2>/dev/null
kill $SAMPLER 2>/dev/null; sleep 1

# ---------- card ----------
pct() { awk -v c="$1" -v l="$2" -v up="$3" 'BEGIN{ if (c==""||l==""||c==0) {print "?"; exit}
  d = (up=="higher") ? (c-l)/c*100 : (l-c)/c*100; printf "%+.0f%%", d }'; }
fmt() { local s=$1 m; [[ -z $s ]] && { print "?"; return; }; m=$(( ${s%.*} / 60 )); (( m > 0 )) && printf "%dm %.1fs" $m $(( s - m*60 )) || printf "%.1fs" $s; }
lvl() { case $1 in 4) print red;; 2) print yellow;; *) print green;; esac; }
PEAKSWAP=$(awk -F, '$2=="loaded"{if($3>m)m=$3} END{printf "%.1f", m+0}' "$SAMPLES")
WORST=$(awk -F, '$2=="loaded"{if($4>m)m=$4} END{print m+0}' "$SAMPLES")
YSEC=$(awk -F, '$2=="loaded" && $4>=2 {n++} END{print (n+0)*5}' "$SAMPLES")
MEMPK=$(awk -F, '$2=="loaded"{if($5>m)m=$5} END{printf "%.1f", m+0}' "$SAMPLES")
COMPPK=$(awk -F, '$2=="loaded"{if($6>m)m=$6} END{printf "%.1f", m+0}' "$SAMPLES")   # Nov 30: compression is the explainer's first point
SSDL=$(awk -v a="$W2" -v b="$W3" 'BEGIN{printf "%.1f", (b-a)/1e9}')
SSDC=$(awk -v a="$W0" -v b="$W1" 'BEGIN{printf "%.1f", (b-a)/1e9}')
{
  att_card_start "Clean vs Loaded (RAM test): same tasks, empty Mac vs ${TABS} Safari tabs$([[ -n $Q9 ]] && print ' + Qwen 9B') open"
  printf "  %-26s %12s %12s %9s\n" "Task" "Clean" "Loaded" "Change"
  want photos && printf "  %-26s %12s %12s %9s\n" "200 RAW -> JPEG (Apple)" "$(fmt ${T[clean:photos]})" "$(fmt ${T[loaded:photos]})" "$(pct "${T[clean:photos]}" "${T[loaded:photos]}") slower"
  want hb   && printf "  %-26s %12s %12s %9s\n" "HandBrake 4K->1080p (VT)" "$(fmt ${T[clean:hb]})" "$(fmt ${T[loaded:hb]})" "$(pct "${T[clean:hb]}" "${T[loaded:hb]}") slower"
  [[ ${AVWAY[hevc]} == none ]] && print "  Apple 4K HEVC export: fails on this Mac (Tears of Steel -> 4K HEVC), left out"
  [[ ${AVWAY[hevc]} != none ]] && want media && printf "  %-26s %12s %12s %9s\n" "Apple 4K HEVC export" "$(fmt ${T[clean:hevc]})" "$(fmt ${T[loaded:hevc]})" "$(pct "${T[clean:hevc]}" "${T[loaded:hevc]}") slower"
  want media && printf "  %-26s %12s %12s %9s\n" "Apple ProRes 422 export" "$(fmt ${T[clean:prores]})" "$(fmt ${T[loaded:prores]})" "$(pct "${T[clean:prores]}" "${T[loaded:prores]}") slower"
  [[ -n $SIXK ]] && want media && printf "  %-26s %12s %12s %9s\n" "5K -> 4K HEVC (heavy)" "$(fmt ${T[clean:sixk]})" "$(fmt ${T[loaded:sixk]})" "$(pct "${T[clean:sixk]}" "${T[loaded:sixk]}") slower"
  want qwen && printf "  %-26s %12s %12s %9s\n" "Qwen 9B writing (tok/s)" "${T[clean:qwen]:-?}" "${T[loaded:qwen]:-?}" "$(pct "${T[clean:qwen]}" "${T[loaded:qwen]}" higher) slower"
  print "  Loaded run: memory used peak ${MEMPK} of ${RAM_GB} GB | compressed peak ${COMPPK} GB | swap peak ${PEAKSWAP} GB (was ${LOADED_START_SWAP} at the start) | worst pressure $(lvl $WORST) (${YSEC}s yellow/red) | SSD written ${SSDL} GB (clean run ${SSDC} GB)"
  for k in clean:photos loaded:photos clean:hb loaded:hb clean:hevc loaded:hevc clean:prores loaded:prores $([[ -n $SIXK ]] && print "clean:sixk loaded:sixk") clean:qwen loaded:qwen; do
    [[ $SKIP == *${k#*:}* ]] && continue; [[ ${k#*:} == (hevc|prores) && $SKIP == *media* ]] && continue
    [[ ${k#*:} == hevc && ${AVWAY[hevc]} == none ]] && continue   # noted above the card, not a hold
    [[ -z ${T[$k]} ]] && print "!! ${k/:/ } is missing: rerun before logging."
  done
  [[ " $SKIP " == *" hb "* ]] && print "!! HandBrake was skipped (HandBrakeCLI couldn't be set up): rerun before logging."
  [[ -z $SIXK ]] && want media && print "!! heavy clip missing (no Heavy test clip.mov): plug in a test drive and rerun before logging."
  att_log "New Tests" "Clean vs Loaded" "Photos 200 RAW $(fmt ${T[clean:photos]}) -> $(fmt ${T[loaded:photos]}) ($(pct "${T[clean:photos]}" "${T[loaded:photos]}")) | HandBrake VT $(fmt ${T[clean:hb]}) -> $(fmt ${T[loaded:hb]}) ($(pct "${T[clean:hb]}" "${T[loaded:hb]}")) | $([[ ${AVWAY[hevc]} == none ]] && print "Apple HEVC n/a (fails on this Mac)" || print "Apple HEVC $(fmt ${T[clean:hevc]}) -> $(fmt ${T[loaded:hevc]}) ($(pct "${T[clean:hevc]}" "${T[loaded:hevc]}"))") | Apple ProRes $(fmt ${T[clean:prores]}) -> $(fmt ${T[loaded:prores]}) ($(pct "${T[clean:prores]}" "${T[loaded:prores]}")) $([[ -n $SIXK ]] && print "| 5K->4K $(fmt ${T[clean:sixk]}) -> $(fmt ${T[loaded:sixk]}) ($(pct "${T[clean:sixk]}" "${T[loaded:sixk]}")) ")| Qwen 9B ${T[clean:qwen]:-?} -> ${T[loaded:qwen]:-?} tok/s ($(pct "${T[clean:qwen]}" "${T[loaded:qwen]}" higher) slower)"
  att_log "New Tests" "Loaded run" "mem ${MEMPK}/${RAM_GB} GB | compressed ${COMPPK} GB | swap ${PEAKSWAP} GB | $(lvl $WORST) (${YSEC}s yellow/red) | SSD ${SSDL} GB"
  att_card_end
} | tee "$CARD"
print "Saved: ${CARD/#$HOME/~}  (every 5-s sample: ${SAMPLES:t})"
afplay /System/Library/Sounds/Glass.aiff 2>/dev/null
