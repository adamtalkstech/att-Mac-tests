#!/bin/zsh
# Double-click: run ONE RAM / Memory test by number, even when Walk-Away says nothing to run.
# Plug in a test drive first (Final Cut library, Logic project, clips). Card logs itself.
cd ~/Downloads/"Adam Talks Tech Tests"/"Memory Test" || { print "Put the Adam Talks Tech Tests folder in Downloads first."; read -k1; exit 1; }
print "Which RAM test?"
print "  1  Real Day everyday        ~70 min"
print "  2  Real Day creator         ~80 min (Final Cut, Logic, Pixelmator, Qwen)"
print "  3  App RAM                  ~25 min"
print "  4  Responsiveness           ~50 min"
print "  5  Clean vs Loaded          ~20 min"
read -r "n?Number: "
case $n in
  1) zsh att-realday.zsh everyday ;;
  2) zsh att-realday.zsh creator ;;
  3) zsh att-appmem.zsh ;;
  4) zsh att-responsiveness.zsh ;;
  5) zsh att-loaded.zsh ;;
  *) print "No test picked." ;;
esac
print ""
read -r "?Done. Press Return to close this window."
