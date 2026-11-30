#!/bin/zsh
# Double-click to run. RAM test part 1. Restart the Mac first, then double-click.
cd ~/Downloads/"Adam Talks Tech Tests" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
cd "Memory Test" && zsh att-stacker.zsh closer
print ""
read -r "?Done. Press Return to close this window."
