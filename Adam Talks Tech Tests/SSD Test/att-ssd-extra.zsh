# =============================================================================
#  att-ssd-extra.zsh - the Dec 10 2026 tests for att-ssd-deep.zsh (sourced by it, not run on its own)
# =============================================================================
#  Real copies (100GB + 500GB folders, to the drive and back), small files, camera recording (steady
#  write rates), hand checks (iPhone / iPad), link speed + TRIM, and the SSDLOG lines that put the
#  results in the "Adam Talks Tech Mac SSD Speed Tests" sheet. Nothing to set up: the card uploads to the Mac
#  Tests sheet's Raw Results like every test, and the SSD sheet's Auto Log tab reads the SSDLOG lines from there
#  (IMPORTRANGE). A NOT CLEAN card is left out. Format: SSDLOG | <Drive Name, no size> | <column header> | <value>
#  Copies use ditto, the same real file copy the Finder does (every file, its metadata too), so the
#  times are what a viewer gets dragging the folder. The Mac's file cache is cleared before every copy,
#  so a copy back reads from the drive, not RAM.
# =============================================================================
[[ -n $DEV ]] && ditto() { mkdir -p "$2"; cp -R "$1"/. "$2"; }

fmt_t() {  # seconds -> the sheet's style: "16.5s" under a minute, "2:15", "1:02:03"
  awk -v t="$1" 'BEGIN { if (t == "") exit; if (t < 60) { printf "%.1fs", t; exit }
    s = int(t + 0.5); if (s >= 3600) printf "%d:%02d:%02d", s/3600, (s%3600)/60, s%60; else printf "%d:%02d", s/60, s%60 }'; }
mbs() { awk -v g="$1" -v t="$2" 'BEGIN { if (t > 0) printf "%.0f", g*1024/t }'; }
stepn() { if (( REVIEW )); then print -r -- "$1/8"; elif [[ $MODE == 11 ]]; then print -r -- "$(( $1 - 5 ))/3"; else print -r -- "1/1"; fi; }
gbof() { [[ -d $1 ]] && du -sk "$1" 2>/dev/null | awk '{printf "%.1f", $1/1048576}' || print 0; }
nfiles() { find "$1" -type f 2>/dev/null | wc -l | tr -d ' '; }
used_k() { df -k "$1" | awk 'NR==2{print $3}'; }

