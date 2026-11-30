#!/bin/zsh
# =============================================================================
#  att-lr-fill.zsh  -  keep the Lightroom test set at 497 photos (Nov 30 2026, reversed)
# =============================================================================
#  The 500-file RAWs folder has 3 empty files (DSD04734-36.ARW), so every Lightroom export run on every
#  Mac has used 497 photos. Adam's call (Nov 30): keep it at 497 so all results compare. A fill earlier on
#  Nov 30 copied real photos into those 3 names on a few drives/Macs; this puts them back to empty
#  (only if they're exact copies of the first 3 ARWs, the fill's donors). Safe to run any time.
#  Use:  zsh att-lr-fill.zsh [RAWs folder]
# =============================================================================
setopt null_glob
DIR=${1:-${0:A:h:h}/"Lightroom Test"/RAWs}
[[ -d $DIR ]] || exit 0
donors=( "$DIR"/*.ARW(.L+0on) ); n=0; i=1
for e in DSD04734.ARW DSD04735.ARW DSD04736.ARW; do
  f="$DIR/$e"; [[ -s $f ]] || { (( i++ )); continue; }
  for d in ${donors[1,6]}; do [[ ${d:t} == DSD0473[456].ARW ]] && continue; cmp -s "$f" "$d" && { : > "$f"; (( n++ )); break; }; done
  (( i++ ))
done
(( n )) && print "Lightroom test set: put $n filled file(s) back to empty (set stays 497 photos, same as every run)."
exit 0
