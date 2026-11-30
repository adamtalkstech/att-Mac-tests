#!/bin/zsh
# Double-click to run. Runs every walk-away test this Mac still needs (same as att-next.zsh go).
cd ~/Downloads/"Adam Talks Tech Tests" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
zsh Tools/att-next.zsh go
print ""
read -r "?Done. Press Return to close this window."
