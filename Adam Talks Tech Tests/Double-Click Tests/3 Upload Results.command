#!/bin/zsh
# Double-click to run. Gathers Puget CSVs and uploads everything not sent yet.
cd ~/Downloads/"Adam Talks Tech Tests" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
( cd "Puget Test" && NOUPLOAD=1 zsh att-puget.zsh collect ); zsh Tools/att-upload.zsh now
print ""
read -r "?Done. Press Return to close this window."
