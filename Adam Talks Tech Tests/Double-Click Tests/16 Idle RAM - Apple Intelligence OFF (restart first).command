#!/bin/zsh
# Double-click: Idle RAM, Run Order 17e (off). Restart, log in, double-click this, hands off ~8 min.
# Before: Apple Intelligence OFF in System Settings > Apple Intelligence & Siri (then restart).
# It quits anything that opened at login, waits 5 min, measures 5 times, keeps the middle one. Card logs itself.
cd ~/Downloads/"Adam Talks Tech Tests"/"Memory Test" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
zsh att-idle.zsh off
print ""
print "Now turn Apple Intelligence back ON (System Settings > Apple Intelligence & Siri)."
read -r "?Done. Press Return to close this window."
