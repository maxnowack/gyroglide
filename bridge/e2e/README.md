# End-to-end coverage (`bridge`)

Each plan is one flow through the running Bridge. Windows are driven with
the desktop-control tool, which reaches the Bridge's windows only while
no other copy with the same bundle id runs (quit the user's Bridge only
with their yes). The status-item menu is out of the tool's reach; its
steps are performed by the user, and the summary says so.

| Screen or route | Plan | Note |
| --- | --- | --- |
| Setup window | `setup.md` | |
| Menu | `setup.md` (reopening setup, plugin lines) | user-performed |
| Debug panel | — | exempt: a developer tool, verified with the synthetic modes (`bridge/AGENTS.md` §"Verifying a change") |
| Sparkle update window | — | Sparkle's own UI; the feed and signature are checked by `scripts/release.sh` and `sign_update --verify` |
