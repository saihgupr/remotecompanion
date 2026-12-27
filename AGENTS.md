# Working on RemoteCompanion

Rules for anyone changing this repository, by hand or with a coding agent.

## With every change

- **Changelog**: add an entry to `CHANGELOG.md` under `[Unreleased]`, in Added, Changed or Fixed.
- **What's New**: decide whether the change belongs in What's New, and say so in the pull request.

## When a change belongs in What's New

Add it when someone using the app would notice it and want to know: a new trigger, action, screen,
setting or gesture. Leave out fixes, small polish, internal changes, and anything only for developers.

## How to add it

The text lives in `RemoteCompanion/RCWhatsNew.m`.

- `RCWhatsNewReleases` has one entry per version (`major.minor`). Use the version the change ships in.
  Check the release tags as well as the branches: a change merged to an older line may already have
  shipped, and then it belongs to that version only.
- `features` holds the card's rows. Keep to about five, most useful first.
- `triggers` and `actions` mark what is new in New Trigger and Select Action: a built-in trigger by
  its key, any other kind by its menu title, and an action by its command.
- List the version in `RCVersionHistory` too, so it shows in Settings > Version History.

Titles are a few words. The text is one short, plain sentence that says what the feature does.

## When the version number changes

What's New is found by the version in `Tweak/control`. A version without an entry has no card and no
What's New row in Settings, so add its entry in the same change that raises `major.minor`.
