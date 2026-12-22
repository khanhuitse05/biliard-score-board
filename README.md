# Billiard Score Board

A Flutter app for tracking scores during billiard matches. Add players, update scores per round, and browse match history.

## Features

- **Live score board** — Main match view with player names and current scores. Tap a player's column or swipe up to add (+1), swipe down to subtract (-1), and long-press to edit or remove a player.
- **Add players** — Add or remove players. Each gets their own color. Players with points or charges check out instead of being removed.
- **Default names** — Tap the pencil after the suggested names to add, rename, reorder or delete them, and tick who joins every new game.
- **Rounds** — Scores are grouped by rounds. A round closes by itself 5 seconds after its scores add up to 0.
- **Round history** — View past round scores from the current match.
- **Match history** — Open the history screen to see all saved matches. Tap a match to load it and continue or review.
- **Leaderboard** — Open it from the history screen to compare players by points, money, win rate and time over all saved games. Races have their own table.
- **Options** — Add a player, start a new game, open the game details or history, or reset scores from the options menu.
- **Persistence** — Matches and scores are saved locally so you can resume later.

## Screenshots

### Main score board

Live match view with player columns and score controls.

![Main score board](resources/main.png)

### Add player

Sheet to add a new player.

![Add player](resources/add-player.png)

### Options

New game, details, reset and history.

![Options](resources/options.png)

### Match history

List of saved matches.

![Match history](resources/history.png)

### Round history

Round-by-round breakdown for the current match.

![Round history](resources/match-history.png)

## Getting Started

### Prerequisites

- [Flutter](https://docs.flutter.dev/get-started/install) (stable channel recommended)

### Run the app

```bash
flutter pub get
flutter run
```

Supports iOS, Android, macOS, and web.

### Web

Run locally in Chrome:

```bash
flutter run -d chrome
```

Build for GitHub Pages:

```bash
flutter build web --release --base-href /biliard-score-board/
```

### Deployment (GitHub Pages)

The repository includes an automated GitHub Actions workflow ([`.github/workflows/deploy.yml`](.github/workflows/deploy.yml)) that deploys the web app on every push to `main`.

To enable GitHub Pages:
1. Open the repository on GitHub and navigate to **Settings** > **Pages**.
2. Under **Build and deployment** -> **Source**, select **GitHub Actions**.
3. Push to `main` (or run the workflow manually via the **Actions** tab) to deploy to `https://khanhuitse05.github.io/biliard-score-board/`.

### Project structure

- `lib/` — App code (screens, widgets, cubit, models)
- `resources/` — Screenshots and assets for documentation
- `assets/fonts/` — Bundled offline fonts (Audiowide)

## Tech

- **Flutter** with Dart
- **flutter_bloc** for state (MatchBoardCubit)
- **intl** for date formatting
- Local persistence for matches and history

---

For Flutter docs and samples, see the [official documentation](https://docs.flutter.dev/).
