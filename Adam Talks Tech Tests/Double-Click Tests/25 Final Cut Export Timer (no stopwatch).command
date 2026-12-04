#!/bin/zsh
# Double-click to time a Final Cut export without a stopwatch (Dec 4 2026, Adam: "automatically check the
# time stamps for FCPX exports so no hand timing"). Pick the export by number, then press Return the moment
# you click Share > Save. It watches the Export folder and stops by itself when the file stops changing.
ROOT=~/Downloads/"Adam Talks Tech Tests"
[[ -d $ROOT/Tools ]] || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
EXP="$ROOT/Export"; mkdir -p "$EXP"
print "\n============ Final Cut export timer ============"
print "  1  30-min export, Apple Devices 4K"
print "  2  30-min export, Social Media 4K"
print "  3  3-min export, Social Media 4K"
print "  4  Something else (type a name)"
read -r "?Number: " c
case $c in
  1) T="FCP 30 min Apple Devices 4K" ;;
  2) T="FCP 30 min Social Media 4K" ;;
  3) T="FCP 3 min Social Media 4K" ;;
  4) read -r "?Name for this export: " T; T=${T:-FCP export} ;;
  *) print "No export picked."; read -r "?Press Return to close."; exit 0 ;;
esac
# The timer needs an empty Export folder. Old exports move to _To Delete (Free Up Space clears it).
old=( "$EXP"/*(DN) ); old=( ${old:#*/.DS_Store} )
if (( ${#old} )); then
  dst="$ROOT/_To Delete/Export $(date +%Y-%m-%d_%H%M%S)"; mkdir -p "$dst"
  mv "${old[@]}" "$dst/" && print "Moved ${#old} old export file(s) out of Export into _To Delete."
fi
open "$EXP"
print "\nIn Final Cut: File > Share > the preset for \"$T\"."
print "In the Save window, save into Downloads > Adam Talks Tech Tests > Export (the folder that just opened)."
print "Have the Save button ready, then come back here.\n"
cd "$ROOT/Tools" && zsh att-export-timer.zsh "" "$T"
print "\nSend Claude the Export time line above."
read -r "?Done. Press Return to close this window."
