# Folded Fighters

Folded Fighters was called Reflex Fighters until 25 December 2026. The repository and the web address were renamed to
folded-fighters later; the Dart package (`reflex_fighters`) and the browser's saved data (`rf_...`) keep the old name,
so high scores and settings stay.

A quick two-player fighting minigame for event booths, built with Flutter and
[Flame](https://flame-engine.org) for the Cloud9 × JetBrains "Sky's the Limit"
hackathon. (Working title.)

## Play

- **Prod:** https://sina2748.github.io/folded-fighters/
- **QA (test build):** https://sina2748.github.io/folded-fighters/qa/

## Environments

| Env  | Where it runs              | How it updates                      |
|------|----------------------------|-------------------------------------|
| dev  | your computer              | `flutter run -d chrome`             |
| qa   | `/qa/` on GitHub Pages     | push to the `develop` branch        |
| prod | root of GitHub Pages       | merge `develop` into `main`         |

The environment name is set at build time with `--dart-define=ENV=...` and is
shown in the corner of dev and QA builds.

## Releasing a new version

1. Finish and test the tasks on `develop` (they show up on the QA link).
2. Bump the version in `lib/game/version.dart` and `pubspec.yaml`, and move the
   "Unreleased" notes in `CHANGELOG.md` under the new version number.
3. Open a pull request from `develop` to `main` with the changes and screenshots.
4. Merge it, then tag the merge commit (for example `v0.3.0`) and create a
   GitHub Release with the same notes.

## Booth setup

To show the "King of the Booth" leaderboard on a second screen, open the
game's address with `?board` at the end (for example
`https://sina2748.github.io/folded-fighters/?board`) in a second browser
window on the same computer and move it to the other monitor. It shows only
the board, updates by itself and shows what is being played.

Staff options: click the small STAFF button on the main menu (mouse only). It
opens the leaderboard window, hides menu lines, makes fights simple for new
players, turns 1 PLAYER's 30 second WARM-UP on or off (on by default; from the
next run), and clears the scores. The choices are kept in that browser.

## Run locally

```sh
flutter pub get
flutter run -d chrome
flutter test
```

## License

MIT, see [LICENSE](LICENSE).

## Credits

- Font: [Fredoka](https://github.com/google/fonts/tree/main/ofl/fredoka) by the Fredoka Project Authors, SIL Open Font License 1.1 ([assets/fonts/OFL.txt](assets/fonts/OFL.txt)).