# ---- Link speed + TRIM (best effort, from System Information; full output kept in the run folder) ------
link_info() {
  LINK="unknown"; TRIM="unknown"
  [[ -n $DEV ]] && { LINK=dev; TRIM=dev; return; }
  local f="$RUN/system-info.txt" k w pm
  # An APFS volume's own media name is often "AppleAPFSMedia": use the physical drive's name under it
  [[ -n $PHYS ]] && pm=$(diskutil info -plist "/dev/$PHYS" 2>/dev/null | plutil -extract MediaName raw -o - - 2>/dev/null)
  [[ -n $pm && ( -z $MEDIA || $MEDIA == *APFS* ) ]] && MEDIA=$pm
  { system_profiler SPThunderboltDataType SPUSBHostDataType SPNVMeDataType 2>/dev/null
    system_profiler SPUSBDataType 2>/dev/null; } > "$f"
  w=(${=MEDIA}); k=${(L)${w[1,2]}}   # first two words of the drive's own name, e.g. "samsung pssd"
  local dn=${(L)${MEDIA#* }}           # its device name without the maker, e.g. "pssd p7" (how Thunderbolt/USB lists it)
  # Dec 10 fix: read the link from the drive's own Thunderbolt/USB4 entry (mode + upstream port speed, e.g.
  # "USB4 v2, 40 Gb/s"), then from USB ("Link Speed: 10 Gb/s"). The NVMe entry's "Link Speed: 2.5 GT/s" is the
  # PCIe tunnel's placeholder, not the real link, so it's never used (the P7's first card showed it).
  LINK=$(awk -v k="$dn" '/^Thunderbolt\/USB4:/ {tb=1} /^[A-Za-z].*:$/ && !/^Thunderbolt/ {tb=0}
    tb && index(tolower($0), k ":") {hit=1; next}
    hit && /Mode: [A-Za-z]/ && md=="" {md=$0; sub(/^ *Mode: */,"",md)}
    hit && /Speed:/ {sp=$0; sub(/^ *Speed: */,"",sp); print (md!="" ? md ", " : "") sp; exit}' "$f")
  [[ -z $LINK ]] && LINK=$(awk -v k="$dn" '/^USB:/ {u=1} /^[A-Za-z].*:$/ && !/^USB:/ {u=0}
    u && index(tolower($0), k) {hit=1} hit && /Link Speed:/ {sub(/^ *Link Speed: */,""); print "USB " $0; exit}' "$f")
  [[ -z $LINK ]] && LINK="unknown"
  [[ $LINK == unknown && $BUS == PCI-Express ]] && LINK="USB4/Thunderbolt (PCIe), see system-info.txt"
  TRIM=$(awk -v k="$k" '/^NVMExpress|^ *NVMExpress:/ {nv=1} index(tolower($0), k) && nv {hit=1} hit && /TRIM Support/ {print $NF; exit}' "$f")
  case $TRIM in Yes) TRIM=yes ;; No) TRIM=no ;; *) TRIM="not listed (macOS may not TRIM it)" ;; esac
  say "Link: $LINK | TRIM: $TRIM"
}

# ---- Copy folders: found and measured at the start, before you walk away --------------------------------
copy_prep() {
  CP100=${ATT_SSD_C100:-$HOME/Claude/SSD Test 100}; CP500=${ATT_SSD_C500:-$HOME/Claude/SSD Test 500}
  say "\nMeasuring the copy folders (a few seconds)..."
  C100_GB=$(gbof "$CP100"); C500_GB=$(gbof "$CP500")
  # Dec 10: the 500GB set started life in "SSD Test 100". If it hasn't been renamed yet, use it as the 500GB set.
  if (( ${C500_GB%.*} < 50 && ${C100_GB%.*} > 300 )); then
    say "   \"SSD Test 100\" holds ${C100_GB} GB, so it's the 500GB set. Using it for the 500GB copy."
    say "   (Rename it to \"SSD Test 500\" and put the ~100 GB set in \"SSD Test 100\" for the 100GB copy.)"
    CP500=$CP100; C500_GB=$C100_GB; CP100=""; C100_GB=""
  fi
  [[ -z $DEV ]] && (( ${C100_GB%.*} < 1 )) && { CP100=""; C100_GB=""; }
  [[ -z $DEV ]] && (( ${C500_GB%.*} < 1 )) && { CP500=""; C500_GB=""; }
  [[ -z $CP100 && -z $CP500 ]] && { cleanup 2>/dev/null; die "No copy folders found (~/Claude/SSD Test 100 and SSD Test 500). Nothing was run."; }
  # Standard sizes: only these go in the sheet's 100GB / 500GB columns (anything else is on the card only)
  C100_STD=0; C500_STD=0
  [[ -n $C100_GB ]] && (( ${C100_GB%.*} >= 80 && ${C100_GB%.*} <= 130 )) && C100_STD=1
  [[ -n $C500_GB ]] && (( ${C500_GB%.*} >= 450 && ${C500_GB%.*} <= 600 )) && C500_STD=1
  [[ -n $DEV ]] && { C100_STD=1; C500_STD=1; }
  [[ -n $C100_GB ]] && C100_N=$(nfiles "$CP100"); [[ -n $C500_GB ]] && C500_N=$(nfiles "$CP500")
  local big=${C500_GB:-$C100_GB} macfree=$(gib "$HOME" 4); MACFREE0=$macfree
  (( ${big%.*} + 20 > $(gib "$VOL" 4) )) && say "   !! The drive has $(gib "$VOL" 4) GB free, not enough for the ${big} GB set. That copy will be skipped."
  C100_CB=0; C500_CB=0
  # Dec 10: the copy back needs room on this Mac (the P7's 500GB copy back was skipped for space). Ask now,
  # before you walk away, instead of skipping it silently hours later.
  local need=$(( ${big%.*} + 30 )) a
  while [[ -z $DEV ]] && (( macfree < need )); do
    say "   !! The copy back needs ${need} GB free on this Mac, it has ${macfree} GB."
    read -r "a?   Free some space (Trash too), then press Return to check again. Or type s to skip the copy back: "
    [[ $a == [sS]* ]] && break
    macfree=$(gib "$HOME" 4); MACFREE0=$macfree
  done
  [[ -n $C100_GB ]] && (( ${C100_GB%.*} + 30 <= macfree )) && C100_CB=1
  [[ -n $C500_GB ]] && (( ${C500_GB%.*} + 30 <= macfree )) && C500_CB=1
  (( C500_CB || C100_CB )) && say "   Copy back: room for it (${macfree} GB free). Nothing else to answer, you can walk away after the password."
  [[ -n $C100_GB ]] && say "   100GB set: ${C100_GB} GB, ${C100_N} files$( (( C100_STD )) || print " (not ~100 GB, so the card has it but the sheet doesn't)")$( (( C100_CB )) || print ", no copy back (this Mac is short on space)")"
  [[ -n $C500_GB ]] && say "   500GB set: ${C500_GB} GB, ${C500_N} files$( (( C500_STD )) || print " (not ~500 GB, so the card has it but the sheet doesn't)")$( (( C500_CB )) || print ", no copy back (this Mac has ${macfree} GB free, needs $(( ${C500_GB%.*} + 30 )))")"
  [[ -z $C100_GB ]] && say "   100GB set: not found, skipped."
  return 0
}

# copy_timed <from> <to> <label> <volume to watch>: a real copy (ditto), speed every second -> <label>-per-second.csv
copy_timed() {
  local src=$1 dst=$2 csv="$RUN/$3-per-second.csv" watch=$4 total=$5 u0 u last t tl t0 sec=0 cp m g
  print "second,MB_per_s,GB_done" > $csv
  sudo -n purge 2>/dev/null; sleep 5
  u0=$(used_k "$watch"); last=$u0; t0=$EPOCHREALTIME; tl=$t0
  ditto "$src" "$dst" 2>>"$RUN/errors.log" & cp=$!
  while kill -0 $cp 2>/dev/null; do
    sleep 1; u=$(used_k "$watch"); t=$EPOCHREALTIME; (( t - tl < 0.2 )) && continue; (( sec++ ))
    m=$(( (u - last) / 1024.0 / (t - tl) )); (( m < 0 )) && m=0; g=$(( (u - u0) / 1048576.0 )); last=$u; tl=$t
    printf "%d,%.0f,%.2f\n" $sec $m $g >> $csv
    printf "\r   %6.1f / %s GB | now %5.0f MB/s | %s %s       " $g $total $m "$(mmss $sec)" "$(lasttemp)"
  done
  wait $cp; CT_RC=$?; sync
  CT_SECS=$(printf "%.1f" $(( EPOCHREALTIME - t0 ))); print ""
  (( CT_RC )) && say "   !! the copy reported an error (see errors.log)"
}

run_copies() {
  print copy > $PHASEF
  say "\n[$(stepn 6)] REAL COPIES. Resting 10 minutes first, so every drive starts its copies the same way..."
  rest 600 "10 min, then the copies"
  local set src gb n std cb to back nd
  for set in 100 500; do
    if [[ $set == 100 ]]; then src=$CP100 gb=$C100_GB n=$C100_N std=$C100_STD cb=$C100_CB; else src=$CP500 gb=$C500_GB n=$C500_N std=$C500_STD cb=$C500_CB; fi
    [[ -z $src ]] && continue
    (( ${gb%.*} + 20 > $(gib "$VOL" 4) )) && { say "   Not enough room on the drive for the ${gb} GB set, skipped."; continue; }
    say "\n   ${set}GB set (${gb} GB, ${n} files): this Mac -> drive"
    copy_timed "$src" "$T/c$set" "copy${set}-to" "$VOL" "$gb"; to=$CT_SECS
    nd=$(nfiles "$T/c$set"); [[ $nd != $n ]] && { say "   !! only $nd of $n files made it"; COPY_BAD="${COPY_BAD:+$COPY_BAD, }${set}GB copy had $nd of $n files"; }
    say "   to the drive: $(fmt_t $to) ($(mbs $gb $to) MB/s)"
    back=""
    if (( cb )); then
      sleep 60; CBDIR=$HOME/.att/ssd-copyback; rm -rf "$CBDIR"; mkdir -p "$CBDIR"
      say "   ${set}GB set: drive -> this Mac (cache cleared, so it reads from the drive)"
      copy_timed "$T/c$set" "$CBDIR/c$set" "copy${set}-back" "$HOME" "$gb"; back=$CT_SECS
      say "   back to the Mac: $(fmt_t $back) ($(mbs $gb $back) MB/s)"
      rm -rf "$CBDIR"
    fi
    rm -rf "$T/c$set"; sleep 60
    if [[ $set == 100 ]]; then C100_TO=$to C100_BACK=$back; else C500_TO=$to C500_BACK=$back; fi
  done
}

run_small() {
  print small > $PHASEF
  SMDIR=${ATT_SSD_SMALL:-$HOME/Claude/SSD Test Small}; SM_N=${ATT_SSD_SMALL_N:-9000}
  say "\n[$(stepn 7)] SMALL FILES: ${SM_N} photo-library files (8 MB RAWs, 2 MB JPEGs, 64 KB sidecars)"
  if [[ $(nfiles "$SMDIR") != $SM_N ]]; then
    (( $(gib "$HOME" 4) < 15 )) && { say "   This Mac needs 15 GB free to make the set. Skipped."; SM_N=""; return; }
    say "   Making the set once in ${SMDIR/#$HOME/~} (about 10 GB, same files every time)..."
    rm -rf "$SMDIR"; mkdir -p "$SMDIR"; $BIN tree "$SMDIR" $SM_N >/dev/null || { say "   Couldn't make it, skipped."; SM_N=""; return; }
  fi
  SM_GB=$(gbof "$SMDIR")
  (( ${SM_GB%.*} + 20 > $(gib "$VOL" 4) )) && { say "   Not enough room on the drive, skipped."; SM_N=""; return; }
  rest 120 "2 min"
  say "   this Mac -> drive"; copy_timed "$SMDIR" "$T/small" "small-to" "$VOL" "$SM_GB"; SM_TO=$CT_SECS
  [[ $(nfiles "$T/small") != $SM_N ]] && COPY_BAD="${COPY_BAD:+$COPY_BAD, }small-files copy was short"
  say "   to the drive: $(fmt_t $SM_TO) ($(mbs $SM_GB $SM_TO) MB/s, $(awk -v n=$SM_N -v t=$SM_TO 'BEGIN{printf "%.0f", n/t}') files/s)"
  sleep 30; CBDIR=$HOME/.att/ssd-copyback; rm -rf "$CBDIR"; mkdir -p "$CBDIR"
  say "   drive -> this Mac"; copy_timed "$T/small" "$CBDIR/small" "small-back" "$HOME" "$SM_GB"; SM_BACK=$CT_SECS
  say "   back to the Mac: $(fmt_t $SM_BACK) ($(mbs $SM_GB $SM_BACK) MB/s, $(awk -v n=$SM_N -v t=$SM_BACK 'BEGIN{printf "%.0f", n/t}') files/s)"
  rm -rf "$CBDIR" "$T/small"
}

# ---- Camera recording: a steady write like a camera (2-second buffer). Lost data = dropped frames -------
run_rates() {
  print recording > $PHASEF
  say "\n[$(stepn 8)] CAMERA RECORDING: steady 220 / 500 / 1,000 MB/s, 10 minutes each"
  local r secs csv tag a b c d e need free v line
  for r in 220 500 1000; do
    secs=600; [[ -n $DEV ]] && secs=3
    free=$(gib "$VOL" 4); need=$(( r * secs / 1024 + 20 ))
    (( need > free )) && secs=$(( (free - 20) * 1024 / r ))
    (( secs < 60 )) && [[ -z $DEV ]] && { say "   Not enough room for the ${r} MB/s run, skipped."; continue; }
    rest 120 "2 min"
    say "   ${r} MB/s for $(mmss $secs)$([[ $r == 220 ]] && print " (ProRes 422 HQ 4K60 class)")"
    csv="$RUN/rec${r}-per-second.csv"; print "second,MB_per_s,backlog_MB,lost_MB" > $csv; RD=""
    $BIN rate "$T/rec.bin" $r $secs 2>>"$RUN/errors.log" | while read -r tag a b c d e; do
      if [[ $tag == RATEDONE ]]; then RD="$a $b $c $d $e"; continue; fi
      [[ $tag == R ]] || continue
      print "$a,$b,$c,$d" >> $csv
      printf "\r   %s / %s | writing %5d MB/s | buffer %3d%% full | lost %d MB %s     " "$(mmss $a)" "$(mmss $secs)" $b $(( c * 100 / (r * 2) )) $d "$(lasttemp)"
    done
    print ""; rm -f "$T/rec.bin"
    read a b c d e <<< "$RD"   # secs avg max_backlog lost late
    if [[ -z $RD ]]; then v="error"; line="didn't finish (see errors.log)"
    elif (( ${d%.*} == 0 )); then v="held"; line="held it the whole time (avg ${b} MB/s, buffer peaked at $(( ${c%.*} * 100 / (r * 2) ))%)"
    else v="dropped $(awk -v l=$d -v r=$r -v s=$a 'BEGIN{printf "%.0f%%", l*100/(r*s)}')"; line="$v of the data (lost $(awk -v l=$d 'BEGIN{printf "%.1f", l/1024}') GB, behind for $e s, avg ${b} MB/s)"; fi
    say "   $line"
    typeset -g RATE$r="$v" RATELINE$r="$line" RATESECS$r=$secs
  done
}

# ---- Hand checks (mode 10) ---------------------------------------------------------------------------
hand_checks() {
  yn() { local a; read -r "a?$1 (y/n, Return = didn't try): "; case $a in [yY]*) print yes ;; [nN]*) print no ;; *) print "" ;; esac; }
  print "\nHand checks for $NAME. Try each one, then answer. Return skips a question."
  read -r "IPH?Which iPhone did you try it on (e.g. iPhone 17 Pro, Return = none)? "
  if [[ -n $IPH ]]; then
    IPH_SEE=$(yn "   Does it show up in the iPhone's Files app?")
    read -r "IPH_MODE?   Which ProRes setting did you record to it (e.g. 4K60 ProRes Log, Return = didn't)? "
    [[ -n $IPH_MODE ]] && IPH_REC=$(yn "   Did it record to the drive with no warning and no dropped frames?")
    IPH_PWR=$(yn "   Did the iPhone power the drive by itself (no hub, no extra power)?")
  fi
  read -r "IPD?Which iPad did you try (Return = none)? "; [[ -n $IPD ]] && IPD_SEE=$(yn "   Does it show up in the iPad's Files app?")
  read -r "FMT?Format when you tried them (APFS / exFAT, Return = skip): "
  read -r "TOUCH?How did the drive feel right after a long write? (1 cool, 2 warm, 3 hot, Return = skip): "
  case $TOUCH in 1) TOUCH=cool ;; 2) TOUCH=warm ;; 3) TOUCH=hot ;; *) TOUCH="" ;; esac
  read -r "HNOTE?Anything else (Return = nothing): "
  local sum=""
  [[ -n $IPH ]] && sum="$IPH: Files ${IPH_SEE:-?}${IPH_MODE:+, $IPH_MODE ${IPH_REC:-?}}${IPH_PWR:+, powers it ${IPH_PWR}}"
  [[ -n $IPD ]] && sum="${sum:+$sum; }$IPD: Files ${IPD_SEE:-?}"
  [[ -n $FMT && -n $sum ]] && sum="$sum ($FMT)"
  { att_card_start "External SSD: hand checks (Step 21, mode 10)"
    print "Drive: $NAME | ${MEDIA}"
    [[ -n $IPH ]] && print "iPhone ($IPH): Files app ${IPH_SEE:-not checked} | ProRes ${IPH_MODE:-not tried}${IPH_MODE:+: ${IPH_REC:-?}} | powers it alone: ${IPH_PWR:-not checked}"
    [[ -n $IPD ]] && print "iPad ($IPD): Files app ${IPD_SEE:-not checked}"
    [[ -n $FMT ]] && print "Format: $FMT"
    [[ -n $TOUCH ]] && print "Feel after a long write: $TOUCH"
    [[ -n $HNOTE ]] && print "Notes: $HNOTE"
    [[ -n $sum ]] && print -r -- "SSDLOG | $BASENAME | iPhone / iPad | $sum"
    [[ -n $TOUCH ]] && print -r -- "SSDLOG | $BASENAME | Feel after long write | $TOUCH"
    att_card_end; } | tee "$RUN/hand-checks.txt"
}

