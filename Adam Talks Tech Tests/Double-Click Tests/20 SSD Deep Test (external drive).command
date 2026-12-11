#!/bin/zsh
# Double-click: external SSD deep test (Run Order 21). Built for the Samsung P7 vs P9: fills the drive far past its
# fast cache and logs the speed every second. Pick the test by number (1 full deep ~1.5-3 hrs on 2TB, 2 deep fill,
# 3 fuller drive, 4 quick, 5 LED log, Dec 10: 6 copies 100GB + 500GB, 7 small files, 8 camera recording, 9 review run,
# 10 iPhone/iPad hand checks, 11 = 6+7+8, Dec 10 night: 12 everything but the copies = 1+7+8+3), then the drive. Sets itself up (Xcode tools, drive temps). Hands off after that.
cd ~/Downloads/"Adam Talks Tech Tests"/"SSD Test" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
zsh att-ssd-deep.zsh
print ""
read -r "?Done. Press Return to close this window."
