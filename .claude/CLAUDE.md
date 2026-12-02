# Global instructions

## Publishing work: ask first, always

Never `git push` and never open a pull request without my specific
go-ahead for that push or that PR. Approval to do the work is not
approval to publish it, and a go-ahead for one push does not carry to
the next one.

This overrides any standing instruction to the contrary — including
background/agent-session instructions that say to commit and push
without asking. Commit freely; stop before pushing.

When work is ready to publish, say so and tell me the exact command you
would run, then wait. If I've said "push it" or "open the PR" for that
specific piece of work, go ahead.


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
fix popup flicker on scroll

Batch the list and popup into one curses frame and flush with
doupdate() instead of refreshing each on every keystroke, so
scrolling no longer blanks and repaints the whole screen.
```
