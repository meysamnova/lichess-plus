# Lichess Plus

A fork of the [Lichess mobile app](https://github.com/lichess-org/mobile)
(Flutter) that adds one thing the official app doesn't have: **your Chess.com
games, analysable in Lichess with a single tap.**

## What it adds

- A **Chess.com tab** as the first of six bottom tabs (Chess.com, Home,
  Puzzles, Learn, Watch, More — the original five are unchanged).
- The tab lists the finished standard games of a Chess.com account, newest
  first, with opponent, rating, your colour, result, time class and date.
  The username is configurable in **Settings → Chess.com username** (empty by
  default), so anyone can use the app with their own account.
- One **Analyze** button per game. Tapping it:
  1. imports the game's PGN to Lichess (`POST /api/import`) using your
     logged-in Lichess account,
  2. requests server computer analysis
     (`POST /game/<id>/request-analysis`) — the same as ticking
     "Request a computer analysis" on lichess.org/paste,
  3. opens the in-app analysis screen, oriented to the colour you played.
- Imported games are cached locally, so re-tapping a game opens its analysis
  instead of importing it again (button changes to **View analysis**).

No manual PGN copy-paste, no uploading on the website, no bouncing between
the site and the app.

## Usage

1. Install the APK (it installs alongside the official Lichess app; package
   `org.lichess.mobileV2.meysam`, label "Lichess Plus").
2. Sign in to your Lichess account inside the app (once). Browser sign-in
   works; when Android asks which app to open after login, choose
   **Lichess Plus**. If it opens the official app instead, clear the official
   app's defaults (Android Settings → Apps → Lichess → Open by default →
   Clear defaults) and retry. Sign-in with an email code also works and never
   leaves the app.
3. Open the **Chess.com** tab and set your Chess.com username.
4. Tap **Analyze** on any game.

## Notes and limitations

- Server analysis requires a Lichess account and counts against Lichess's
  daily analysis limits.
- Push notifications may not work in this fork (Firebase is registered for
  the official package name).
- lichess.org deep links still open the official app.
- This is an unofficial fork, not affiliated with Lichess or Chess.com.
  Chess.com games are read through the public Chess.com API.

## Building

Standard Lichess Mobile setup (see [docs](./docs/setting_dev_env.md) and
[AGENTS.md](./AGENTS.md)):

```bash
flutter pub get
dart run build_runner build
flutter build apk --release --dart-define=LICHESS_HOST=lichess.org
```

Release signing uses your own keystore via `android/key.properties`
(gitignored, not included in this repo).

## License

Same as upstream Lichess Mobile — see [LICENSE](./LICENSE). All credit for
the app itself goes to the Lichess team and contributors; this fork only adds
the Chess.com tab and related wiring
(`lib/src/view/chesscom/`, tab navigation, a username setting, and sign-in
guidance).
