#!/bin/zsh
# Double-click: Final Cut Magnetic Mask Analyze timing (Run Order 19), 3 runs, about 8 min, hands off.
# Opens Final Cut and the Test Library itself. Card logs itself.
cd ~/Downloads/"Adam Talks Tech Tests"/"Final Cut Test" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
zsh att-fcp-neural.zsh
print ""
read -r "?Done. Press Return to close this window."
