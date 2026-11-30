#!/bin/zsh
# Double-click if Final Cut / Numbers / Logic won't open (even by hand). Tests freeze some macOS background
# services while they run; this wakes them all up. Asks for your Mac password once.
cd ~/Downloads/"Adam Talks Tech Tests" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
print "Waking up the background services tests pause (password may be asked)..."
zsh Tools/att-resume-bg.zsh
print "Quitting any stuck Final Cut..."
pkill -9 -f "Final Cut[^/]*\.app/Contents/MacOS/" 2>/dev/null && print "  (a stuck Final Cut was force-quit)"
sleep 3
print "\nNow open Final Cut by hand (hold Option, pick Test Library rev). Does it open?"
read -r "?Press Return to close this window."
