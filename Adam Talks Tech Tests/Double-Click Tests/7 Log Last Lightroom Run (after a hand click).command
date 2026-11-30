#!/bin/zsh
# Double-click after you started the ATT Export Test plugin by hand in Lightroom: waits for it to finish, prints the card, uploads it.
cd ~/Downloads/"Adam Talks Tech Tests" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
zsh Tools/att-lr-exports.zsh card
print ""
read -r "?Done. Press Return to close this window."
