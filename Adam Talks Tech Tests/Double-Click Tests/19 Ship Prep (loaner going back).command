#!/bin/zsh
# Double-click on a LOANER right before it ships back. Uploads anything not sent yet, removes the upload key,
# then walks you through the sign-outs one app at a time (it opens each app for you). Nothing else is deleted.
T=~/Downloads/"Adam Talks Tech Tests"/Tools
cd ~/Downloads/"Adam Talks Tech Tests" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
print "SHIP PREP · $(scutil --get ComputerName 2>/dev/null)"
print "------------------------------------------------------------"
print "1 of 5 · Sending any results not uploaded yet..."
zsh "$T/att-upload.zsh" now
print ""
step() { print "\n$1"; [[ -n $2 ]] && open -a "$2" 2>/dev/null; read -r "?   Press Return when done (or if this Mac doesn't have it)... "; }
step "2 of 5 · DaVinci Resolve Studio: Help > Deactivate License (frees the activation for another Mac), then quit Resolve." "DaVinci Resolve"
step "3 of 5 · Adobe: in Creative Cloud, click your profile picture > Sign out (frees one of your two Adobe activations)." "Creative Cloud"
step "4 of 5 · Steam: Steam menu > Sign Out (or Change Account... > Log Out), then quit Steam." "Steam"
print "\n5 of 5 · Removing the upload key from this Mac..."
zsh "$T/att-upload.zsh" forget
[[ -f ~/.att/upload.conf ]] && print "!! The upload key is still there: ~/.att/upload.conf" || print "   ✓ Upload key gone."
print "\nAlso check before it goes in the box: close the LICENSES file if it's open, and eject any test drive."
read -r "?Done. Press Return to close this window."
