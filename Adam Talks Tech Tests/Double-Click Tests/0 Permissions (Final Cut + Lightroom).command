#!/bin/zsh
# Double-click once per test Mac: lets Final Cut and Lightroom open the test files in Downloads, then checks Final Cut.
cd ~/Downloads/"Adam Talks Tech Tests" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
zsh Tools/att-permissions.zsh
print ""
read -r "?Done. Press Return to close this window."
