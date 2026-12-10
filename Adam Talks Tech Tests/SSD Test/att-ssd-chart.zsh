#!/bin/zsh
# =============================================================================
#  att-ssd-chart.zsh - chart files for the external SSD tests (Dec 10 2026). Runs by itself at the end of
#  every att-ssd-deep.zsh run; run it by hand to rebuild:  zsh att-ssd-chart.zsh "<Results/<Mac>/SSD External>"
# =============================================================================
#  In each run folder:  chart-<test>.csv   one row per GB written: GB, MB/s (that GB's average speed)
#  In Charts/:          <test>-compare.csv  every drive's newest run side by side (GB, drive 1, drive 2, ...)
#                       <test>-compare.svg  the same as a quick-look line chart (opens in Safari / Quick Look)
#                       recording-compare.csv  camera recording: MB/s every second, every drive
#  Tests: deepfill, backtoback, recover10, recover30, write100 (speed over GB written), copy100/500 to + back.
# =============================================================================
OUTROOT=${1:?give the SSD External folder}; ONE=$2
CH="$OUTROOT/Charts"; mkdir -p "$CH"

# 1) per run: speed per GB written (from the per-second CSVs: second,MB_per_s,GB_written)
perrun() {
  local d=$1 f t
  for f in "$d"/*-per-second.csv(N); do
    t=${${f:t}%-per-second.csv}; [[ $t == rec* ]] && continue
    awk -F, 'NR>1 && $3!="" { g=int($3); if (g<1) g=1; s[g]+=$2; n[g]++; if (g>m) m=g }
      END { print "GB_written,MB_per_s"; for (i=1;i<=m;i++) if (n[i]) printf "%d,%.0f\n", i, s[i]/n[i] }' "$f" > "$d/chart-$t.csv"
  done
}
if [[ -n $ONE ]]; then perrun "$ONE"; else for d in "$OUTROOT"/*(N/); do [[ ${d:t} == Charts ]] || perrun "$d"; done; fi

# 2) newest run per drive (drive name from the card's "Drive:" line)
typeset -A newest
for d in "$OUTROOT"/*(N/on); do   # sorted by name = date, oldest first, so the newest wins
  [[ ${d:t} == Charts || ! -f $d/card.txt ]] && continue
  n=$(awk -F'Drive: ' '/^Drive: / {split($2,a," [|] "); print a[1]; exit}' "$d/card.txt")
  [[ -n $n ]] || continue
  for f in "$d"/chart-*.csv(N) "$d"/rec*-per-second.csv(N); do k="$n|${${f:t}#chart-}"; newest[$k]=$f; done
done

# 3) side by side + SVG, per test
svg() {  # svg <csv> <title> <x label>
  awk -F, -v title="$2" -v xl="$3" '
    NR==1 { for (i=2;i<=NF;i++) name[i]=$i; nc=NF; next }
    { x[NR]=$1; for (i=2;i<=nc;i++) { y[NR,i]=$i; if ($i+0>ym) ym=$i+0 } if ($1+0>xm) xm=$1+0; nr=NR }
    END {
      W=1200; H=640; L=90; R=30; T=60; B=70; pw=W-L-R; ph=H-T-B
      step=1000; if (ym<=2000) step=500; if (ym<=600) step=100; ymax=(int(ym/step)+1)*step
      ns=split("1 2 5 10 20 25 50 100 200 250 500 1000 2000 5000", nice, " "); xs=nice[ns]; for (q=1;q<=ns;q++) if (xm/nice[q] <= 10) { xs=nice[q]; break }
      split("#2563eb #f97316 #16a34a #dc2626 #9333ea #0891b2", col, " ")
      printf "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%d\" height=\"%d\" font-family=\"Helvetica, Arial\" font-size=\"16\">\n", W, H
      printf "<rect width=\"100%%\" height=\"100%%\" fill=\"#fff\"/>\n<text x=\"%d\" y=\"36\" font-size=\"24\" font-weight=\"bold\">%s</text>\n", L, title
      for (v=0; v<=ymax; v+=step) { yy=T+ph-v/ymax*ph; printf "<line x1=\"%d\" x2=\"%d\" y1=\"%.1f\" y2=\"%.1f\" stroke=\"#e5e7eb\"/><text x=\"%d\" y=\"%.1f\" text-anchor=\"end\" fill=\"#555\">%d</text>\n", L, L+pw, yy, yy, L-10, yy+5, v }
      for (v=0; v<=xm; v+=xs) { xx=L+(xm?v/xm:0)*pw; printf "<line x1=\"%.1f\" x2=\"%.1f\" y1=\"%d\" y2=\"%d\" stroke=\"#f3f4f6\"/><text x=\"%.1f\" y=\"%d\" text-anchor=\"middle\" fill=\"#555\">%d</text>\n", xx, xx, T, T+ph, xx, T+ph+24, v }
      printf "<text x=\"%d\" y=\"%d\" text-anchor=\"middle\" fill=\"#333\">%s</text>\n", L+pw/2, H-18, xl
      printf "<text x=\"22\" y=\"%d\" text-anchor=\"middle\" fill=\"#333\" transform=\"rotate(-90 22 %d)\">MB/s</text>\n", T+ph/2, T+ph/2
      for (i=2;i<=nc;i++) { p=""; for (r=2;r<=nr;r++) if (y[r,i]!="") p=p sprintf("%.1f,%.1f ", L+(xm?x[r]/xm:0)*pw, T+ph-y[r,i]/ymax*ph)
        c=col[(i-2)%6+1]; printf "<polyline fill=\"none\" stroke=\"%s\" stroke-width=\"3\" points=\"%s\"/>\n", c, p
        printf "<rect x=\"%d\" y=\"%d\" width=\"18\" height=\"6\" fill=\"%s\"/><text x=\"%d\" y=\"%d\">%s</text>\n", L+pw-260, T+12+(i-2)*24, c, L+pw-236, T+20+(i-2)*24, name[i] }
      print "</svg>" }' "$1" > "${1%.csv}.svg"
}
typeset -a tests=(deepfill backtoback recover10 recover30 write100 write100-full copy100-to copy100-back copy500-to copy500-back small-to small-back rec220-per-second rec500-per-second rec1000-per-second)
for t in $tests; do
  typeset -a drives=() files=()
  for k in ${(ok)newest}; do [[ ${k#*|} == $t.csv ]] && { drives+=(${k%%|*}); files+=($newest[$k]); }; done
  (( ${#files} )) || continue
  out="$CH/${t%-per-second}-compare.csv"
  # join on the first column (GB written, or second for recording); column 2 of each file is MB/s
  awk -F, -v names="${(j:|:)drives}" 'BEGIN { nd=split(names, nm, "|") }
    FNR==1 { fi++; next } { k=$1+0; v[k,fi]=$2; if (!(k in seen)) { seen[k]=1; keys[++nk]=k } }
    END { printf "%s", (FILENAME ~ /rec[0-9]+-per-second/ ? "second" : "GB_written"); for (i=1;i<=nd;i++) printf ",%s", nm[i]; print ""
      n=asort_keys(keys, nk); for (j=1;j<=nk;j++) { k=keys[j]; printf "%s", k; for (i=1;i<=nd;i++) printf ",%s", v[k,i]; print "" } }
    function asort_keys(a, n,   i, j, t) { for (i=2;i<=n;i++) { t=a[i]; for (j=i-1;j>=1 && a[j]>t;j--) a[j+1]=a[j]; a[j+1]=t } return n }' $files > "$out"
  case $t in
    deepfill) ti="Writing until the drive is 90% full" ;; backtoback) ti="Second big write, no rest" ;;
    recover10) ti="Write after 10 minutes idle" ;; recover30) ti="Write after 30 minutes idle" ;;
    write100*) ti="100 GB write" ;; copy100-to) ti="100GB folder copy to the drive" ;; copy100-back) ti="100GB folder copy back to the Mac" ;;
    copy500-to) ti="500GB folder copy to the drive" ;; copy500-back) ti="500GB folder copy back to the Mac" ;;
    small-to) ti="Small files to the drive" ;; small-back) ti="Small files back to the Mac" ;;
    rec*) ti="Camera recording at ${${t#rec}%-per-second} MB/s (written each second)" ;;
  esac
  case $t in rec*) xl="Seconds" ;; *) xl="GB written" ;; esac
  svg "$out" "$ti" "$xl"
done
exit 0
