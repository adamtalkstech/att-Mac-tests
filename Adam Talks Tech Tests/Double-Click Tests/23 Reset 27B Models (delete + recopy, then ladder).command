#!/bin/zsh
setopt extendedglob
# Double-click (M6 32GB, or any Mac whose AI ladder won't run): deletes this Mac's Qwen3.8 27B builds and LM Studio's
# 27B group entry, copies the four builds fresh from the test drive (~84 GB, ~10 min), then runs the AI ladder.
# Plug in the Extreme Pro, LaCie TB5 or PROBLADE first. It shows exactly what it will delete and asks before deleting.
ROOT=~/Downloads/"Adam Talks Tech Tests"; AI="$ROOT/AI Tests"; L=$HOME/.lmstudio
cd "$AI" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
[[ -n $(print -l /Volumes/*/"Adam Talks Tech Tests"/"AI Tests"/"LM Studio Models"(N/)) ]] || {
  print "!! Plug in a test drive with AI Tests/LM Studio Models (Extreme Pro, LaCie TB5 or PROBLADE) first."; read -k1; exit 1; }
print "STEP 1 of 4 · Saving a report of how LM Studio has the 27B now (for Claude)..."
zsh "$ROOT/Double-Click Tests/22 LM Studio 27B Check (sends Claude a report).command" </dev/null >/dev/null 2>&1
print "\nSTEP 2 of 4 · These will be DELETED (the copies on the test drive are not touched):"
del=( $L/models/*/*(N/) ); del=( ${(M)del:#(#i)*qwen3.8-27b*} )
# Dec 1: keep LM Studio's hub entry (the 27B only shows up through it on LM Studio 0.4.28)
for d in $del; do print "   $(du -sh "$d" 2>/dev/null | cut -f1)  ${d#$HOME/}"; done
(( ${#del} )) || print "   (nothing found)"
read -r "ok?Type y and press Return to delete them: "
[[ $ok == [yY]* ]] || { print "Nothing deleted."; read -k1; exit 0; }
"$L/bin/lms" server stop >/dev/null 2>&1; osascript -e 'quit app "LM Studio"' >/dev/null 2>&1
for i in {1..30}; do pgrep -xq "LM Studio" || break; sleep 1; done
for d in $del; do rm -rf "$d" && print "   deleted ${d#$HOME/}"; done
print "\nSTEP 3 of 4 · Copying the four 27B builds fresh from the drive (~84 GB)..."
zsh att-models.zsh get Qwen3.8-27B-MLX-4bit Qwen3.8-27B-MLX-5bit Qwen3.8-27B-MLX-6bit Qwen3.8-27B-MLX-8bit
open -ga "LM Studio"; sleep 20
print "\nWhat LM Studio lists now (want four separate 27B models, not one with Variants):"
"$L/bin/lms" ls 2>/dev/null | grep -i "27b" | sed 's/^/   /'
print "\nSTEP 4 of 4 · Running the AI ladder..."
NOFETCH=1 zsh lmstudio-bench.sh ladder
print ""
read -r "?Done. Press Return to close this window."
