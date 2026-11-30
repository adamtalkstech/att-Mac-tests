#!/bin/zsh
# =============================================================================
#  att-queue.zsh  -  run every scripted test back to back, unattended (v1, Nov 20 2026)
# =============================================================================
#  Start it, type your password once, walk away (overnight is fine).
#  Each test still does its own cooldown + background-scan pause, exactly like
#  running it by hand, so the numbers are the same as single runs.
#
#    zsh ~/Downloads/"Adam Talks Tech Tests"/Tools/att-queue.zsh
#
#  Default order: xcode blender redautumn handbrake sustained qwen9b qwen27b gemma
#                 + ladder (32GB+). Draw Things is NOT in the queue: run step 18 by hand.
#  Pick your own:  QUEUE="sustained qwen27b gemma" zsh att-queue.zsh
#  Leave some out: SKIP="xcode blender" zsh att-queue.zsh
#  Also possible:  ladder whisper cinebench (Cinebench 2026, step 7, no clicking) ssdint (internal SSD, step 20)
#
#  DRIVE: only needed for the first 1-2 minutes. It copies the AI models it will
#  need onto the Mac first, then says "you can unplug the drive". If a drive is
#  still plugged in at the end, the results are copied onto it too.
#  Results: every test's normal files + Results/<Mac>/Queue/queue_<date>.txt with
#  every photo card in one place (send Claude that file or a photo of the summary).
#  Not in the queue (need you there): Geekbench, Cinebench, Puget first runs,
#  Logic, games, stacker (needs restarts), Draw Things, external SSD test.
# =============================================================================
zmodload zsh/datetime
TOOLS=${0:A:h}; ROOT=${TOOLS:h}
source "$TOOLS/att-card.zsh"
[[ $ROOT == /Volumes/* ]] && { print "This is on an external drive. Run it from ~/Downloads/Adam Talks Tech Tests."; exit 1; }

MAC=$(scutil --get ComputerName 2>/dev/null)
RAM=$(( $(sysctl -n hw.memsize) / 1073741824 ))
KIND=$(att_mac_kind 2>/dev/null)
STAMP=$(date +%Y-%m-%d_%H-%M)
QDIR="$ROOT/Results/$MAC/Queue"; mkdir -p "$QDIR"
LOG="$QDIR/queue_${STAMP}.log"; SUMMARY="$QDIR/queue_${STAMP}.txt"
typeset -A QSTEP; QSTEP=(ssdint 20 cinebench 7 xcode 8 blender 9 redautumn 9b sustained 10 handbrake 11 qwen9b 14a qwen27b 14b gemma 14c ladder 14d whisper 14f bandwidth 14e responsiveness 17b appmem 17c realday 17d realdaycreator 17d loaded 17L moe 14g coding 14h agents 14i)   # Run Order steps

typeset -A DIR CMD MINS
DIR=(ssdint "SSD Test" cinebench "Tools" xcode "Xcode Test" blender "Blender Test" redautumn "Blender Test" handbrake "HandBrake Test" sustained "Blender Test"
     qwen9b "AI Tests" qwen27b "AI Tests" gemma "AI Tests" ladder "AI Tests" whisper "AI Tests" bandwidth "Bandwidth Test" responsiveness "Memory Test" appmem "Memory Test" realday "Memory Test" realdaycreator "Memory Test"
     loaded "Memory Test" moe "AI Tests" coding "AI Tests" agents "AI Tests")
CMD=(ssdint "att-ssd-internal.zsh" cinebench "att-cinebench.zsh" xcode "xcode-bench.sh" blender "blender-bench.sh" redautumn "blender-bench.sh redautumn" handbrake "handbrake-bench.zsh"
     sustained "sustained-test.sh" qwen9b "lmstudio-bench.sh qwen9b" qwen27b "lmstudio-bench.sh qwen27b" gemma "lmstudio-bench.sh gemma"
     ladder "lmstudio-bench.sh ladder" whisper "lmstudio-bench.sh whisper" bandwidth "att-bandwidth.zsh" responsiveness "att-responsiveness.zsh" appmem "att-appmem.zsh" realday "att-realday.zsh everyday" realdaycreator "att-realday.zsh creator"
     loaded "att-loaded.zsh" moe "lmstudio-bench.sh moe" coding "lmstudio-bench.sh coding" agents "lmstudio-bench.sh agents")
MINS=(ssdint 20 cinebench 35 xcode 10 blender 15 redautumn 12 handbrake 15 sustained 35 qwen9b 20 qwen27b 20 gemma 6 ladder 20 whisper 10 bandwidth 4 responsiveness 50 appmem 25 realday 70 realdaycreator 80 loaded 20 moe 20 coding 15 agents 10)

if [[ -n $QUEUE ]]; then LIST=(${=QUEUE})
else
  LIST=(xcode blender redautumn handbrake sustained qwen9b qwen27b gemma)
  (( RAM >= 32 )) && LIST+=(ladder)
fi
for s in ${=SKIP}; do LIST=(${LIST:#$s}); done

# Drop anything this Mac can't run, and say why
RUN=(); NOTES=()
for t in $LIST; do
  [[ -n ${CMD[$t]} ]] || { NOTES+=("$t: unknown test name, skipped"); continue; }
  local_dir="$ROOT/${DIR[$t]}"
  [[ -f "$local_dir/${CMD[$t]%% *}" ]] || { NOTES+=("$t: ${DIR[$t]} folder isn't on this Mac (Tools/att-get.zsh), skipped"); continue; }
  RUN+=($t)
done
(( ${#RUN} )) || { print "Nothing to run."; print -l $NOTES; exit 1; }
total=0; for t in $RUN; do (( total += MINS[$t] )); done

print "================ ATT Test Queue ================"
print "Mac:    $MAC | $KIND"
print "Order:  ${(j:, :)RUN}"
print "Time:   about $(( total / 60 ))h $(( total % 60 ))m (rough)"
(( ${#NOTES} )) && print -l "Skipped:" ${NOTES/#/  }
print "================================================"
[[ $KIND == *laptop* ]] && [[ $(pmset -g batt | head -1) != *"AC Power"* ]] && print "!! On battery. Plug in Apple's charger (straight into the Mac) before walking away."

print "\nPassword once (watts, cooldowns, cold model loads). Nothing else to type after this."
sudo -v || { print "Need the password to run unattended."; exit 1; }
# Nov 21: every test Mac on Central time, so card times, upload times and "already done" checks line up
tz=$(readlink /etc/localtime 2>/dev/null | sed 's#.*/zoneinfo/##')
[[ $tz != America/Chicago ]] && sudo -n systemsetup -settimezone America/Chicago >/dev/null 2>&1 && print "Set this Mac's time zone to Central (was ${tz:-unknown})."
{ trap - INT TERM; while true; do sudo -n true 2>/dev/null; sleep 50; done } &
KEEP=$!
caffeinate -dims -w $$ &
trap 'kill $KEEP 2>/dev/null; att_resume_bg; att_sync_results; att_upload_results' EXIT
trap 'print "\nQueue stopped."; exit 130' INT TERM
# Nov 30 (Adam, 24/256: "it should do the tests that need drive space first"): the Internal SSD test needs
# the most free space, and copying the Final Cut / Logic folders back (45+ GB) eats exactly that space.
# So when ssdint is on the list with tests that need folders copied back, ssdint runs FIRST as its own
# mini-queue (nothing copied back yet), and the copy-back + the rest of the list happen after it.
if [[ -z $ATT_QUEUE_PHASE && " $RUN " == *" ssdint "* && ${#RUN} -gt 1 ]] && \
   [[ " $RUN " == *(" appmem "|" realdaycreator "|" xcode "|" blender "|" redautumn "|" sustained "|" handbrake ")* ]]; then
  print "\n---- Space-hungry test first: Internal SSD runs before any test files are copied back ----"
  ATT_QUEUE_PHASE=1 QUEUE="ssdint" zsh "${0:A}"
  RUN=(${RUN:#ssdint})
  print "\n---- Internal SSD done. Now the rest: ${(j:, :)RUN} ----"
fi

# Models first, so the drive can be unplugged
want=()
for t in $RUN; do case $t in
  qwen9b) want+=(Qwen3.5-9B-MLX-4bit) ;;
  qwen27b) want+=(Qwen3.8-27B-MLX-4bit) ;;
  gemma) want+=(gemma-3-4b-it-GGUF) ;;
  ladder) want+=(Qwen3.8-27B-MLX-4bit Qwen3.8-27B-MLX-5bit Qwen3.8-27B-MLX-6bit Qwen3.8-27B-MLX-8bit) ;;
  # Nov 30: Real Day creator and App RAM load Qwen 9B (App RAM adds the 27B on 32GB+); get them up front too,
  # so the space clear below keeps just these models instead of the whole models folder
  realdaycreator) want+=(Qwen3.5-9B-MLX-4bit) ;;
  appmem) want+=(Qwen3.5-9B-MLX-4bit); (( RAM >= 32 )) && want+=(Qwen3.8-27B-MLX-4bit) ;;
  loaded|coding|agents) want+=(Qwen3.5-9B-MLX-4bit) ;;
  moe) want+=(Qwen3-30B-A3B-MLX-4bit) ;;
  coding) want+=(Qwen3-30B-A3B-MLX-4bit) ;;   # coding runs on the 9B and the MoE
