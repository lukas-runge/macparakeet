# Personal fork

This branch follows [moona3k/macparakeet](https://github.com/moona3k/macparakeet) and adds a few changes for personal use. It is not an official release. `main` mirrors upstream.

## Changes

- Raycast's Hyper Key no longer triggers or blocks dictation ([#1360](https://github.com/moona3k/macparakeet/issues/1360)).
- Tests no longer touch real app data ([#1372](https://github.com/moona3k/macparakeet/issues/1372)).
- Parakeet Ultra is available as a model ([#1345](https://github.com/moona3k/macparakeet/issues/1345)).
- Fluid Speech Pro is available as a model (needs macOS 15).
- Parakeet writes "C++" and "Disney+" instead of `C<unk>` and `Disney<unk>`.
- Official updates are turned off because they would replace these changes.

## Update from upstream

```bash
git fetch origin
git rebase origin/main
```

## Build

```bash
VERSION=0.8.11 REQUIRE_MEETING_ECHO_ASSETS=1 scripts/dist/build_app_bundle.sh
SIGN_IDENTITY="<your identity>" SKIP_NOTARIZE=1 CREATE_DMG=0 scripts/dist/sign_notarize.sh
```

Sign every build with the same identity, or macOS drops the Input Monitoring permission. `sign_notarize.sh` ends with a team ID error for any identity other than upstream's. Check the result with `codesign --verify --deep --strict dist/MacParakeet.app`.

The license is unchanged, GPL-3.0.
