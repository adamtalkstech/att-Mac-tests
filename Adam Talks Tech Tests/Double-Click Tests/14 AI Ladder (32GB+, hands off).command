#!/bin/zsh
# Double-click: AI ladder (Run Order 14d), Qwen3.8 27B at 4 / 5 / 6 / 8-bit, about 20 min plus copying.
# Runs even when Walk-Away says nothing to run. 32GB+ Macs only.
# Plug in a test drive that has AI Tests/LM Studio Models (Extreme Pro, LaCie TB5 or PROBLADE):
# the script copies the 27B models in (up to ~84 GB), then runs each one. Card logs itself.
cd ~/Downloads/"Adam Talks Tech Tests"/"AI Tests" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
zsh lmstudio-bench.sh ladder
print ""
read -r "?Done. Press Return to close this window."