esac; done
if (( ${#want} )); then
  print "\nChecking the AI models are on this Mac..."
  zsh "$ROOT/AI Tests/att-models.zsh" get ${(u)want}
  (( ${RUN[(I)gemma]} )) && zsh "$ROOT/AI Tests/att-models.zsh" park gemma-3-4b-it-GGUF '*gemma-3-4b*'
fi
# Whisper (14f): make sure this Mac has the Nov 22 kit locked to the Neural Engine: from a plugged-in
# drive if one has it, otherwise downloaded (Tools/att-whisper-kit.zsh). Nov 22 evening.
if (( ${RUN[(I)whisper]} )); then
  print ""; zsh "$ROOT/Tools/att-whisper-kit.zsh" || print "!! Whisper kit isn't ready. Whisper will stop and say so (nothing gets logged)."
fi
# Nov 22 (Adam: "many of the files can be redownloaded from the SSD"): a test folder that was freed on this
# Mac (Tools/att-space.zsh / att-get.zsh free) is copied back from a plugged-in test drive before the queue
# starts. Only what's missing gets copied (rsync --ignore-existing), and only if there's room.
export ATT_UNATTENDED=1   # Nov 23: tests never wait for a person inside the walk-away run
typeset -A NEEDS; NEEDS=(xcode "Xcode Test" blender "Blender Test" redautumn "Blender Test" sustained "Blender Test"
  handbrake "HandBrake Test" appmem "Final Cut Test|Logic Test" realdaycreator "Final Cut Test|Logic Test"
  loaded "HandBrake Test|Lightroom Test|Memory Test")
att_fetch_dir() {   # $1 = folder inside "Adam Talks Tech Tests"
  local rel=$1 src d have need free
  for d in /Volumes/*/"Adam Talks Tech Tests"(N/); do [[ -d "$d/$rel" ]] && { src="$d/$rel"; break; }; done
  [[ -n $src ]] || return 0
  have=$(du -sk "$ROOT/$rel" 2>/dev/null | cut -f1); need=$(du -sk "$src" 2>/dev/null | cut -f1)
  # under 0.5 GB missing: nothing to do, UNLESS a file a test needs is missing (Nov 30: the iMac's Logic Test folder
  # was there but without NewLogicBenchmarkTest 2.logicx, only ~0.2 GB short, so it was never copied and Real Day
  # creator was skipped with "the drive doesn't have it either")
  local req_missing=0 rr
  for rr in ${(s:|:)${(j:|:)${(v)REQ}}}; do [[ $rr == $rel/* && ! -e "$ROOT/$rr" && -e "${src%/$rel}/$rr" ]] && req_missing=1; done
  (( req_missing == 0 && need - ${have:-0} < 512000 )) && return 0
  free=$(df -k "$HOME" | awk 'NR==2{print $4}')
  (( free < need - ${have:-0} + 8388608 )) && { print "!! $rel: $(( (need - ${have:-0}) / 1048576 )) GB to copy back but only $(( free / 1048576 )) GB free. Run Tools/att-space.zsh."; return 0; }
  print "Copying $rel back from ${${src#/Volumes/}%%/*} ($(( (need - ${have:-0}) / 1048576 )) GB missing on this Mac)..."
  mkdir -p "$ROOT/$rel"; rsync -a --ignore-existing "$src/" "$ROOT/$rel/" && print "  done."
}
# Nov 23: under 45 GB free, clear the safe leftovers first (no questions: test scratch, build folders,
# render files, caches, duplicate model copies, models this Mac can't run). Logged to Results/space-log.txt.
# Nov 23: the Internal SSD test needs ~80 GB to be clean (50 GB sustained write + 25 GB copy); the M5 Max
# Studio ran it at 54 GB free (89% full) and only wrote 29 GB. Aim higher when ssdint is on the list.
# Nov 29: 85 GB still left the 494 GB Studio 78% full (flagged). Aim for 25% of the drive free, at least 85 GB.
# Nov 29 v3 (Adam: "how do we make sure these actually delete files when needed, load files when needed?").
# Three Macs this morning: the 18-core mini and 16GB mini ran the SSD test 88% / 80% full (clearing freed
# nothing: no test drive plugged in, so no big folder could be offloaded), and the 24/256's Real Day
# stopped in 0 min because the Final Cut Test library wasn't on the Mac and couldn't be copied back.
# Now: (1) every test lists the files it needs (REQ); (2) if a test needs files/space that only a drive can
# give and none is plugged in, it waits for one (you're at the Mac typing the password anyway);
# (3) clear, (4) copy back, (5) a test whose files or space still aren't there is SKIPPED with the reason,
# never started (no 0-minute errors, no NOT CLEAN SSD numbers); (6) all of it goes in the queue log + upload.
typeset -A REQ; REQ=(xcode "Xcode Test/XcodeBenchmark-master" blender "Blender Test" redautumn "Blender Test" sustained "Blender Test"
  handbrake "HandBrake Test" appmem "Final Cut Test/Test Library rev.fcpbundle|Logic Test/NewLogicBenchmarkTest 2.logicx"
  realdaycreator "Final Cut Test/Test Library rev.fcpbundle|Logic Test/NewLogicBenchmarkTest 2.logicx"
  loaded "HandBrake Test/tearsofsteel_4k.mov|Lightroom Test/RAWs|Memory Test/Heavy test clip.mov")
freegb() { df -k / | awk 'NR==2{print int($4/1048576)}'; }
drives() { print -l /Volumes/*/"Adam Talks Tech Tests"(N/); }
missing() { local t=$1 r out=(); for r in ${(s:|:)REQ[$t]}; do [[ -e "$ROOT/$r" ]] || out+=("$r"); done; print -r -- "${(j:, :)out}"; }
NEEDGB=45
if [[ " $RUN " == *" ssdint "* ]]; then NEEDGB=$(( $(df -k / | awk 'NR==2{print int($2/1048576)}') / 4 + 2 )); (( NEEDGB < 85 )) && NEEDGB=85; fi
PREP="$ROOT/Results/$MAC/Queue/prep_${STAMP}.txt"
{
print "\n---- Space + test files (need ${NEEDGB} GB free; $(freegb) GB free now) ----"
want_drive=0; why=()
(( $(freegb) < NEEDGB )) && { want_drive=1; why+=("space"); }
for t in $RUN; do m=$(missing $t); [[ -n $m ]] && { want_drive=1; why+=("$t needs $m"); }; done
if (( want_drive )) && [[ -z $(drives) ]]; then
  print "!! No test drive plugged in, and this run needs one: ${(j:; :)why}"
  if [[ -t 0 ]]; then
    afplay /System/Library/Sounds/Sosumi.aiff 2>/dev/null; say "Plug in a test drive." 2>/dev/null &
    print "   Plug in a test drive (LaCie, P9, Envoy, Extreme Pro...). Waiting up to 10 min. Press Return to go on without one."
    for i in {1..120}; do [[ -n $(drives) ]] && { print "   Found ${${$(drives | head -1)#/Volumes/}%%/*}."; sleep 3; break; }; read -t 5 -s && break; done
  fi
fi
# Nov 30 (24/256 mini): the clear target was only NEEDGB (45), but copying the 45 GB Final Cut library back
# needs its size + 8 GB headroom, so a Mac at ~46-52 GB free cleared nothing and then refused the copy
# (appmem / Real Day creator / stacker stuck). Now the target also counts every folder this run must copy back.
FETCHKB=0; typeset -A SEEN
for t in $RUN; do for r in ${(s:|:)NEEDS[$t]}; do
  [[ -z $r || -n ${SEEN[$r]} ]] && continue; SEEN[$r]=1
  src=""; for d in /Volumes/*/"Adam Talks Tech Tests"(N/); do [[ -d "$d/$r" ]] && { src="$d/$r"; break; }; done
  [[ -n $src ]] || continue
  h=$(du -sk "$ROOT/$r" 2>/dev/null | cut -f1); n=$(du -sk "$src" 2>/dev/null | cut -f1)
  (( n - ${h:-0} >= 512000 )) && FETCHKB=$(( FETCHKB + n - ${h:-0} ))
done; done
CLEARGB=$NEEDGB
if (( FETCHKB )); then
  FETCHGB=$(( FETCHKB / 1048576 + 1 ))
  # ssdint needs its NEEDGB free AFTER the copy-back; everything else just needs room for the copy + headroom
  if [[ " $RUN " == *" ssdint "* ]]; then CLEARGB=$(( NEEDGB + FETCHGB + 8 ))
  else (( FETCHGB + 18 > CLEARGB )) && CLEARGB=$(( FETCHGB + 18 )); fi
  print "Test files to copy back from the drive: ~${FETCHGB} GB, so aiming for ${CLEARGB} GB free before copying."
fi
if (( $(freegb) < CLEARGB )); then
  export ATT_SPACE_TARGET=$CLEARGB
  print "Under $CLEARGB GB free: clearing test leftovers (Tools/att-space.zsh auto)..."
  KEEP=(); for t in $RUN; do KEEP+=(${(s:|:)NEEDS[$t]}); done
  # Nov 30: keep only the models this run loads (was the whole models folder: 60-100+ GB on a 256GB Mac)
  for w in ${(u)want}; do KEEP+=("model:$w"); done
  [[ " $RUN " == *" puget"* ]] && KEEP+=("Puget Test/Assets")
  [[ " $RUN " == *(cyberpunk|game|warthunder|gaming)* ]] && KEEP+=(Games)
  mkdir -p "$ROOT/Results"; ATT_KEEP=${(j:|:)${(u)KEEP}} zsh "$ROOT/Tools/att-space.zsh" auto > "$ROOT/Results/space-last.txt" 2>&1
  grep -E "^  (offloaded|[A-Za-z].*: )|^SPACE|keeping|no test drive|^Free space|!!" "$ROOT/Results/space-last.txt" | grep -v "^    " | tail -14
fi
typeset -A FETCHED
for t in $RUN; do for r in ${(s:|:)NEEDS[$t]}; do [[ -n $r && -z ${FETCHED[$r]} ]] && { FETCHED[$r]=1; att_fetch_dir "$r"; }; done; done
# the gate: nothing starts that can't finish clean
GO=(); for t in $RUN; do
  m=$(missing $t)
  if [[ -n $m ]]; then NOTES+=("$t: SKIPPED, not on this Mac: $m ($([[ -n $(drives) ]] && print "the drive doesn't have it either" || print "plug in a test drive and rerun"))"); continue; fi
  if [[ $t == ssdint ]] && (( $(freegb) < NEEDGB )); then
    NOTES+=("ssdint: SKIPPED, only $(freegb) GB free, a clean run needs ${NEEDGB} (25% of the drive). Run Tools/att-space.zsh (it asks about the rest), then QUEUE=\"ssdint\""); continue; fi
  GO+=($t)
done
RUN=($GO)
print "$(freegb) GB free. Running: ${(j:, :)RUN:-nothing}"
(( ${#NOTES} )) && print -l ${NOTES/#/  }
} 2>&1 | tee "$PREP"
cat "$PREP" >> "$LOG"
# the block above ran in a pipe (subshell): read its decisions back
RUN=(${=$(sed -n 's/^.* GB free. Running: //p' "$PREP" | tail -1 | tr -d ',')}); [[ $RUN == nothing ]] && RUN=()
NOTES=(${(f)"$(grep -E '^  [a-z0-9]+: SKIPPED' "$PREP" | sed 's/^  //')"} $NOTES)
NOTES=(${(u)NOTES})
(( ${#RUN} )) || { print "\nNothing left to run on this Mac."; exit 1; }
# Copying models restarts LM Studio; close it again so it can't sit there during
# the Blender/HandBrake tests (the AI tests open it themselves when they need it).
if pgrep -xq "LM Studio"; then
  osascript -e 'quit app "LM Studio"' >/dev/null 2>&1; sleep 5
  pgrep -xq "LM Studio" && pkill -x "LM Studio" 2>/dev/null
fi
# Nov 22: every first-launch / "Terminal wants to control" prompt now, not halfway through the queue
source "$TOOLS/att-prime.zsh"; att_prime $RUN
afplay /System/Library/Sounds/Glass.aiff 2>/dev/null
print "\n>>> All set. You can unplug the drive and walk away. Don't use this Mac until it's done. <<<\n"

typeset -A RC TOOK
# Nov 29: "ended with error 1" alone told us nothing; pull the test's own reason (its last real line) from the log
why_fail() { awk -v h="QUEUE: $1 (" 'index($0,h){p=1;next} p && /^======== \[/{p=0} p && NF && !/Upload|^Uploading|^\(Make the window|^#+$/{l=$0} p && /^ *!!/{b=$0} END{if(b!="")l=b; gsub(/^ +/,"",l); print substr(l,1,140)}' "$LOG"; }
for t in $RUN; do
  print "\n\n======== [$(date +%H:%M)] QUEUE: $t (Run Order step ${QSTEP[$t]:-?}) ($(( ${RUN[(i)$t]} )) of ${#RUN}) ========" | tee -a "$LOG"
  t0=$EPOCHSECONDS
  ( cd "$ROOT/${DIR[$t]}" && ATT_NOSYNC=1 zsh ${(z)CMD[$t]} ) 2>&1 | tee -a "$LOG"
  RC[$t]=${pipestatus[1]}; TOOK[$t]=$(( (EPOCHSECONDS - t0) / 60 ))
done

# One file with every photo card + a short summary
{
  print "ATT Test Queue | $MAC | $KIND | started $STAMP"
  print "Order: ${(j:, :)RUN}"
  (( ${#NOTES} )) && print -l "Skipped:" ${NOTES/#/  }
  print ""
  for t in $RUN; do print "  ${QSTEP[$t]:-?} $t: $( (( RC[$t] == 0 )) && print done || print "ended with error ${RC[$t]}: $(why_fail $t)") (${TOOK[$t]} min)"; done
  print "\n==================== EVERY CARD ===================="
  awk 'index($0,"PHOTO THIS FOR CLAUDE"){p=1} p{print} p && $0 ~ /^#+$/ {p=0; print ""}' "$LOG"
} > "$SUMMARY"

att_card_start "Test queue (${#RUN} tests)"
for t in $RUN; do print "  ${QSTEP[$t]:-?} $t: $( (( RC[$t] == 0 )) && print done || print "ERROR ${RC[$t]}: $(why_fail $t)") (${TOOK[$t]} min)"; done
(( ${#NOTES} )) && print -l "Skipped:" ${NOTES/#/  }
print "Every card from the run: Results/$MAC/Queue/${SUMMARY:t}"
print "Plug in a test drive and the results copy over by themselves."
att_card_end
afplay /System/Library/Sounds/Glass.aiff 2>/dev/null
zsh "${0:A:h}/att-next.zsh" >/dev/null 2>&1   # show the updated list (finished tests now ✓)
