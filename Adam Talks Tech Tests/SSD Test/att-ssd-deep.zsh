#!/bin/zsh
# =============================================================================
#  att-ssd-deep.zsh - external SSD tests (Run Order step 21, v1.0 Dec 1 2026, v1.1 Dec 10 2026)
# =============================================================================
#  Built for the Samsung P7 vs P9 videos: their spec sheets match, and the only promised difference
#  shows up AFTER the drive's fast cache (Intelligent TurboWrite) fills. Normal copies stay inside the
#  cache and tie, so this test writes far past it and watches the speed every second.
#
#  Uses the same tester as the internal SSD test (att_ssd.c, file cache OFF, built with the Xcode
#  tools). No fio. Optional drive temps install themselves (smartmontools via Homebrew, if Homebrew is there).
#
#  Modes (number menu, or MODE=1..5):
#   1  Full deep test   baseline -> deep fill to 90% -> back-to-back 500GB -> rest 10 min, recovery write
#                       -> rest 30 min, recovery write.  ~1.5-3 hours on a 2TB drive, walk-away.
#   2  Deep fill only   baseline -> deep fill to 90%.  ~30-90 min on a 2TB.
#   3  Fuller drive     fills to 75%, rests 10 min, reruns sequential + a 100GB write.  ~1 hour on a 2TB.
#   4  Quick check      baseline + one 100GB write.  ~10 min.
#   5  LED log          you watch the light, it walks you through each state (2-3 min).
#  Dec 10 2026 (v1.1, so the P7 / P9 reviews have every number top SSD reviews show):
#   6  Real copies      the standard 100GB + 500GB folders (~/Claude/SSD Test 100 and SSD Test 500) to the
#                       drive and back, timed, speed every second. Rests 10 min first.  ~20-40 min.
#   7  Small files      9,000 photo-library files (~10 GB: RAWs, JPEGs, sidecars) to the drive and back.
#                       Makes the set once in ~/Claude/SSD Test Small (same files every time).  ~5 min.
#   8  Camera recording can it keep up like a camera would? Steady 220 MB/s (ProRes 422 HQ 4K60 class),
#                       500 and 1,000 MB/s, 10 min each, with a 2-second buffer. Counts lost data.  ~35 min.
#   9  Review run       everything after Blackmagic + AJA, in the official order: 1, then 6, 7, 8.  ~3-5 hrs.
#  10  Hand checks      iPhone / iPad questions (you try it, it logs your answers).  2 min.
#  11  6, 7, 8 in a row (for a drive whose deep test is already done, like the P7 on Dec 10).  ~1 hr.
#  12  Everything but the copies (Dec 10 evening, for a Mac without the 100GB / 500GB folders, like the
#      PROLED): 1, then 7, 8, then 3 (fuller drive at 75%) last.  ~3-5 hrs on a 2TB, walk-away.
#  Every run: link speed + TRIM (from System Information), SSDLOG lines for the SSD sheet, and chart files
#  (chart-*.csv, Charts/*-compare.csv + .svg: every drive on one chart). The card uploads to the Mac Tests sheet's
#  Raw Results like every test; the SSD sheet's Auto Log tab pulls the SSDLOG lines from there by itself.
#  Optional real-world copy (modes 1, 2, 4): drag a folder (a shoot day) into the window at the start.
#
#  Safety: only writes inside ATT-SSD-Deep on the drive you pick and deletes it at the end, even on
#  Control-C. Refuses internal drives and drives that hold the "Adam Talks Tech Tests" folder.
#  Results: Results/<Mac>/SSD External/<date>_<drive>/ (card, per-second CSVs, temps) + one row in
#  Results/<Mac>/SSD External/ssd-deep-results.csv. No sheet auto-log (the Mac Tests sheet is per Mac).
#  Speeds are MB/s the same way the internal SSD test counts them (1 MB = 1,048,576 bytes), so the two compare.
# =============================================================================
# Dec 10: the whole script sits in one { } block (closed at the bottom), so zsh reads all of it before it runs.
# Update Scripts swapping this file mid-run (P7 deep test, 12:30 PM) can then no longer break a running test.
{
HERE=${0:A:h}; ROOT=${HERE:h}
DEV=${ATT_SSD_DEV:-}                     # dev-only: run off a Mac with tiny sizes (ATT_SSD_DEV=1 ATT_SSD_DEV_VOL=/tmp/x)
if [[ -z $DEV ]]; then source "$ROOT/Tools/att-card.zsh"
else att_card_start() { print "#### CARD: $* ####"; }; att_card_end() { print "####"; }; att_resume_bg() { :; }; att_cooldown() { :; }; fi
SUITE="ssd-deep 1.5"
zmodload zsh/datetime
[[ -n $DEV ]] && sleep() { :; }   # dev-only: no waiting
MAC=$(scutil --get ComputerName 2>/dev/null || hostname)
OUTROOT="$ROOT/Results/$MAC/SSD External"; mkdir -p "$OUTROOT"
BIN=${ATT_SSD_BIN:-$HOME/.att/att_ssd}; mkdir -p $HOME/.att   # ATT_SSD_BIN: dev-only stand-in

say()  { print -- "$*"; }
die()  { print -r -- "!! $*"; print ""; exit 1; }
gib()  { df -k "$1" | awk 'NR==2{printf "%d", $'$2'/1048576}'; }   # $2: 2 total, 3 used, 4 free (GiB)
mmss() { printf "%d:%02d" $(( $1 / 60 )) $(( $1 % 60 )); }

# ---- Build the tester (same one as the internal SSD test) -------------------------------------
# Dec 10: the P7's small-files and camera runs used an old tester that had no "tree" or "rate" (file dates
# from Update Scripts didn't trigger a rebuild). Now it rebuilds whenever the tester isn't this version.
TESTER_VER="ATTSSD 2"
if [[ -z $ATT_SSD_BIN ]] && [[ ! -x $BIN || "$($BIN version 2>/dev/null)" != "$TESTER_VER" || $HERE/att_ssd.c -nt $BIN ]]; then
  whence clang >/dev/null || whence cc >/dev/null || {
    say "This needs Apple's Command Line Tools (one time). A box will pop up: click Install, wait for it to finish,"
    say "then double-click this test again."; xcode-select --install 2>/dev/null; exit 1; }
  say "Building the SSD tester (a few seconds)..."
  CC=$(whence clang || whence cc); rm -f $BIN; $CC -O2 -o $BIN $HERE/att_ssd.c -lpthread || die "Couldn't build the SSD tester."
fi
[[ "$($BIN version 2>/dev/null)" == "$TESTER_VER" ]] || die "The SSD tester is out of date and didn't rebuild. Run Update Scripts, then double-click this test again."

# ---- Pick the mode ---------------------------------------------------------------------------
print ""
print "================ ATT External SSD Deep Test ($SUITE) ================"
print "Best results: fresh restart, Mac plugged in, nothing else open, the drive's own cable,"
print "same Mac and same port for every drive. The drive should be empty (APFS) to start."
print ""
if [[ -z $MODE ]]; then
  print "Which test?"
  print "  1  Full deep test   (deep fill to 90%, back-to-back, cache recovery)   ~1.5-3 hrs on 2TB"
  print "  2  Deep fill only   (baseline + fill to 90%)                           ~30-90 min on 2TB"
  print "  3  Fuller drive     (fill to 75%, rest, retest)                        ~1 hr on 2TB"
  print "  4  Quick check      (baseline + one 100GB write)                       ~10 min"
  print "  5  LED log          (watch the status light, 2-3 min)"
  print "  6  Real copies      (100GB + 500GB folders to the drive, 100GB back)   ~20-40 min"
  print "  7  Small files      (9,000 photo-size files to the drive and back)     ~5 min"
  print "  8  Camera recording (steady 220 / 500 / 1,000 MB/s, 10 min each)       ~35 min"
  print "  9  Review run       (1, then 6, 7, 8: everything after Blackmagic + AJA) ~3-5 hrs"
  print " 10  Hand checks      (iPhone / iPad answers, 2 min)"
  print " 11  Everything but the deep test (6, 7, 8 in a row)                 ~1 hr"
  print " 12  Everything but the copies (1, 7, 8, then 3 at 75% full)  ~3-5 hrs on 2TB"
  read -r "MODE?Number: "
fi
case $MODE in 1|2|3|4|5|6|7|8|9|10|11|12) ;; *) die "Pick 1-12. Nothing was run." ;; esac
case $MODE in 1) MODENAME="Full deep test" ;; 2) MODENAME="Deep fill only" ;; 3) MODENAME="Fuller drive" ;; 4) MODENAME="Quick check" ;; 5) MODENAME="LED log" ;;
  6) MODENAME="Real copies (100GB + 500GB)" ;; 7) MODENAME="Small files" ;; 8) MODENAME="Camera recording" ;; 9) MODENAME="Review run (deep test + copies + small files + recording)" ;; 10) MODENAME="Hand checks" ;;
  11) MODENAME="Copies + small files + recording" ;;
  12) MODENAME="Everything but the copies (deep test + small files + recording + fuller drive)" ;; esac
