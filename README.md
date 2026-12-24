# Quiet Chess

[Download the Android APK](https://github.com/Aresikuli/ChessApp/raw/refs/heads/downloads/quiet-chess-arm64.apk) · [Home screen preview](preview.png)

An offline Android chess trainer built with Flutter and Dart. The APK targets ARM64 phones running Android 7.0 (API 24) or later. No account, external service, network permission, cloud backup, advertising or analytics SDK is used. Uninstalling or clearing app data removes your practice history.

## Version 1.3.0 — Short opening courses and advanced combinations

Open **Study → Opening lessons**. Choose White or Black and expand a course. Study the sample line or start with a single decision. Three short exercises teach one decision each. The fourth exercise tests the whole three-move sequence against automatic replies. Continue lesson returns to the first decision whose most recent attempt was missing or incorrect. Other repertoire practice is under **Study → Openings**.

White courses cover the Italian, Ruy López, Scotch, London, Queen’s Gambit, English and Vienna. Black courses cover the Sicilian, Caro-Kann, French, Slav, King’s Indian, Nimzo-Indian, Scandinavian, Petroff and Pirc.

Open **Study → Advanced combinations → Generate 10**. Start practicing as soon as the first puzzle appears. Stop preserves completed puzzles. A new batch starts automatically when an attempt leaves at most two fresh combinations. Use the original workshop for four-piece mates in one or two.

The local generator places seven pieces, including two defenders, on a legal board with neither king in check. Stockfish searches for mate in three to five moves. It compares two candidates at each learner decision, discards detected ties, and replays the line to verify checkmate. A bounded search can miss alternate solutions. These are composed mating exercises with a very large finite position space. Generation time varies by device. A search limit can end a batch early.

Each combination uses a 47-bit position identifier and an 8, 11 or 14 byte solution blob. No FEN strings or analysis trees are stored for these puzzles. SQLite overhead and attempt history are additional. Used positions remain indexed for duplicate prevention. Only fresh and active review positions are decoded on startup.

## Version 1.2.0 — Offline game review

Open **Review** and paste a game into the text box. Choose **Save & review**. You can also reopen games you played against the bot. Try this short game first.

```pgn
[White "Student"]
[Black "Opponent"]
[Result "0-1"]

1. f3 e5 2. g4 Qh4# 0-1
```

- Import one standard chess game at a time using PGN, SAN or UCI coordinates. The parser reads the main line, skips comments, nested variations and numeric annotations, and supports custom FEN starts, castling and promotion. A standalone six-field FEN opens a position. Limits are 150,000 characters and 800 plies.
- **Scan game** analyzes both colors, saving results after each ply. Stop and resume with the same button. Quick searches use depth 11 or 200 ms per search. **Deep** uses depth 18 or 1.4 seconds. Scores are estimates from White’s perspective. Positive values favor White, negative values favor Black and M denotes forced mate.
- The graph shows the estimated score after each move, clipped at five pawns. Tap it or a turning point to inspect the position before that move. Loss thresholds are 40, 80 and 200 centipawns. Use the retry icon to add a position to your drills.
- **Analyze position** compares up to three candidates. Tap a line to preview it. Play your own moves on the board, enable **Bot replies** to spar with Stockfish, or use **Undo** and **Return to game**. Variations are temporary and do not change the original moves.
- Bookmark positions and save notes. The menu copies the current FEN, normalized main-line PGN or PGN annotated with your notes and engine findings to the system clipboard. Only copy material you want to share with your device clipboard.

## Version 1.1.0

- **Study → Puzzle workshop** builds four-piece positions locally, checking for a unique fastest mate in one or two with Stockfish MultiPV. The app verifies the final checkmate using the rules library. It starts a batch on first use and replenishes it after the latest four are attempted. Generate requests another batch of up to four.
- **Study → Board colors** saves your choice of Forest, Ocean, Orchid or Sunset.
- **Hint** highlights the piece to move and schedules a review. Promotion now displays all four pieces for either side.

## Practice

- **Train** opens on a playable recommendation. Tap a piece and a destination, or drag. The board faces the side to move at the start of the drill. A wrong answer or a solution reveal schedules a review in ten minutes. Retry freely within that attempt.
- **Due reviews** launches the earliest due position. Four successful scheduled recalls retire a card. Starting early through Study cannot advance its due date.
- **Quick bot game** starts as White against the solid 1200 setting. The sliders icon opens side, strength and style controls. Leave and resume a game or resign to analyze it. The analysis adds up to three critical positions to reviews automatically. Tap a turning point to practice it immediately. Older positions remain under Study.
- **Study** has five short lessons, adaptive skill practice and theme filters. A guided line is followed by practice and a separate mastery position. Opening lines teach specific repertoire choices. A legal deviation can be sound chess even when it misses the exercise.
- **Insights** compares the latest ten attempts with the previous ten and shows common errors from the most recent hundred. Tap an error theme to practice it.

## Architecture

| Location | Responsibility |
| --- | --- |
| `lib/domain/` | Chess rules through `chess` 0.8.1, FEN, SAN, UCI, Glicko-2, review scheduling and recommendations |
| `lib/data/` | Drift over background SQLite, plus a shared Flutter ChangeNotifier for loaded practice state |
| `lib/engine/` | Persistent Dart worker isolate, FFI, UCI handshake, MultiPV, bot policy and turning point analysis |
| `lib/ui/` | Board, tap and drag input, move animation, promotion, haptics, practice, bot play, modules and insights |
| `engine/` | Stockfish 17.1 source, two embedded NNUE networks, Android CMake build and C++ bridge |
| `assets/` | Read-only drills, piece images and notices |
| `android/` | Android embedding, API and ABI configuration, manifest and launcher resources |

### Learning loop

Each first attempt is a Glicko-2 rating period with a fixed opponent of the item's difficulty and 60 points of rating deviation. Each skill starts at 1200 with deviation 250 and volatility 0.06. The first example targets a 75% predicted solve probability. Subsequent choices prioritize due items, then lower ratings, higher uncertainty and proximity to 75% predicted success. Recently seen positions incur a repetition penalty. The model targets a productive range. Actual solve rates depend on the user and available positions.

The review scheduler uses SM-2 ease updates with a ten-minute lapse interval. Successful recalls use grades of four, with intervals of one day, six days, then the previous interval multiplied by ease. Failures use grade two, reset recall count and reduce ease to a minimum of 1.3.

Drift schema version 4 uses parameterized SQL with explicit migrations. The original five tables are `ratings` (skill, rating, deviation, volatility), `attempts` (drill, skill, theme, result, timestamp), `reviews` (drill, due time, successful recalls, days, ease), `games` (ID, replayable UCI moves and settings as JSON, PGN movetext), and `custom` (game-derived drill ID and JSON). Version 4 adds the combinations table and a lookup index for attempts. Version 3 adds the archive table for normalized game text, bookmarks, notes and cached engine analysis. Version 2 added preferences and puzzles. Each simple generated puzzle uses a single positive SQLite INTEGER PRIMARY KEY. Four squares, piece choices and side occupy 27 bits, followed by up to three 12-bit moves. The app reconstructs the FEN and labels when loading. SQLite page and record overhead and practice history are additional. Progress updates are transactional. Each game is saved after every move. End-of-game analysis and its review cards commit together.

### Data

The 1,218 exercises comprise 385 tactics, 82 openings, 301 middlegames, 228 endgames and 222 calculation positions. Each JSON object contains a stable `id`, `skill`, `theme`, integer `level`, starting `fen`, space-separated UCI `line`, `prompt` and coaching `note`. The line starts and ends with a learner move, alternating with automatic opponent replies. The trainer checks the intended continuation and accepts immediate alternative checkmates. It does not adjudicate every equivalent continuation.

1,115 positions are adapted from the [CC0 Lichess puzzle database](https://database.lichess.org/#puzzles). For `lc-XXXXX`, XXXXX is the original puzzle ID. The original opponent move is applied before saving the FEN. Items span 600–2199 and were sampled by theme and rating band, with popularity at least 92, at least 150 plays and rating deviation at most 92. The other 103 exercises include authored examples, opening sequences and historical combinations. Their levels are estimates.

### Native engine

A single worker owns a serialized UCI mailbox. The bridge accepts in-memory command batches without redirecting process stdio. Stockfish uses one search thread, a 16 MiB hash and embedded networks. The eight target Elo settings from 800 to 2200 vary depth, time, candidate count and probability of selecting a weaker move. Solid, tactical and endgame-focused styles bias choices toward development and safety, forcing moves and exchanges respectively. These are heuristic training settings without a measured Elo guarantee.

Post-game analysis compares the best continuation against a second search restricted to the played move from the same root. The threshold is 80 centipawns for mistakes and 200 for blunders. Mate scores take priority. Analysis is bounded to depth 11 or 220 ms per search and can miss deeper lines.

## Build and verification

The tested build toolchain uses Flutter 3.32.8, Dart 3.8.1, JDK 17, Android SDK 35, NDK 27.0.12077973, CMake 3.22.1 and Gradle 8.12. The initial developer setup needs access to dependency repositories. Both engine networks are already supplied and checked at build time.

```sh
flutter pub get
dart analyze
flutter test
flutter build apk --release --target-platform android-arm64
python3 tool/check_apk.py build/app/outputs/flutter-apk/app-release.apk
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

The local release build uses the Android debug signing key for sideloading. Use your own private signing configuration before distribution. Keep the same signing key for upgrades to preserve local data. No debug VM network permission is declared, so use the release build for on-device testing.

Drift host tests require a loadable SQLite shared library. The optional native integration test exercises the same C++ bridge through a local host toolchain. This builds a test library only. There is no desktop app.

```sh
cmake -S engine -B build/native-test -G Ninja
cmake --build build/native-test
TEST_STOCKFISH_LIB="$PWD/build/native-test/libtrainer.so" flutter test
```

Before distributing, verify the release manifest and signature with Android Build Tools. On an ARM64 phone in airplane mode, test the first drill, a timed review, process death and game resumption, Black-side play, promotion, resigning and turning-point practice. Check responsiveness and haptics on the target hardware.

## Licensing

Quiet Chess is distributed under GPLv3. See LICENSE and assets/notices.txt. Keep corresponding source and notices available with any redistribution of the APK.

- [Stockfish 17.1](https://github.com/official-stockfish/Stockfish/tree/sf_17.1), GPLv3. See engine/AUTHORS and engine/Copying.txt. The modified UCI files and bridge use in-memory batch input and output and wait for each search. CMake excludes the original command-line main.
- [Stockfish networks](https://github.com/official-stockfish/networks), nn-1c0000000000.nnue and nn-37f18f62d772.nnue. The filenames identify their SHA-256 prefixes.
- Cburnett chess pieces by Colin M. L. Burnett, GPL, packaged from chessground 8.0.0. Other dependency licenses are available via Insights.
