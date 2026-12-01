#!/bin/zsh
# Double-click: AI ladder (Run Order 14d), Qwen3.8 27B at 4 / 5 / 6 / 8-bit, about 20 min plus copying.
# Runs even when Walk-Away says nothing to run. 32GB+ Macs only.
# Plug in a test drive that has AI Tests/LM Studio Models (Extreme Pro, LaCie TB5 or PROBLADE).
# Step 1 copies the 27B models in (up to ~84 GB) and STOPS if any are missing. Step 2 runs them. Card logs itself.
cd ~/Downloads/"Adam Talks Tech Tests"/"AI Tests" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
if ! grep -q "Nothing ran = nothing logged" lmstudio-bench.sh; then
  print "!! This Mac's AI Tests scripts are old. Double-click Update Scripts first, then this again."
  read -r "?Press Return to close."; exit 1
fi
print "STEP 1 of 2 · Copying the four 27B models onto this Mac (skips any already here)..."
print "Drives plugged in: ${(j:, :)${(f)$(print -l /Volumes/*/"Adam Talks Tech Tests"(N/:h:t))}:-none}"
zsh att-models.zsh get Qwen3.8-27B-MLX-4bit Qwen3.8-27B-MLX-5bit Qwen3.8-27B-MLX-6bit Qwen3.8-27B-MLX-8bit
rc=$?
if (( rc == 1 )); then
  print "\n!! Not all four models made it onto this Mac (see the !! lines above). Nothing was run or logged."
  print "   Photo this for Claude."
  read -r "?Press Return to close."; exit 1
fi
print "\nSTEP 2 of 2 · Running the ladder..."
NOFETCH=1 zsh lmstudio-bench.sh ladder
print ""
read -r "?Done. Press Return to close this window."
