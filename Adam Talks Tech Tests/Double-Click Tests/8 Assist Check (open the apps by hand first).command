#!/bin/zsh
# Double-click AFTER opening Final Cut (project in the timeline), Numbers (Stack Test Workbook) and Logic by hand.
cd ~/Downloads/"Adam Talks Tech Tests" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
zsh Tools/att-assist-check.zsh
print ""
read -r "?Done. Press Return to close this window."
