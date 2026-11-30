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
DEST=${ATT_DEST:-"$HOME/Downloads/Adam Talks Tech Tests"}
TMP=$(mktemp -d)
print "Getting the latest ATT test scripts from github.com/$REPO ..."
curl -fsSL "https://github.com/$REPO/archive/refs/heads/main.zip" -o "$TMP/latest.zip" \
  || { print "Download failed. Check the internet connection."; exit 1; }
ditto -x -k "$TMP/latest.zip" "$TMP/x" || { print "Couldn't unpack the download."; exit 1; }
SRC=$(print -l "$TMP"/x/*/"Adam Talks Tech Tests"(N/) | head -1)
[[ -d $SRC ]] || { print "The download didn't have the test folder in it."; exit 1; }
if [[ ! -d $DEST ]]; then
  print "No test folder at $DEST yet. Drag \"Adam Talks Tech Tests\" from a test drive into Downloads first,"
  print "then run this again (the big files only come from the drive)."; exit 1
fi
n=$(find "$SRC" -type f | wc -l | tr -d ' ')
ditto "$SRC" "$DEST" || { print "Copy failed."; exit 1; }
find "$DEST" \( -name '*.sh' -o -name '*.zsh' -o -name '*.command' \) -exec chmod +x {} + 2>/dev/null
xattr -dr com.apple.quarantine "$DEST" 2>/dev/null
cp "$TMP"/x/*/VERSION.txt "$DEST/_Read Me First/SCRIPTS VERSION.txt" 2>/dev/null
# Nov 21: keep plugged-in test drives current too (scripts and text only, a few MB), so a Mac that
# copies the folder off a drive starts with today's scripts. Skip with ATT_NODRIVES=1.
if [[ -z $ATT_NODRIVES ]]; then
  for v in /Volumes/*/"Adam Talks Tech Tests"(N/); do
    [[ $v == $DEST ]] && continue
    ditto "$SRC" "$v" 2>/dev/null && cp "$TMP"/x/*/VERSION.txt "$v/_Read Me First/SCRIPTS VERSION.txt" 2>/dev/null && print "Also updated the scripts on ${v:h:t}"
  done
fi
rm -rf "$TMP"
print "Updated $n script and instruction files in $DEST"
print "Version: $(head -1 "$DEST/_Read Me First/SCRIPTS VERSION.txt" 2>/dev/null)"
# Nov 22: get the Whisper kit locked to the Neural Engine if this Mac doesn't have it (copies from a drive, or
# downloads 2.8 GB from Hugging Face in the background; the queue also does this before Whisper).
if [[ -f "$DEST/Tools/att-whisper-kit.zsh" ]] && ! grep -q CPUAndNeuralEngine "$DEST/AI Tests/whisper-test/BUILD-INFO.txt" 2>/dev/null; then
  mkdir -p "$HOME/.att"; nohup zsh "$DEST/Tools/att-whisper-kit.zsh" > "$HOME/.att/whisper-kit.log" 2>&1 &!
  print "Getting the new Whisper kit in the background (log: ~/.att/whisper-kit.log)."
fi
# Nov 30: fill the 3 empty Lightroom test RAWs (true 500-photo set) on this Mac and on plugged-in test drives
if [[ -f "$DEST/Tools/att-lr-fill.zsh" ]]; then
  for r in "$DEST/Lightroom Test/RAWs"(N/) /Volumes/*/"Adam Talks Tech Tests"/"Lightroom Test"/RAWs(N/); do
    zsh "$DEST/Tools/att-lr-fill.zsh" "$r" 2>/dev/null | grep -q "filled [1-9]" && print "Filled the empty Lightroom test photos in ${r:h:h:h:t}/.../RAWs (now 500)."
  done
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
[[ -f "$DEST/Tools/att-next.zsh" ]] && { print ""; zsh "$DEST/Tools/att-next.zsh" >/dev/null 2>&1 && print "Opened this Mac's RUN THIS NEXT list in TextEdit."; }
