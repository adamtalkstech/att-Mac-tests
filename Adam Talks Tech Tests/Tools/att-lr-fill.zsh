#!/bin/zsh
# =============================================================================
#  att-lr-fill.zsh  -  make the Lightroom test set a true 500 photos (Nov 30 2026)
# =============================================================================
#  3 of the 500 files in Lightroom Test/RAWs (DSD04734-36.ARW) have been empty (0 bytes) since 2023, so
#  every "500 photos" export so far was really 497. This replaces each empty RAW with a copy of a real
#  photo of the same type, always the SAME donors (the first good files by name), so every Mac and drive
#  ends up with the identical 500-photo set. Safe to run again: only empty files are touched.
#  Use:  zsh att-lr-fill.zsh [RAWs folder]   (default: this test folder's Lightroom Test/RAWs)
#  att-lr-exports.zsh runs it by itself; the ATT Export Test plugin then adds the new files to the catalog.
# =============================================================================
setopt null_glob
DIR=${1:-${0:A:h:h}/"Lightroom Test"/RAWs}
[[ -d $DIR ]] || { print "No RAWs folder at $DIR"; exit 1; }
typeset -a empty donors; typeset -A used
empty=( "$DIR"/*.(ARW|arw|RW2|rw2)(.L0) )
(( ${#empty} )) || { print "Lightroom test set: all $(ls "$DIR" | wc -l | tr -d ' ') files are real photos."; exit 0; }
n=0
for e in $empty; do
  ext=${e:e}
  donors=( "$DIR"/*.${ext}(.L+0on) )            # same type, non-empty, sorted by name
  d=""; for c in $donors; do [[ -z ${used[$c]} ]] && { d=$c; break; }; done
  [[ -n $d ]] || { print "!! No real .$ext photo to copy for ${e:t}"; continue; }
  used[$d]=1
  cp -p "$d" "$e" && touch "$e" && print "  ${e:t}  <- copy of ${d:t}" && (( n++ ))
done
print "Lightroom test set: filled $n empty file(s), now $(print -l "$DIR"/*(.L+0) | wc -l | tr -d ' ') real photos."
