#!/bin/zsh
# Double-click: run just the walk-away tests you pick, by number, even when Run This Next lists more.
# Same as the walk-away (#1): password once, cooldowns, frees space, copies test files back from a
# plugged-in test drive, live progress, every card in one queue file, uploads at the end.
cd ~/Downloads/"Adam Talks Tech Tests" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
print "Which walk-away tests? Type one or more numbers with spaces (e.g. 2 6), they run in that order."
print "   1  Blender (step 9)                  ~15 min"
print "   2  Red Autumn (step 9b)              ~12 min"
print "   3  Xcode (step 8)                    ~10 min"
print "   4  Cinebench (step 7)                ~35 min"
print "   5  HandBrake (step 11)               ~15 min"
print "   6  Qwen 9B (step 14a)                ~20 min"
print "   7  Gemma 4B (step 14c)               ~6 min"
print "   8  Whisper (step 14f)                ~10 min"
print "   9  Sustained CPU (step 10)           ~35 min"
print "  10  Internal SSD (step 20)            ~20 min  (needs 25% of the drive free; 4 Free Up Space first)"
print "  11  Responsiveness (step 17b)         ~50 min"
print "  12  App RAM (step 17c)                ~25 min"
print "  13  Real Day everyday (step 17d)      ~70 min"
print "  14  Real Day creator (step 17d)       ~80 min"
read -r "n?Numbers: "
typeset -A K; K=(1 blender 2 redautumn 3 xcode 4 cinebench 5 handbrake 6 qwen9b 7 gemma 8 whisper 9 sustained 10 ssdint 11 responsiveness 12 appmem 13 realday 14 realdaycreator)
q=(); for i in ${=n}; do [[ -n ${K[$i]} ]] && q+=(${K[$i]}) || print "  ($i isn't on the list, skipped)"; done
(( ${#q} )) || { print "No test picked."; read -r "?Press Return to close."; exit 0; }
print "Running: ${(j:, :)q}\n"
QUEUE="${q[*]}" zsh Tools/att-queue.zsh
print ""
read -r "?Done. Press Return to close this window."
