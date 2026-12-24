import 'dart:io';
import 'dart:convert';
import 'package:drift/native.dart';
import 'package:quiet_chess/data/store.dart';
import 'package:quiet_chess/domain/training.dart';
import 'dart:math';
import 'package:chess/chess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quiet_chess/domain/advanced.dart';
import 'package:quiet_chess/domain/position.dart';
import 'package:quiet_chess/engine/stockfish.dart';

void main() {
  test('each opening course teaches its three recall moves in sequence', () {
    final items =
        (jsonDecode(File('assets/drills.json').readAsStringSync()) as List)
            .map((e) => Drill.fromJson(e))
            .where((d) => d.id.startsWith('course-'))
            .toList();
    expect(items, hasLength(64));
    for (int i = 0; i < items.length; i += 4) {
      final recall = items[i + 3];
      final game = Chess.fromFEN(recall.fen);
      for (int j = 0; j < 5; j++) {
        if (j.isEven) {
          final step = items[i + j ~/ 2];
          expect(step.theme, recall.theme);
          expect(step.fen.split(' ').take(3), game.fen.split(' ').take(3));
          expect(step.line.single, recall.line[j]);
        }
        game.play(recall.line[j]);
      }
    }
  });
  final path = Platform.environment['TEST_STOCKFISH_LIB'];
  test(
    'compose ten different longer mates and replay the compact solutions',
    () async {
      final engine = Stockfish(library: path!);
      addTearDown(engine.dispose);
      final rng = Random(81);
      final seen = <int>{};
      final store = Store(NativeDatabase.memory());
      addTearDown(store.close);
      for (int i = 0; i < 10; i++) {
        final puzzle = await findCombination(engine, rng, seen, () => false);
        expect(puzzle, isNotNull);
        await store.insertCombination(puzzle!);
        final drill = puzzle.drill;
        expect(drill.line.length, anyOf(5, 7, 9));
        final board = Chess.fromFEN(drill.fen);
        for (final move in drill.line) {
          board.play(move);
        }
        expect(board.in_checkmate, isTrue);
      }
      expect(seen, hasLength(10));
      final rows = await store.combinations();
      expect(rows, hasLength(10));
      for (final r in rows) {
        expect(r.bytes.length, lessThanOrEqualTo(14));
      }
      await store.record(rows.first.drill, true, DateTime.now());
      await store.record(rows.last.drill, false, DateTime.now());
      expect(await store.combinations(), hasLength(9));
      expect(await store.keys(), seen);
    },
    skip: path == null,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
