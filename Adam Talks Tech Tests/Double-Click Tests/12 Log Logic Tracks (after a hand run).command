#!/bin/zsh
# Double-click after a Logic track-count run by hand: asks for the track counts (256 buffer, then 32,
# 64 and 128; Return skips), saves them with the Mac, chip, macOS and Logic version, and logs the card.
cd ~/Downloads/"Adam Talks Tech Tests"/"Logic Test" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
zsh att-logic-log.zsh
print ""
read -r "?Done. Press Return to close this window."
