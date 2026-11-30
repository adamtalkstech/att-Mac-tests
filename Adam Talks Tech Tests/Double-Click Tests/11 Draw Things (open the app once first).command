#!/bin/zsh
# Double-click: Draw Things image gen (Run Order 18). Plug in a test drive that has the Z-Image Turbo model
# (Image Gen Test/Draw Things Models). The script copies the model in, opens Draw Things and waits for the
# API server: when it asks, turn on Settings > API Server (HTTP, port 7860) and pick Z-Image Turbo.
# Warm-up + 3 timed runs at 1024 and 2048, card logs itself.
cd ~/Downloads/"Adam Talks Tech Tests"/"Image Gen Test" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
zsh att-drawthings.zsh
print ""
read -r "?Done. Press Return to close this window."