# ---- Card lines for the new tests -----------------------------------------------------------------------
extra_card_lines() {
  print "Link: ${LINK:-?} | TRIM: ${TRIM:-?} | Mac: $MAC"
  [[ -n $C100_TO ]] && print "100GB copy (${C100_GB} GB, ${C100_N} files): to drive $(fmt_t $C100_TO) ($(mbs $C100_GB $C100_TO) MB/s)${C100_BACK:+ | back to Mac $(fmt_t $C100_BACK) ($(mbs $C100_GB $C100_BACK) MB/s)}"
  [[ -n $C500_TO ]] && print "500GB copy (${C500_GB} GB, ${C500_N} files): to drive $(fmt_t $C500_TO) ($(mbs $C500_GB $C500_TO) MB/s)${C500_BACK:+ | back to Mac $(fmt_t $C500_BACK) ($(mbs $C500_GB $C500_BACK) MB/s)}"
  # Dec 10: say why a copy back is missing (the P7's first card just left it out)
  [[ -n $C100_TO ]] && (( ! C100_CB )) && print "100GB copy back skipped: this Mac had ${MACFREE0} GB free, needs $(( ${C100_GB%.*} + 30 ))."
  [[ -n $C500_TO ]] && (( ! C500_CB )) && print "500GB copy back skipped: this Mac had ${MACFREE0} GB free, needs $(( ${C500_GB%.*} + 30 )). Free space and rerun 6 for it."
  [[ -n $SM_TO ]] && print "Small files (${SM_N} files, ${SM_GB} GB): to drive $(fmt_t $SM_TO) | back to Mac $(fmt_t $SM_BACK)"
  local r v
  for r in 220 500 1000; do v=RATELINE$r; [[ -n ${(P)v} ]] && { v2=RATESECS$r; print "Camera recording ${r} MB/s ($(mmss ${(P)v2})): ${(P)v}"; }; done
  (( DO_COPY )) && [[ $TRIM == no || $TRIM == not* ]] && print "Note: macOS doesn't TRIM this drive, so copies after a deep fill can be slower than on a freshly erased drive. Same order for every drive keeps it fair."
  return 0
}