# Dec 10: the Review run is mode 1 plus the new tests after it
REVIEW=0; [[ $MODE == 9 ]] && { REVIEW=1; MODE=1; }
# Dec 10 evening: 12 = the Review run without the copies (no copy folders needed), plus the fuller drive (3) at the end
NOCOPY=0; FULLER=0; [[ $MODE == 12 ]] && { REVIEW=1; NOCOPY=1; FULLER=1; MODE=1; }
DO_COPY=0 DO_SMALL=0 DO_RATE=0
(( REVIEW )) && { DO_COPY=1; DO_SMALL=1; DO_RATE=1; }
(( NOCOPY )) && DO_COPY=0
[[ $MODE == 6 ]] && DO_COPY=1; [[ $MODE == 7 ]] && DO_SMALL=1; [[ $MODE == 8 ]] && DO_RATE=1
[[ $MODE == 11 ]] && { DO_COPY=1; DO_SMALL=1; DO_RATE=1; }
# Dev-only scaling so the logic can be checked off a Mac in seconds (never set on a test Mac)
SEQMB=5120; RSECS=30; capgb() { [[ -n $DEV && -z $ATT_SSD_BIN ]] && print 1 || print $1; }; restsecs() { [[ -n $DEV ]] && print 5 || print $1; }
[[ -n $DEV ]] && { SEQMB=64; RSECS=1; }

