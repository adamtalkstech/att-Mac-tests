#!/bin/zsh
setopt extendedglob
# Double-click: 1-minute report on how LM Studio stores the Qwen3.8 27B builds on this Mac, sent to Claude
# (uploaded with the results). Changes nothing except: puts back LM Studio's 27B grouping file if a ladder run
# set it aside, and restarts LM Studio, so the Qwen 27B + App RAM tests keep working.
ROOT=~/Downloads/"Adam Talks Tech Tests"; cd "$ROOT" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
MAC=$(scutil --get ComputerName 2>/dev/null); OUT="$ROOT/Results/$MAC/LM Studio"; mkdir -p "$OUT"
F="$OUT/lmstudio-27b-check_$(date +%Y-%m-%d_%H%M).txt"
L=$HOME/.lmstudio
{
print "LM Studio 27B check · $MAC · $(date)"
print "LM Studio app: $(defaults read "/Applications/LM Studio.app/Contents/Info" CFBundleShortVersionString 2>/dev/null)"
print "\n== top of ~/.lmstudio"; ls -la $L 2>&1
print "\n== hub (depth 4)"; find $L/hub -maxdepth 4 2>/dev/null | head -80
print "\n== parked-hub"; find $L/parked-hub 2>/dev/null | head -40
print "\n== model folders with 27 in the name"; find $L/models -maxdepth 2 -iname "*27b*" 2>/dev/null
for d in $L/models/*/*27[Bb]*(N/); do print "\n-- $d"; ls -la "$d" | head -25; done
print "\n== every small file under ~/.lmstudio that mentions qwen3.8-27b (not the weights)"
grep -rIl --exclude="*.safetensors" -i "qwen3.8-27b" $L 2>/dev/null | grep -v "/models/.*\.safetensors" | head -40
for y in $L/hub/**/(model.yaml|manifest.json)(N.) $L/parked-hub/**/(model.yaml|manifest.json)(N.); do
  grep -qi "qwen3.8-27b" "$y" || continue; print "\n== $y"; head -c 4000 "$y"; print; done
for j in $(grep -rIl -i "qwen3.8-27b" $L/.internal 2>/dev/null | head -8); do print "\n== $j (first 3000 chars)"; head -c 3000 "$j"; print; done
print "\n== lms ls --json (27B entries)"; $L/bin/lms ls --json 2>/dev/null | /usr/bin/python3 -c 'import sys,json
d=json.load(sys.stdin); d=d if isinstance(d,list) else d.get("models",[])
print(json.dumps([m for m in d if "27b" in json.dumps(m).lower()],indent=1)[:4000])' 2>&1
} > "$F" 2>&1
print "Report written: ${F#$ROOT/}"
# put the grouping file back if a ladder run parked it
if [[ -n $(print -l $L/parked-hub/**/(model.yaml|manifest.json)(N.)) ]]; then
  print "Putting LM Studio's 27B grouping file back..."; zsh "$ROOT/AI Tests/att-models.zsh" unpark-hub
fi
print "Sending it to Claude..."; zsh "$ROOT/Tools/att-upload.zsh" now
read -r "?Done. Tell Claude it's sent. Press Return to close."
