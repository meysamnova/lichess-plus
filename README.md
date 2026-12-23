# Lichess Plus

**Play on Chess.com, analyse on Lichess — with one tap, on your phone.**

Lichess Plus is a fork of the [Lichess mobile app](https://github.com/lichess-org/mobile)
(Flutter) that adds a **Chess.com tab**. It lists your finished Chess.com games,
imports any of them to Lichess with one tap, and opens the imported game
directly in the **official Lichess app**, where you can request free server
computer analysis. No manual PGN copy-paste, no bouncing between the website
and the app.

> This is an unofficial fork. It is not affiliated with Lichess or Chess.com.

## Download

Get the latest APK from the
[Releases page](https://github.com/meysamnova/lichess-plus/releases)
(Android, arm64-v8a). Lichess Plus installs **alongside** the official Lichess
app (package `org.lichess.mobileV2.meysam`, label "Lichess Plus"), so you keep
both: Plus for importing, the official app for server analysis.

## How it works

1. Install Lichess Plus and sign in with your Lichess account (once, in the
   browser; sign-in returns directly to Lichess Plus).
2. Open the **Chess.com** tab — the first of six bottom tabs (Chess.com, Home,
   Puzzles, Learn, Watch, More; the original five are unchanged).
3. Set your Chess.com username (also available in
   **Settings → Chess.com username**; empty by default, so anyone can use the
   app with their own account).
4. Tap **Import & view** on any game. The game is imported to Lichess
   (`POST /api/import`) under your account and opened in the official Lichess
   app, oriented to the colour you played. Tap **Request computer analysis**
   there and the server analysis — evaluation graph, mistakes, blunders —
   starts.
5. Imported games are cached locally: the button becomes **Open in Lichess**
   and re-tapping opens the same imported game without importing it again.

The Chess.com tab lists finished standard games, newest first, with opponent,
rating, your colour, result, time class and date. Games are read through the
public Chess.com API; no Chess.com password is needed.

## Why the official app?

Requesting server computer analysis (`/game/<id>/request-analysis`) is only
available to the official Lichess client — a third-party OAuth client gets
`403: Missing scope`. So Lichess Plus does everything it is allowed to do
(list, import, cache) and hands the game to the official app for the one step
only it can perform. If you open an imported game inside Lichess Plus instead,
it opens on the server analysis tab and shows an
**Open in official Lichess app** button when no analysis is available yet.

## Notes and limitations

- Importing requires a Lichess account; the official Lichess app should be
  installed for the one-tap handoff (otherwise the game opens in the browser).
- Push notifications may not work in this fork (Firebase is registered for
  the official package name).
- lichess.org deep links still open the official app.
- Sign-in uses a public OAuth client (`lichess-plus`, PKCE, no scopes) — the
  app never sees your Lichess password.

## Building

Standard Lichess Mobile setup (see [docs](./docs/setting_dev_env.md) and
[AGENTS.md](./AGENTS.md)):

```bash
flutter pub get
dart run build_runner build
flutter build apk --release --target-platform android-arm64 \
  --dart-define=LICHESS_HOST=lichess.org
```

Release signing uses your own keystore via `android/key.properties`
(gitignored, not included in this repo).

## License

Same as upstream Lichess Mobile — see [LICENSE](./LICENSE). All credit for
the app itself goes to the Lichess team and contributors; this fork adds the
Chess.com tab (`lib/src/view/chesscom/`), the official-app handoff, tab
navigation, a username setting, and public-client sign-in.
