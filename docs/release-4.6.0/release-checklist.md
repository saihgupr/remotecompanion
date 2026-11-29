# RemoteCompanion 4.6.0 release, Saturday 28 Nov 2026

Repo: `/Users/chrislapointe/Projects/CurrentProjects/RemoteCompanion` (branch `main` after the merge)
Source branch: `alpha-4.6` (worktree `/Users/chrislapointe/Projects/CurrentProjects/RemoteCompanion-4.6`)
Public latest right now: v4.5.0 (GitHub release, Sileo repo, Havoc), published 22 Nov 2026.

Plan changed on the day: GitHub, Havoc and the website go out today. The Sileo/Zebra repo index (docs/Packages) is held until Sunday morning, so source users keep getting 4.5.0 until then.

## Done in prep (Tue 24 Nov)

- [x] Changelog `[Unreleased]` renamed to `[4.6.0]`, dated 2026-11-28
- [x] README What's New block replaced with the 4.6.0 block
- [x] `docs/index.html`: badge and Latest Version say 4.6.0, What's New section rewritten for 4.6, 4.5 and 4.4 moved into Version History
- [x] `docs/depiction.json`: new Version 4.6.0 changelog block above 4.5.0
- [x] `docs/release-4.6.0/`: GitHub notes, README block, Reddit post, this checklist

## Done today

- [x] Merged `alpha-4.6` into `main`. Kept main's `docs/Packages`, `docs/Packages.*` and `docs/Release` (still 4.5.0), main's image paths, and main's `Depends` line, plus the alpha `Suggests: com.opa334.ccsupport`.
- [x] `Tweak/control` at 4.6.0 with `Depends: mobilesubstrate, openssh-client, sshpass`
- [x] Rootless and rootful debs built as two separate commands
- [x] Python checks pass: 10 rc-mcp checks, addon-builtins `--check`, addon-lint on the three examples
- [ ] Commit and push `main`
- [ ] `git tag v4.6.0 && git push origin v4.6.0`
- [ ] `gh release create v4.6.0 --title "v4.6.0" --notes-file docs/release-4.6.0/github-release-notes.md`
- [ ] `gh release upload v4.6.0` with both debs
- [ ] Havoc package updated to 4.6.0 with the arm64 deb and the changelog
- [ ] Verify: release shows both assets, site says v4.6.0 Latest, Sileo still offers 4.5.0

## Sunday morning, before the repo goes live

1. Copy both debs into the repo:
   `cp Tweak/packages/com.saihgupr.remotecompanion_4.6.0_iphoneos-arm.deb docs/`
   `cp Tweak/packages/com.saihgupr.remotecompanion_4.6.0_iphoneos-arm64.deb docs/`
2. `./repo_utils/update_repo.sh`
   Verify `grep -c "^Version: 4.6.0" docs/Packages` returns 2.
3. Update the two direct `.deb` links in `docs/index.html` from 4.5.0 to 4.6.0.
4. Commit as `Build the 4.6 release packages`, push `main`.
5. Verify:
   - `curl -s https://saihgupr.github.io/remotecompanion/Packages | grep -c "Version: 4.6.0"` returns 2
   - Sileo and Zebra show 4.6.0 as the update
   - the depiction shows the 4.6.0 changelog
6. Post to r/jailbreak with title option 1 and flair `Update`.

## After 4.6 is public

4.7's changelog currently still lists the 4.6 features, because the 4.6 Unreleased section was folded into the 4.7.0 section. Trim 4.7.0 to its own items (Tweaks, swipe zones, Swipe Triggers settings, Developer Mode, Watch actions and triggers, Control Center and Notification Center conditions, Open Notification Center, AssistiveTouch, Dance Party, flashlight levels, plus its own changed and fixed lists) before 4.7 is prepped.

## Known gaps

- No 4.6 screenshots. `docs/images/4.7.0/reddit-04-timer-editor.png` and `reddit-05-screen-text.png` show 4.6 features if a gallery is wanted later.