# ---- SSD sheet lines (the SSD sheet's Auto Log tab reads them from Raw Results; NOT CLEAN leaves them out) ---
sheet_lines() {
  local -a why
  [[ -z $DEV ]] && pmset -g batt 2>/dev/null | grep -q "Battery Power" && why+=("Mac on battery")
  [[ -z $DEV && $FS != APFS ]] && why+=("drive is $FS, not APFS")
  [[ $MODE != 3 ]] && (( USED0 * 100 / (TOT > 0 ? TOT : 1) > 10 )) && why+=("drive $(( USED0 * 100 / TOT ))% full at the start")
  [[ -n $COPY_BAD ]] && why+=("$COPY_BAD")
  (( ${#why} )) && print "NOT CLEAN: ${(j:; :)why}. Fix it and rerun; the sheet keeps the old values."
  local -a L
  sl() { [[ -n $2 && $2 != *\?* ]] && L+=("SSDLOG | $BASENAME | $1 | $2"); }   # "?" = the test didn't give a number
  (( C100_STD )) && { sl "100GB Transfer" "$(fmt_t $C100_TO)"; sl "100GB copy back" "$(fmt_t $C100_BACK)"; }
  (( C500_STD )) && { sl "500GB Transfer" "$(fmt_t $C500_TO)"; sl "500GB copy back" "$(fmt_t $C500_BACK)"; }
  if [[ -n $D_LINE && $D_AVG == <-> ]]; then
    sl "Fast lane runs out (GB)" "$([[ $D_CLIFF == - ]] && print "no slowdown in ${DGB} GB" || print $D_CLIFF)"
    [[ $D_AFTER != - ]] && sl "After fast lane (MB/s)" "$D_AFTER"
    sl "Deep fill avg (MB/s)" "$D_AVG"
  fi
  [[ -n $B_LINE && $B_AVG == <-> ]] && sl "Back-to-back 500GB avg (MB/s)" "$B_AVG"
  [[ -n $R30_LINE && $R30_AVG == <-> ]] && sl "Fast lane after 30 min rest (GB)" "$([[ $R30_CLIFF == - ]] && print "no slowdown in ${RGB} GB" || print $R30_CLIFF)"
  [[ $MODE == 1 && -n $R1 ]] && sl "Random 4K QD1 read / write (MB/s)" "$R1 / $W1"
  [[ -n $SM_TO ]] && sl "Small files to / back" "$(fmt_t $SM_TO) / $(fmt_t $SM_BACK)"
  [[ -n $RATE220$RATE500$RATE1000 ]] && sl "Camera recording 220 / 500 / 1000 MB/s" "${RATE220:--} / ${RATE500:--} / ${RATE1000:--}"
  [[ $MAXT == <1-> ]] && [[ -n $D_LINE ]] && sl "Max drive temp (°C)" "$MAXT"
  if (( ${#L} )); then
    sl "Test Mac / port / link" "$MAC | ${PORT:-?} | ${LINK:-?}"; sl "TRIM" "$TRIM"
    print -rl -- $L
  fi
  return 0
}
