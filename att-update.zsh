#!/bin/zsh
# =============================================================================
#  att-update.zsh  -  get the latest ATT test scripts on this Mac
# =============================================================================
#  Run on any test Mac (no GitHub login needed):
#    curl -fsSL https://raw.githubusercontent.com/adamtalkstech/att-Mac-tests/main/att-update.zsh | zsh
#  It downloads the newest scripts and instructions from GitHub and copies them
#  over ~/Downloads/Adam Talks Tech Tests. Only scripts and text files change:
#  Results, models, games, apps, license keys and test footage are never touched.
# =============================================================================
REPO=${ATT_REPO:-adamtalkstech/att-Mac-tests}
# Dec 10 (Adam: "Update scripts goes so slow now"): every step prints what it's doing and how long it took
# (also saved to ~/.att/update-times.log), and the copy only touches the script files, never the whole folder.
zmodload zsh/datetime; T0=$EPOCHREALTIME; TL=$T0; TIMES=()
step() { local now=$EPOCHREALTIME; TIMES+=("$1 $(printf %.1f $(( now - TL )))s"); TL=$now; }
copy_in() {   # copy_in <to>: only new or changed script files (size + date check), never Results/models/footage
  if [[ -x /usr/bin/rsync ]] && /usr/bin/rsync -a -c "$SRC/" "$1/" 2>/dev/null; then return 0; fi
  ditto "$SRC" "$1"
}
DEST=${ATT_DEST:-"$HOME/Downloads/Adam Talks Tech Tests"}
TMP=$(mktemp -d)
print "Getting the latest ATT test scripts from github.com/$REPO ..."
# Dec 4: download the exact newest commit, not "main". GitHub caches the main download for up to 5 minutes,
# so an update right after a fix was merged could still get the old lists (Mac Studio, Dec 4).
SHA=$(curl -fsSL -m 15 -H "Accept: application/vnd.github.sha" "https://api.github.com/repos/$REPO/commits/main" 2>/dev/null)
if [[ ${#SHA} == 40 && $SHA != *[^0-9a-f]* ]]; then URL="https://codeload.github.com/$REPO/zip/$SHA"
else SHA=""; URL="https://github.com/$REPO/archive/refs/heads/main.zip"; fi
curl -fsSL "$URL" -o "$TMP/latest.zip" \
  || { print "Download failed. Check the internet connection."; exit 1; }
ditto -x -k "$TMP/latest.zip" "$TMP/x" || { print "Couldn't unpack the download."; exit 1; }
step download
SRC=$(print -l "$TMP"/x/*/"Adam Talks Tech Tests"(N/) | head -1)
[[ -d $SRC ]] || { print "The download didn't have the test folder in it."; exit 1; }
if [[ ! -d $DEST ]]; then
  print "No test folder at $DEST yet. Drag \"Adam Talks Tech Tests\" from a test drive into Downloads first,"
  print "then run this again (the big files only come from the drive)."; exit 1
fi
n=$(find "$SRC" -type f | wc -l | tr -d ' ')
# Dec 10: set permissions on the downloaded copy (a few MB), not on the whole test folder. The old way walked
# every file in Downloads/Adam Talks Tech Tests (models, Steam, Lightroom previews, Final Cut libraries,
# Results), which got slower every time those grew.
find "$SRC" \( -name '*.sh' -o -name '*.zsh' -o -name '*.command' \) -exec chmod +x {} + 2>/dev/null
xattr -dr com.apple.quarantine "$SRC" 2>/dev/null
print "Copying the new scripts in..."
copy_in "$DEST" || { print "Copy failed."; exit 1; }
cp "$TMP"/x/*/VERSION.txt "$DEST/_Read Me First/SCRIPTS VERSION.txt" 2>/dev/null
step "copy to this Mac"
# Nov 21: keep plugged-in test drives current too (scripts and text only, a few MB), so a Mac that
# copies the folder off a drive starts with today's scripts. Skip with ATT_NODRIVES=1.
if [[ -z $ATT_NODRIVES ]]; then
  for v in /Volumes/*/"Adam Talks Tech Tests"(N/); do
    [[ $v == $DEST ]] && continue
    print "Updating the scripts on ${v:h:t}..."
    copy_in "$v" 2>/dev/null && cp "$TMP"/x/*/VERSION.txt "$v/_Read Me First/SCRIPTS VERSION.txt" 2>/dev/null && print "Also updated the scripts on ${v:h:t}"
    step "drive ${v:h:t}"
  done
fi
rm -rf "$TMP"
print "Updated $n script and instruction files in $DEST"
print "Version: $(head -1 "$DEST/_Read Me First/SCRIPTS VERSION.txt" 2>/dev/null)"
[[ -n $SHA ]] && print "GitHub copy: ${SHA[1,7]} (newest)"
print "Run This Next: $(sed -n 2p "$DEST/00 RUN THIS NEXT - all Macs.txt" 2>/dev/null | cut -c1-110)"
# Nov 22: get the Whisper kit locked to the Neural Engine if this Mac doesn't have it (copies from a drive, or
# downloads 2.8 GB from Hugging Face in the background; the queue also does this before Whisper).
if [[ -f "$DEST/Tools/att-whisper-kit.zsh" ]] && ! grep -q CPUAndNeuralEngine "$DEST/AI Tests/whisper-test/BUILD-INFO.txt" 2>/dev/null; then
  mkdir -p "$HOME/.att"; nohup zsh "$DEST/Tools/att-whisper-kit.zsh" > "$HOME/.att/whisper-kit.log" 2>&1 &!
  print "Getting the new Whisper kit in the background (log: ~/.att/whisper-kit.log)."
fi
# Nov 30: keep the Lightroom test set at 497 photos on this Mac and plugged-in drives (undoes an earlier fill)
if [[ -f "$DEST/Tools/att-lr-fill.zsh" ]]; then
  for r in "$DEST/Lightroom Test/RAWs"(N/) /Volumes/*/"Adam Talks Tech Tests"/"Lightroom Test"/RAWs(N/); do
    zsh "$DEST/Tools/att-lr-fill.zsh" "$r" 2>/dev/null | grep -q "back to empty" && print "Lightroom test set back to 497 photos in ${r:h:h:h:t}/.../RAWs."
  done
  step "Lightroom set check"
fi
# Nov 30 (Adam: "make sure the upload happens every script update"): gather Puget CSVs from app runs and
# upload any results not sent yet (Raw Results / Puget Detail + Drive), in the background so this stays quick.
# Only on a Mac that's set up for uploads; "now" sends only files newer than the last upload (no duplicates).
if [[ -s $HOME/.att/upload.conf && -f "$DEST/Tools/att-upload.zsh" ]]; then
  mkdir -p "$HOME/.att"
  nohup zsh -c 'cd "$1/Puget Test" 2>/dev/null && NOUPLOAD=1 zsh att-puget.zsh collect; zsh "$1/Tools/att-upload.zsh" now' _ "$DEST" > "$HOME/.att/update-upload.log" 2>&1 &!
  print "Uploading any results not sent yet (Puget CSVs included) in the background (log: ~/.att/update-upload.log)."
fi
# Show this Mac's next tests (00 RUN THIS NEXT) in TextEdit
if [[ -f "$DEST/Tools/att-next.zsh" ]]; then
  print "\nMaking this Mac's RUN THIS NEXT list (reads the Mac Tests sheet, up to a minute)..."
  zsh "$DEST/Tools/att-next.zsh" >/dev/null 2>&1 && print "Opened this Mac's RUN THIS NEXT list in TextEdit."
  step "Run This Next"
fi
mkdir -p "$HOME/.att"; print -r -- "$(date '+%Y-%m-%d %H:%M') total $(printf %.1f $(( EPOCHREALTIME - T0 )))s | ${(j: | :)TIMES}" >> "$HOME/.att/update-times.log"
print "Update took $(printf %.0f $(( EPOCHREALTIME - T0 )))s (${(j:, :)TIMES})."
# Nov 30 (Adam: "double-click commands for all, I can't copy and paste quickly"): a number menu after every
# update, so any test starts from the Update Scripts double-click. Only when someone is at the keyboard.
if [[ -t 0 && -z $ATT_NOMENU ]]; then
  T="$DEST/Tools"
  while true; do
    print "\n================ What next? (type a number, Return = done) ================"
    print "  1  Walk-away tests this Mac still needs (Run This Next)"
    print "  2  Lightroom exports 500 / 200 / 50 (Lightroom open with the test catalog)"
    print "  3  Lightroom export 500 only"
    print "  4  Log the last Lightroom export run (card + upload; use after a hand click)"
    print "  5  Permissions: Final Cut + Lightroom (once per Mac), then checks Final Cut"
    print "  6  Check the Lightroom test set is 497 photos (also done above)"
    print "  7  Upload results now (Puget CSVs included)"
    print "  8  Free up space (shows first, asks)"
    print "  9  Stacker part 1: closer (restart the Mac first)"
    print " 10  Stacker part 2: stacker (restart the Mac first)"
    print " 11  External SSD tests (P7 / P9: deep test, copies, small files, recording)"
    read -r "?Number: " c
    case $c in
      1)  zsh "$T/att-next.zsh" go ;;
      2)  zsh "$T/att-lr-exports.zsh" ;;
      3)  COUNTS="500" zsh "$T/att-lr-exports.zsh" ;;
      4)  zsh "$T/att-lr-exports.zsh" card ;;
      5)  zsh "$T/att-permissions.zsh" ;;
      6)  zsh "$T/att-lr-fill.zsh" ;;
      7)  ( cd "$DEST/Puget Test" && NOUPLOAD=1 zsh att-puget.zsh collect >/dev/null 2>&1 ); zsh "$T/att-upload.zsh" now; print "  Uploaded." ;;
      8)  zsh "$T/att-space.zsh" report; read -r "?Clear it now? (y/n) " a; [[ $a == [yY]* ]] && zsh "$T/att-space.zsh" ;;
      9)  ( cd "$DEST/Memory Test" && zsh att-stacker.zsh closer ) ;;
      10) ( cd "$DEST/Memory Test" && zsh att-stacker.zsh stacker ) ;;
      11) ( cd "$DEST/SSD Test" && zsh att-ssd-deep.zsh ) ;;
      "") break ;;
      *)  print "  Pick 1-11, or just Return to finish." ;;
    esac
  done
fi
