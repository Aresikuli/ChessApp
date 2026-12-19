import 'dart:io';
import 'package:chess/chess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quiet_chess/engine/stockfish.dart';
import 'package:quiet_chess/domain/position.dart';

void main() {
  test(
    'UCI parser keeps latest PV for each candidate and orders mate scores',
    () {
      final lines = parseUci(
        'info depth 1 multipv 1 score cp 20 pv e2e4\n'
        'info depth 2 multipv 1 score mate 2 pv d2d4 a7a6\n'
        'info depth 2 multipv 2 score mate -4 pv f2f3\nbestmove d2d4',
      );
      expect(lines.first.moves, ['d2d4', 'a7a6']);
      expect(lines.last.score, lessThan(-10000));
    },
  );
  final library = Platform.environment['TEST_STOCKFISH_LIB'];
  test(
    'native isolate, MultiPV, restricted search and post-game extraction',
    () async {
      final fish = Stockfish(library: library!);
      addTearDown(fish.dispose);
      final game = Chess();
      final lines = await fish.search(game.fen, count: 3, depth: 5);
      expect(lines, hasLength(3));
      for (final line in lines) {
        expect(game.legal(line.move), isNotNull);
      }
      expect(
        (await fish.search(game.fen, only: 'a2a3', depth: 5)).first.move,
        'a2a3',
      );
      final reply = await fish.reply(game, [], 1200, Style.solid);
      expect(game.legal(reply), isNotNull);
      final drills = await fish.analyze(
        42,
        ['f2f3', 'e7e5', 'g2g4', 'd8h4'],
        true,
        (_) {},
      );
      expect(drills.map((d) => d.id), contains('game-42-2'));
    },
    skip: library == null
        ? 'Set TEST_STOCKFISH_LIB to exercise the compiled bridge'
        : false,
  );
}
