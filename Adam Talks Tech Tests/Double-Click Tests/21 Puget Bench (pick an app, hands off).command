#!/bin/zsh
# Double-click: run Puget Bench for one app by number (Run Order step 12), then upload the result.
# Laptops: Apple's charger, on a desk. Lightroom Classic only while no other Mac is running Lightroom.
cd ~/Downloads/"Adam Talks Tech Tests"/"Puget Test" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
print "Which Puget Bench? (step 12, Standard preset)"
print "  1  DaVinci Resolve"
print "  2  Premiere Pro"
print "  3  Photoshop"
print "  4  Lightroom Classic   (only if no other Mac is running Lightroom)"
print "  5  After Effects"
print "  6  All five, one after another"
read -r "n?Number: "
case $n in
  1) a=("DaVinci Resolve") ;; 2) a=("Premiere Pro") ;; 3) a=("Photoshop") ;;
  4) a=("Lightroom Classic") ;; 5) a=("After Effects") ;; 6) a=(all) ;;
  *) print "No app picked."; read -r "?Press Return to close."; exit 0 ;;
esac
zsh att-puget.zsh run "${a[@]}"
print "\nUploading results..."
NOUPLOAD=1 zsh att-puget.zsh collect; ( cd .. && zsh Tools/att-upload.zsh now )
print ""
read -r "?Done. Press Return to close this window."