# ---- Pick the drive ----------------------------------------------------------------------------
if [[ -n $DEV ]]; then VOL=${ATT_SSD_DEV_VOL:-/tmp/attvol}; mkdir -p $VOL
else
  typeset -a vols labels
  for v in /Volumes/*(N/); do
    [[ $(cd "$v" 2>/dev/null && pwd -P) == / ]] && continue
    info=$(diskutil info -plist "$v" 2>/dev/null) || continue
    [[ $(print -r -- $info | plutil -extract Internal raw -o - - 2>/dev/null) == true ]] && continue
    [[ -d "$v/Adam Talks Tech Tests" ]] && continue          # never fill a test drive
    vols+=("$v"); labels+=("${v:t}  ($(gib "$v" 2) GB, $(gib "$v" 4) GB free, $(print -r -- $info | plutil -extract FilesystemName raw -o - - 2>/dev/null))")
  done
  (( ${#vols} )) || die "No external drive found to test. Plug it in (test drives with the Adam Talks Tech Tests folder are skipped on purpose)."
  print "\nWhich drive?"; for i in {1..${#vols}}; do print "  $i  $labels[$i]"; done
  read -r "n?Number: "; [[ $n == <-> ]] && (( n >= 1 && n <= ${#vols} )) || die "No drive picked. Nothing was run."
  VOL=$vols[$n]
fi
[[ -w $VOL ]] || die "$VOL isn't writable (format it APFS in Disk Utility first)."
if [[ -z $DEV ]]; then
  DINFO=$(diskutil info -plist "$VOL"); pk() { print -r -- $DINFO | plutil -extract "$1" raw -o - - 2>/dev/null; }
  FS=$(pk FilesystemName); MEDIA=$(pk MediaName); BUS=$(pk BusProtocol); WHOLE=$(pk ParentWholeDisk)
  # APFS: ParentWholeDisk is the APFS container; drive temps need the physical disk under it
  PHYS=$(diskutil info "$VOL" 2>/dev/null | awk -F': *' '/APFS Physical Store/ {print $2; exit}'); PHYS=${PHYS%s<->}
else FS=dev; MEDIA=dev; BUS=dev; WHOLE=dev; fi
TOT=$(gib "$VOL" 2); USED0=$(gib "$VOL" 3); FREE0=$(gib "$VOL" 4)

# ---- Name the drive (presets, so there's almost nothing to type) -------------------------------
print "\nWhich drive is it?"
print "  1  Samsung P9      2  Samsung P7      3  Samsung T9      4  Oyen U34 Bolt      5  Type a name"
read -r "d?Number: "
case $d in 1) NAME="Samsung P9" ;; 2) NAME="Samsung P7" ;; 3) NAME="Samsung T9" ;; 4) NAME="Oyen U34 Bolt" ;;
  *) read -r "NAME?Drive name: "; [[ -z $NAME ]] && NAME=${MEDIA:-${VOL:t}} ;; esac
BASENAME=$NAME   # Dec 10: the SSD sheet's Drive Name (no size), for SSDLOG lines
SIZE=$(df -k "$VOL" | awk 'NR==2{t=$2*1024/1e12; if (t>=0.9) printf "%.0fTB", t; else printf "%.0fGB", t*1000}')
NAME="$NAME $SIZE"
PORTF=$HOME/.att/ssd-port.txt; LASTPORT=$(cat $PORTF 2>/dev/null)
if [[ $MODE != (5|10) ]]; then
  read -r "PORT?Port used (Return = ${LASTPORT:-type it once, e.g. Studio rear TB #1}): "; PORT=${PORT:-$LASTPORT}; [[ -n $PORT ]] && print -r -- $PORT > $PORTF
  read -r "CABLE?Cable (Return = included cable): "; CABLE=${CABLE:-included cable}
fi

# Real-world copy folder (optional)
SRC=""
if [[ $MODE == (1|2|4) ]] && (( ! REVIEW )); then
  print "\nOptional real copy: drag a folder (like a shoot day) from this Mac's own SSD into this window,"
  read -r "SRC?then press Return. Or just Return to skip: "
  SRC=${SRC%%[[:space:]]#}; SRC=${(Q)SRC}   # a dragged-in path comes with backslashes before spaces
  [[ -n $SRC && ! -d $SRC ]] && { say "Can't find that folder, skipping the copy."; SRC=""; }
fi

STAMP=$(date +%Y-%m-%d_%H-%M); SAFE=${NAME//[^A-Za-z0-9._-]/_}
RUN="$OUTROOT/${STAMP}_${SAFE}"; mkdir -p "$RUN"
T="$VOL/ATT-SSD-Deep"
source "$HERE/att-ssd-extra.zsh"   # Dec 10: copies, small files, camera recording, hand checks, link + TRIM, sheet lines

# ---- Hand checks (mode 10): you try the drive on iPhone / iPad, it logs your answers -----------------
if [[ $MODE == 10 ]]; then hand_checks; exit 0; fi

# ---- Link speed + TRIM (Dec 10), and the copy folders / small-files set checked BEFORE you walk away ----
link_info
(( DO_COPY )) && copy_prep

# ---- Housekeeping: password, Spotlight off on the drive, keep awake, cleanup on any exit ---------
SPOT=0; KEEP=""; TEMPPID=""
if [[ -z $DEV ]]; then
  print "\nYour password is needed once (clears the Mac's file cache, pauses Spotlight on the test drive, reads drive temps)."
  sudo -v || say "No password: the copy test may read from RAM and temps are skipped."
  ( while true; do sudo -n true 2>/dev/null; sleep 50; done ) & KEEP=$!
  mdutil -s "$VOL" 2>/dev/null | grep -q "enabled" && sudo -n mdutil -i off "$VOL" >/dev/null 2>&1 && SPOT=1
  caffeinate -dimsu -w $$ &!
  pmset -g batt | grep -q "Battery Power" && say "!! This Mac is on battery. Plug it in for official runs."
fi
# Dec 15 (v1.5): Spotlight back on for the drive. mdutil talks to Spotlight (mds), which the test pauses, and waits
# forever while it's paused: the P9's review run froze here after its last step (no card, no upload). So call
# att_resume_bg first, and never wait more than 30 s.
spot_on() {
  (( SPOT )) || return 0
  local p w=0
  sudo -n mdutil -i on "$VOL" >/dev/null 2>&1 & p=$!
  while kill -0 $p 2>/dev/null || ps -p $p >/dev/null 2>&1; do   # ps too: sudo runs as root, so kill -0 can't see it
    if (( w >= 30 )); then
      kill $p 2>/dev/null || sudo -n kill $p 2>/dev/null
      say "   Spotlight didn't answer in 30 s, so it may still be off on this drive. Harmless: the results are fine."
      break
    fi
    command sleep 1; (( w++ ))
  done
  SPOT=0
}
cleanup() {
  [[ -n $TEMPPID ]] && kill $TEMPPID 2>/dev/null
  att_resume_bg   # before spot_on (see above)
  rm -rf "$T" 2>/dev/null
  [[ -n $CBDIR ]] && rm -rf "$CBDIR" 2>/dev/null   # Dec 10: copy-back folder on this Mac
  spot_on
  [[ -n $KEEP ]] && kill $KEEP 2>/dev/null
}
trap 'print "\n\nStopped. Cleaning up the test files on the drive..."; cleanup; exit 130' INT TERM HUP
rm -rf "$T"; mkdir -p "$T" || die "Can't write to $VOL"

# ---- LED log (mode 5): you watch, it drives the drive -------------------------------------------
if [[ $MODE == 5 ]]; then
  LOG="$RUN/led-log.txt"; typeset -a rows
  ask() { local a c; print "\n>> $1"; print "   What is the light doing?  1 solid   2 blinking/flashing   3 off   4 something else"
    read -r "a?   Number: "; case $a in 1) c=solid ;; 2) c=blinking ;; 3) c=off ;; *) read -r "c?   Describe it: " ;; esac
    rows+=("$1: $c"); }
  read -r "COLOR?What color is the light? (type it, e.g. blue): "
  print "\nWatch the light on top of the drive and answer for each step."
  sleep 3; ask "Plugged in, nothing happening (look for 10 seconds)"
  say "   Writing 20 GB now..."; $BIN sus "$T/led.bin" 20 >/dev/null & p=$!; sleep 4; ask "While WRITING (copying to the drive)"; wait $p
  sudo -n purge 2>/dev/null; say "   Reading it back now..."; $BIN copy "$T/led.bin" /dev/null >/dev/null 2>&1 & p=$!; sleep 3; ask "While READING (copying off the drive)"; wait $p
  rm -rf "$T"; sleep 2
  if [[ -z $DEV ]]; then
    say "   Ejecting the drive now (like Finder > Eject)..."; att_resume_bg; spot_on
    diskutil eject "$VOL" >/dev/null 2>&1; sleep 3; ask "After EJECT (still plugged in)"
    print "\n>> Now unplug the drive, wait 5 seconds, and plug it back in. Watch the light as it goes in."
    read -r "?   Press Return once it's plugged back in."; ask "Right as you PLUG IT IN (first few seconds)"
    read -r "z?Want to check it with the Mac asleep? (y = the Mac sleeps now; wake it, then answer) "
    if [[ $z == [yY]* ]]; then pmset sleepnow >/dev/null 2>&1; sleep 15; ask "While the MAC IS ASLEEP (what you saw before waking it)"; fi
  fi
  { att_card_start "External SSD: status LED log (Step 21, mode 5)"
    print "Drive: $NAME | ${MEDIA} | color: ${COLOR:-?}"
    for r in $rows; do print "  $r"; done
    att_card_end; } | tee "$LOG"
  trap - INT TERM HUP; [[ -n $KEEP ]] && kill $KEEP 2>/dev/null; exit 0
fi

# ---- Drive temps (best effort) ------------------------------------------------------------------
TEMPCMD=""
if [[ -z $DEV ]]; then
  if ! whence smartctl >/dev/null && whence brew >/dev/null; then
    say "\nInstalling smartmontools for drive temps (one time, about a minute)..."; brew install smartmontools >/dev/null 2>&1
  fi
  if whence smartctl >/dev/null; then
    for dk in ${PHYS:+$PHYS} $WHOLE; do for dt in "" "-d sntasmedia" "-d sntjmicron" "-d sntrealtek" "-d sat"; do
      t=$(sudo -n smartctl -a ${(z)dt} /dev/$dk 2>/dev/null | awk '/^Temperature:/ {print $2; exit} /Temperature_Celsius/ {print $10; exit} /Composite Temperature|Current Drive Temperature/ {for(i=1;i<=NF;i++) if($i ~ /^[0-9]+$/){print $i; exit}}')
      [[ $t == <-> ]] && { TEMPCMD="smartctl -a $dt /dev/$dk"; break 2; }
    done; done
  fi
fi
temp_now() { [[ -z $TEMPCMD ]] && { print -r -- "-"; return; }
  sudo -n ${(z)TEMPCMD} 2>/dev/null | awk '/^Temperature:/ {print $2; exit} /Temperature_Celsius/ {print $10; exit} /Composite Temperature|Current Drive Temperature/ {for(i=1;i<=NF;i++) if($i ~ /^[0-9]+$/){print $i; exit}}'; }
TEMPCSV="$RUN/temps.csv"; print "time,phase,temp_C" > $TEMPCSV
PHASEF="$RUN/.phase"; print baseline > $PHASEF
if [[ -n $TEMPCMD ]]; then
  ( while true; do print "$(date +%H:%M:%S),$(<$PHASEF),$(temp_now)" >> $TEMPCSV; sleep 15; done ) & TEMPPID=$!
  say "Drive temps: reading every 15 s."
else say "Drive temps: this drive/enclosure doesn't report a temp (or no Homebrew). Feel the case at the end instead."; fi
lasttemp() { [[ -z $TEMPCMD ]] && return; local t=$(tail -1 $TEMPCSV | cut -d, -f3); [[ $t == <-> ]] && print -r -- "| drive ${t}°C"; }

# ---- The timed write, with live progress ---------------------------------------------------------
# run_sus <label> <GB>: writes GB in one go (cache off), logs MB/s every second to <label>-per-second.csv,
# shows a live line, then sets R_AVG R_FIRST R_CLIFF R_AFTER R_LAST R_WORST R_SECS
run_sus() {
  local label=$1 gb=$(capgb $2) csv="$RUN/$1-per-second.csv" tag s m g n=0 first=0 cliff=- sum=0 eta r x
  local -a win; print $label > $PHASEF; R_SECS=""
  print "second,MB_per_s,GB_written" > $csv
  print "   writing ${gb} GB nonstop (Control-C stops and cleans up)"
  $BIN sus "$T/$label.bin" $gb 2>>"$RUN/errors.log" | while read -r tag s m g; do
    if [[ $tag == SUSDONE ]]; then R_SECS=${s%.*}; continue; fi
    [[ $tag == S ]] || continue
    print "$s,$m,$g" >> $csv; (( n++ )); (( sum += m ))
    win+=($m); (( ${#win} > 10 )) && shift win
    r=0; for x in $win; do (( r += x )); done; (( r /= ${#win} ))
    (( n == 10 )) && first=$r
    [[ $cliff == - ]] && (( n >= 10 && r < first * 6 / 10 )) && cliff=${g%.*}
    (( r > 0 )) && eta=$(mmss $(( (gb - ${g%.*}) * 1024 / r ))) || eta="?"
    printf "\r   %5d / %d GB | now %5d MB/s | avg %5d | %s | ~%s left %s       " \
      ${g%.*} $gb $r $(( sum / n )) "$([[ $cliff == - ]] && print 'fast lane still going' || print "fast lane ran out at ${cliff} GB")" "$eta" "$(lasttemp)"
  done
  print ""
  rm -f "$T/$label.bin"
  # Same rules as the internal SSD test: slowdown = first second the 10-s average drops under 60% of the first 10 s
  read R_AVG R_FIRST R_CLIFF R_AFTER R_LAST R_WORST R_GB <<< "$(awk -F, 'NR>1 { n++; v[n]=$2; g[n]=$3; s+=$2 }
    END { if (!n) { print "? ? - - ? ? 0"; exit } f=0; for (i=1;i<=10&&i<=n;i++) f+=v[i]; f/=(n<10?n:10)
      cg="-"; ci=0; for (i=10;i<=n;i++) { a=0; for (j=i-9;j<=i;j++) a+=v[j]; a/=10; if (a < 0.6*f) { cg=g[i]; ci=i; break } }
      af="-"; if (ci) { t=0; k=0; for (i=ci;i<=n;i++) { t+=v[i]; k++ } af=sprintf("%.0f", t/k) }
      l=0; k=0; for (i=(n>60?n-59:1);i<=n;i++) { l+=v[i]; k++ }
      w=1e9; for (i=10;i<=n;i++) { a=0; for (j=i-9;j<=i;j++) a+=v[j]; if (a/10<w) w=a/10 } if (w==1e9) w=f
      printf "%.0f %.0f %s %s %.0f %.0f %.0f\n", s/n, f, (cg=="-"?"-":sprintf("%.0f",cg)), af, l/k, w, g[n] }' "$csv")"
  [[ -z $R_SECS ]] && R_SECS=$(( $(wc -l < $csv) - 1 ))
}
sus_line() {  # one card line for the last run_sus
  print -n "avg ${R_AVG} MB/s, first 10 s ${R_FIRST}"
  [[ $R_CLIFF == - ]] && print -n " | no slowdown" || print -n " | fast lane ran out at ${R_CLIFF} GB, then ${R_AFTER} MB/s"
  print " | worst 10 s ${R_WORST} | last min ${R_LAST} | $(mmss $R_SECS) total"
}
rest() {  # rest <seconds> <why>: idle with a countdown (the drive does its cache cleanup now)
  local left=$(restsecs $1); print idle > $PHASEF
  while (( left > 0 )); do printf "\r   resting (%s): %s left %s      " "$2" "$(mmss $left)" "$(lasttemp)"; sleep 5; (( left -= 5 )); done; print ""
}
baseline() {
  print baseline > $PHASEF
  say "\n[$1] Sequential speed (5 GB, best of 3)..."
  read _ SW SR <<< "$($BIN seq "$T/seq.bin" $SEQMB 8 3)"; say "   write ${SW} MB/s | read ${SR} MB/s"
  sleep 10; say "[$1] Random 4K (QD1, then QD32)..."
  read _ _ R1 W1 <<< "$($BIN rand "$T/seq.bin" $RSECS 1)"; sleep 5
  read _ _ R32 W32 <<< "$($BIN rand "$T/seq.bin" $RSECS 32)"; rm -f "$T/seq.bin"
  say "   QD1 read ${R1} / write ${W1} MB/s | QD32 read ${R32} / write ${W32} MB/s"
}
copytest() {
  [[ -z $SRC ]] && return
  print copy > $PHASEF
  CGB=$(du -sk "$SRC" | awk '{printf "%.1f", $1/1048576}')
  (( ${CGB%.*} + 20 > $(gib "$VOL" 4) )) && { say "   Not enough room for the ${CGB} GB copy, skipping it."; CGB=""; return; }
  say "\n[$1] Real copy: ${SRC:t} (${CGB} GB) from this Mac to the drive..."
  sudo -n purge 2>/dev/null; sleep 5
  [[ -n $DEV ]] && ditto() { mkdir -p "${2:h}"; cp -R "$1" "$2"; }
  local t0=$EPOCHREALTIME; ditto "$SRC" "$T/copy/${SRC:t}" || say "   !! copy had an error"; sync
  CSECS=$(printf "%.1f" $(( EPOCHREALTIME - t0 ))); say "   ${CSECS} s ($(awk -v g=$CGB -v t=$CSECS 'BEGIN{printf "%.0f", g*1024/t}') MB/s)"
  rm -rf "$T/copy"
}


# ---- Run it ----------------------------------------------------------------------------------------
att_cooldown
TEMP0=$(temp_now); START=$EPOCHSECONDS
case $MODE in
  1) STEPS=5 ;; 2) STEPS=2 ;;
  3) STEPS=3 ;; 4) STEPS=2 ;;
esac
(( REVIEW )) && STEPS=8   # mode 12: 5 deep-test steps, small files, recording, fuller drive = 8 too

if [[ $MODE == (1|2|4) ]]; then
  baseline "1/$STEPS"
  [[ -n $SRC ]] && { sleep 30; copytest "1/$STEPS"; }
fi

if [[ $MODE == 4 ]]; then
  sleep 60; QGB=$(( FREE0 - 20 < 100 ? FREE0 - 20 : 100 ))
  say "\n[2/2] One ${QGB} GB write, speed every second..."; run_sus write100 $QGB; Q_LINE=$(sus_line)
fi

if [[ $MODE == (1|2) ]]; then
  sleep 60
  DGB=$(( TOT * 90 / 100 - $(gib "$VOL" 3) )); FMAX=$(( $(gib "$VOL" 4) - 20 )); (( DGB > FMAX )) && DGB=$FMAX
  (( DGB < 50 )) && [[ -z $DEV ]] && { cleanup; die "Only room for ${DGB} GB. Empty the drive (or reformat it APFS) and rerun."; }
  say "\n[2/$STEPS] DEEP FILL: ${DGB} GB nonstop (to about 90% full). This is the one that shows the cache."
  run_sus deepfill $DGB; D_LINE=$(sus_line); D_CLIFF=$R_CLIFF D_AFTER=$R_AFTER D_AVG=$R_AVG D_WORST=$R_WORST D_SECS=$R_SECS D_TEMP=$(lasttemp)
  say "   $D_LINE"
fi

if [[ $MODE == 1 ]]; then
  BGB=$(( $(gib "$VOL" 4) - 20 )); (( BGB > 500 )) && BGB=500
  say "\n[3/$STEPS] BACK-TO-BACK: deleted the fill, writing ${BGB} GB again right away (no rest)..."
  run_sus backtoback $BGB; B_LINE=$(sus_line); B_CLIFF=$R_CLIFF B_AVG=$R_AVG
  say "   $B_LINE"
  RGB=$(( TOT / 6 )); (( RGB > 300 )) && RGB=300
  say "\n[4/$STEPS] CACHE RECOVERY after 10 minutes idle, then a ${RGB} GB write..."
  rest 600 "10 min"; run_sus recover10 $RGB; R10_LINE=$(sus_line); R10_CLIFF=$R_CLIFF R10_AVG=$R_AVG
  say "   $R10_LINE"
  say "\n[5/$STEPS] CACHE RECOVERY after 30 minutes idle, then a ${RGB} GB write..."
  rest 1800 "30 min"; run_sus recover30 $RGB; R30_LINE=$(sus_line); R30_CLIFF=$R_CLIFF R30_AVG=$R_AVG
  say "   $R30_LINE"
fi

# ---- Dec 10: the new tests (alone, or after the deep test in the Review run) ------------------------
(( DO_COPY )) && run_copies
(( DO_SMALL )) && run_small
(( DO_RATE )) && run_rates

if [[ $MODE == 3 ]] || (( FULLER )); then
  if (( FULLER )); then FS1="8/8 (a)" FS2="8/8 (b)" FS3="8/8 (c)"; sleep 120; else FS1="1/3" FS2="2/3" FS3="3/3"; fi
  FGB=$(( TOT * 75 / 100 - $(gib "$VOL" 3) ))
  if (( FGB < 20 )) && [[ -z $DEV ]]; then
    if (( FULLER )); then say "\n[8/8] FULLER DRIVE: the drive is already about 75% full, so it's skipped."; F_SKIP=1
    else cleanup; die "The drive is already about 75% full. Empty it and rerun."; fi
  fi
fi
if [[ $MODE == 3 ]] || (( FULLER && ! F_SKIP )); then
  say "\n[$FS1] FULLER DRIVE: filling to 75% (${FGB} GB filler, logged too)..."
  print filler > $PHASEF
  $BIN sus "$T/filler.bin" $(capgb $FGB) | awk '/^S /{print $2","$3","$4; fflush()}' > "$RUN/filler-per-second.csv" &
  fp=$!; while kill -0 $fp 2>/dev/null; do printf "\r   filler: %s GB written     " "$(tail -1 "$RUN/filler-per-second.csv" | cut -d, -f3 | cut -d. -f1)"; sleep 2; done; print ""
  PFULL=$(( $(gib "$VOL" 3) * 100 / TOT ))
  say "   drive is ${PFULL}% full"
  say "\n[$FS2] Rest 10 minutes, then sequential speed at ${PFULL}% full..."
  rest 600 "10 min"
  print baseline > $PHASEF; read _ FSW FSR <<< "$($BIN seq "$T/seq.bin" $SEQMB 8 3)"; rm -f "$T/seq.bin"; say "   write ${FSW} MB/s | read ${FSR} MB/s"
  [[ $MODE == 3 ]] && { SW=$FSW; SR=$FSR; }   # mode 3 alone: same card as before
  sleep 60; QGB=$(( $(gib "$VOL" 4) - 20 )); (( QGB > 100 )) && QGB=100
  say "\n[$FS3] ${QGB} GB write at ${PFULL}% full, speed every second..."
  run_sus write100-full $QGB; Q_LINE=$(sus_line); say "   $Q_LINE"
fi

TEMPEND=$(temp_now); MAXT=$([[ -n $TEMPCMD ]] && awk -F, 'NR>1 && $3+0>m {m=$3+0} END{print m+0}' $TEMPCSV || print -r -- -)
cleanup; trap - INT TERM HUP

# ---- Card + CSV row ---------------------------------------------------------------------------------
CARD="$RUN/card.txt"
{ att_card_start "External SSD deep test: $MODENAME (Step 21)"
  print "Drive: $NAME | $MEDIA | $FS | $BUS | ${FREE0} of ${TOT} GB free at start"
  print "Port: ${PORT:-?} | cable: $CABLE | test time $(mmss $(( (EPOCHSECONDS - START) )) )"
  [[ $FS != APFS && -z $DEV ]] && print "Note: drive is $FS, not APFS (official runs: APFS)."
  (( USED0 * 100 / (TOT > 0 ? TOT : 1) > 10 )) && [[ $MODE != 3 ]] && print "Note: the drive was $(( USED0 * 100 / TOT ))% full at the start (official runs start empty)."
  [[ -n $SW ]] && print "Sequential (5GB, best of 3): write ${SW} MB/s | read ${SR} MB/s$([[ $MODE == 3 && -n $PFULL ]] && print "  (at ${PFULL}% full)")"
  (( FULLER )) && [[ -n $FSW ]] && print "FULLER DRIVE (${PFULL}% full) sequential (5GB, best of 3): write ${FSW} MB/s | read ${FSR} MB/s"
  (( F_SKIP )) && print "Fuller drive: skipped, the drive was already about 75% full."
  [[ -n $R1 ]] && print "Random 4K: QD1 read ${R1} / write ${W1} | QD32 read ${R32} / write ${W32} MB/s"
  [[ -n $CGB ]] && print "Real copy ${SRC:t} (${CGB} GB): ${CSECS} s"
  [[ -n $D_LINE ]] && print "DEEP FILL ${DGB} GB: $D_LINE"
  [[ -n $B_LINE ]] && print "BACK-TO-BACK ${BGB} GB: $B_LINE"
  [[ -n $R10_LINE ]] && print "AFTER 10 MIN REST ${RGB} GB: $R10_LINE"
  [[ -n $R30_LINE ]] && print "AFTER 30 MIN REST ${RGB} GB: $R30_LINE"
  [[ -n $Q_LINE ]] && print "${QGB} GB WRITE${PFULL:+ at ${PFULL}% full}: $Q_LINE"
  extra_card_lines
  print "Drive temp: start ${TEMP0:--} | max ${MAXT} | end ${TEMPEND:--} °C"
  print "Files: ${RUN:t}/ (per-second CSVs, chart-*.csv, temps.csv) | every drive on one chart: Charts/"
  sheet_lines
  att_card_end; } | tee "$CARD"
CSVALL="$OUTROOT/ssd-deep-results.csv"
# Dec 10: new columns go on the end; an older file gets the new header line (its old rows just stop sooner)
HDR="date,suite,mode,drive,media,fs,volume_GB,port,cable,mac,seq_write,seq_read,rnd_qd1_r,rnd_qd1_w,rnd_qd32_r,rnd_qd32_w,copy_GB,copy_s,deep_GB,deep_avg,deep_cache_runs_out_GB,deep_after_cache,deep_worst10s,deep_secs,b2b_GB,b2b_avg,b2b_cache_GB,rec10_GB,rec10_avg,rec10_cache_GB,rec30_avg,rec30_cache_GB,full_pct,write100_line,temp_start,temp_max,temp_end,run_folder,link,trim,c100_GB,c100_to_s,c100_back_s,c500_GB,c500_to_s,c500_back_s,small_files,small_GB,small_to_s,small_back_s,rec220,rec500,rec1000,full_seq_write,full_seq_read"
if [[ ! -f $CSVALL ]]; then print -r -- $HDR > $CSVALL
elif [[ $(head -1 $CSVALL) != $HDR ]]; then { print -r -- $HDR; tail -n +2 $CSVALL; } > $CSVALL.tmp && mv $CSVALL.tmp $CSVALL; fi
print -r -- "$STAMP,$SUITE,$MODENAME,\"$NAME\",\"$MEDIA\",$FS,$TOT,\"$PORT\",\"$CABLE\",\"$MAC\",$SW,$SR,$R1,$W1,$R32,$W32,$CGB,$CSECS,$DGB,$D_AVG,$D_CLIFF,$D_AFTER,$D_WORST,$D_SECS,$BGB,$B_AVG,$B_CLIFF,$RGB,$R10_AVG,$R10_CLIFF,$R30_AVG,$R30_CLIFF,$PFULL,\"$Q_LINE\",$TEMP0,$MAXT,$TEMPEND,\"${RUN:t}\",\"$LINK\",\"$TRIM\",$C100_GB,$C100_TO,$C100_BACK,$C500_GB,$C500_TO,$C500_BACK,$SM_N,$SM_GB,$SM_TO,$SM_BACK,\"$RATE220\",\"$RATE500\",\"$RATE1000\",$FSW,$FSR" >> $CSVALL
zsh "$HERE/att-ssd-chart.zsh" "$OUTROOT" "$RUN" 2>/dev/null && print "Charts: ${RUN:t}/chart-*.csv and Charts/ (every drive, .csv + .svg)"
print "Saved: $CARD"
print "All runs: $CSVALL"
exit 0
}
