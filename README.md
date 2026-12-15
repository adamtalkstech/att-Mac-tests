# Adam Talks Tech - Mac test scripts

**These scripts are for Adam Talks Tech's own Mac testing only.** They're public so the test Macs
(including review loaners) can pull the latest version with one command and no sign-in. They're
not a product or a general-purpose benchmark tool, and there's no support, issue tracking or
pull requests. If you run them yourself, you're on your own.

Heads-up if you do look at them: the scripts quit other open apps before a test, ask for your
Mac password for some steps (power readings, clearing the file cache), and expect a test folder
and files that only exist on the Adam Talks Tech test drives.

Results and methods are published on [Adam Talks Tech](https://adamtalks.tech)
(see [How I Test Macs](https://adamtalks.tech/how-i-test-macs/)).

## What's here and what isn't

- **Here:** the test scripts (zsh) and the step-by-step run order.
- **Not here:** test footage, AI models, games, installers, results and license keys. Those live on
  the test drives only.

## Update a test Mac to the latest scripts

The test folder has to be in `~/Downloads` already (dragged from a test drive). Then:

```
curl -fsSL https://raw.githubusercontent.com/adamtalkstech/att-Mac-tests/main/att-update.zsh | zsh
```

It only replaces scripts and instructions. Results, models, games and apps aren't touched.

Start with `Adam Talks Tech Tests/00 START HERE - Run Order.txt`.

## Where results, retests and blockers live

- **Read first: Mac Test Facts & Corrections** (Adam's Notion, next to the Mac Testing SOP): which
  Macs are Adam's and which are loaners, return dates, sheet rows, and every fact Adam has corrected,
  in his words. Check it before saying which Mac a number came from; log each new correction there.
- **Videos and scripts:** every upcoming video and its script lives on its card in Adam's Notion video pipeline. In Adam's words (Dec 4 2026): "The video pipeline is the place where i keep all the upcoming videos/scripts. Other pages are just for helping me prepare for all those videos." Extra organizing goes on Notion pages of the current shots needed.
- **Results:** test cards upload to Adam Talks Tech's own results sheet (Raw Results tab, then into
  each Mac's row) and Drive. They aren't stored in this repo.
- **Retests:** the results sheet is the list. A blank cell or one marked NOT CLEAN / RERUN /
  NOT VALID / PROVISIONAL puts that test back on the Mac's `00 RUN THIS NEXT (this Mac).txt`.
- **Blockers:** Video Blockers in Adam's Notion is the one live list. What each Mac still needs comes from the sheet through Run This Next. (Tests Left is archived, history only.)
- **New test ideas:** `Adam Talks Tech Tests/Experiments/` until they're proven.

Full map: `Adam Talks Tech Tests/_Read Me First/WHERE THINGS LIVE.txt`. Both are copies of Adam's
Mac Testing SOP in Notion, which is the reference when they differ.

---
© 2026 Adam Talks Tech. All rights reserved. Shared for Adam Talks Tech test Macs only.
