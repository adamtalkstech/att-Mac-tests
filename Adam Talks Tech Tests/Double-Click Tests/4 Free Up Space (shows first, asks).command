#!/bin/zsh
# Double-click to run. Lists what is using space, then asks before clearing. Don't use right before a queue (the queue clears space itself).
cd ~/Downloads/"Adam Talks Tech Tests" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
zsh Tools/att-space.zsh report; print ""; read -r "?Clear it now? It asks about anything without a drive copy. (y/n) " a; [[ $a == [yY]* ]] && zsh Tools/att-space.zsh
print ""
read -r "?Done. Press Return to close this window."
