#!/bin/zsh
# Double-click: run ONE LM Studio test by number, even when Walk-Away says nothing to run.
# Copies the models it needs from a plugged-in test drive. Card logs itself.
cd ~/Downloads/"Adam Talks Tech Tests"/"AI Tests" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
print "Which AI test?"
print "  1  Coding (9B + MoE)        ~15 min"
print "  2  MoE (30B-A3B)            ~20 min"
print "  3  Qwen 27B                 ~20 min"
print "  4  Qwen 9B                  ~20 min"
print "  5  Agents (4 at once)       ~10 min"
print "  6  Whisper                  ~10 min"
print "  7  AI ladder (32GB+)        ~20 min + copying"
read -r "n?Number: "
case $n in
  1) t=coding ;; 2) t=moe ;; 3) t=qwen27b ;; 4) t=qwen9b ;; 5) t=agents ;; 6) t=whisper ;; 7) t=ladder ;;
  *) print "No test picked."; read -r "?Press Return to close."; exit 0 ;;
esac
zsh lmstudio-bench.sh $t
print ""
read -r "?Done. Press Return to close this window."
