#!/bin/zsh
# Double-click to run. Lightroom times itself (ATT Export Test plugin). Time the initial previews FIRST (fresh import, by hand), then run this. Denoise 1 + 50 after.
cd ~/Downloads/"Adam Talks Tech Tests" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
zsh Tools/att-lr-exports.zsh
print ""
read -r "?Done. Press Return to close this window."
