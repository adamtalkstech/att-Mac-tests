#!/bin/zsh
# Double-click (Dec 2): puts back the LM Studio models this Mac's AI tests use, from a plugged-in test drive.
#   every Mac: Qwen 9B + Gemma (these two are now protected from Free Up Space, so they stay put)
#   24GB+:     also the Qwen 27B (4-bit) and the MoE
# Replaces half-deleted copies, shows live progress, then checks LM Studio lists them.
# Plug in the LaCie, Extreme Pro or PROBLADE first (the OWC has no models). Nothing on the drive is touched.
ROOT=~/Downloads/"Adam Talks Tech Tests"
cd "$ROOT/AI Tests" 2>/dev/null || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
print "ATT · Run Order step 14 · Restore AI models\n"
zsh att-models.zsh restore
print ""
read -r "?Done. Press Return to close this window."
