#!/bin/zsh
# Double-click: THE RAM test. 200 RAW photos (Apple RAW engine), HandBrake and Qwen 9B on an empty Mac, then again with
# 80 Safari tabs + Qwen 9B loaded. About 25-30 min, hands off. No Adobe needed.
cd ~/Downloads/"Adam Talks Tech Tests" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
zsh "Memory Test/att-loaded.zsh"
print ""
read -r "?Done. Press Return to close this window."
