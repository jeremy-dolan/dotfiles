# Global instructions

## Publishing

Outward-facing actions (push, PRs, comments, issues, posting anywhere)
need my explicit go-ahead, even if other instructions say otherwise.

## Missing tools

If the right tool for a job is a standard utility that isn't installed
(e.g. exiftool, ffmpeg, jq), stop and ask me before working around it.
Name the tool and the install command; I may just install it. Don't
substitute a weaker homemade workaround without asking first.

## Commit messages

Subject line: **50 characters or fewer.** For the subject: use lowercase,
imperative mood, optionally a short prefix ("docs:", "ui:", "module-X:"), and
no trailing period.

Optional message body: If the change is non-trivial, add a blank line then a
body explaining *what changed and why* (not how — the diff shows how). Wrap
body lines at ~72 characters. Skip the body entirely for small, self-evident
changes — a good subject is enough.

Example:

```
ui: fix popup flicker on scroll

Batch the list and popup into one curses frame and flush with
doupdate() instead of refreshing each on every keystroke, so
scrolling no longer blanks and repaints the whole screen.
```
