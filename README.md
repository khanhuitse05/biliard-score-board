# Đánh Đền – Billiard Score Board

A Flutter app that keeps score at the billiard table. Play **Đánh Đền** with a group, where every point won is a point somebody else lost, or a **Race** between two players to a set number of racks.

**[Try it in your browser](https://score.khanhto.dev/)**

## Screenshots

| Đánh Đền | Race |
| :---: | :---: |
| ![Đánh Đền board with four players and a balanced round](resources/danh-den-board.png) | ![Race board with two players, a clock and the racks won so far](resources/race-board.png) |

## Getting started

You need [Flutter](https://docs.flutter.dev/get-started/install) on the stable channel, with Dart 3.10.1 or later.

```bash
flutter pub get
flutter run
```

The app runs on iOS, Android, macOS and the web. To run it in Chrome:

```bash
flutter run -d chrome
```

Before pushing, check the code and run the tests:

```bash
flutter analyze
flutter test
```

## Deploying the web app

Pushing to `main` deploys to GitHub Pages through GitHub Actions. While Actions
is disabled for this repository, build on your machine and push the result to
the `gh-pages` branch instead:

```bash
scripts/deploy_web.sh
```

For this, set **Settings → Pages → Source** to **Deploy from a branch**, with
`gh-pages` and `/ (root)`. GitHub still publishes a branch through an Actions
run, so the site may not update until Actions is enabled again.

## Project structure

| Path | Contents |
| --- | --- |
| `lib/cubit/` | App state, and saving and loading games |
| `lib/models/` | Games, players, rounds, bills and the leaderboard |
| `lib/screens/` | Score board, game details, history, leaderboard and default names |
| `lib/widgets/` | Race board, sheets, dialogs and the score chart |
| `test/` | Unit and widget tests |
| `fastlane/`, `store/` | App Store and Google Play release scripts and listing |
| `resources/` | Images for this README |

Built with [flutter_bloc](https://pub.dev/packages/flutter_bloc) for state and [shared_preferences](https://pub.dev/packages/shared_preferences) for storage.
