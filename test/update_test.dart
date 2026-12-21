import 'dart:io';
import 'package:chess/chess.dart' show Chess;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quiet_chess/ui/board.dart';
import 'package:quiet_chess/domain/position.dart';
import 'package:quiet_chess/domain/generator.dart';
import 'package:quiet_chess/data/store.dart';
import 'package:quiet_chess/data/trainer.dart';
import 'package:quiet_chess/engine/stockfish.dart';

void main() {
  test('upgrade a v1 database without losing the saved game', () async {
    final folder = Directory.systemTemp.createTempSync();
    final file = File('${folder.path}/upgrade.db');
    final old = Store(NativeDatabase(file));
    await old.saveGame({
      'id': 7,
      'moves': ['e2e4'],
    }, '1. e4');
    // Simulate the original schema on this disposable database.
    await old.customStatement('DROP TABLE puzzles');
    await old.customStatement('DROP TABLE preferences');
    await old.customStatement('PRAGMA user_version=1');
    await old.close();
    final updated = Store(NativeDatabase(file));
    expect((await updated.lastGame())!['moves'], ['e2e4']);
    expect(await updated.palette(), 0);
    expect(await updated.puzzles(), isEmpty);
    await updated.close();
    await folder.delete(recursive: true);
  });
  testWidgets('choose all promotions on both orientations', (t) async {
    for (final black in [false, true]) {
      for (final entry in {
        'q': 'Queen',
        'r': 'Rook',
        'b': 'Bishop',
        'n': 'Knight',
      }.entries) {
        final game = Chess.fromFEN(
          black
              ? '7k/8/8/8/8/8/1p6/7K b - - 0 1'
              : '7k/1P6/8/8/8/8/8/7K w - - 0 1',
        );
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox.square(
                  dimension: 320,
                  child: Board(game, flipped: black, onMove: game.play),
                ),
              ),
            ),
          ),
        );
        final pos = t.getTopLeft(find.byType(Board));
        for (final y in [60.0, 20.0]) {
          await t.tapAt(pos + Offset(black ? 260 : 60, y));
          await t.pumpAndSettle();
        }
        expect(find.byType(SimpleDialogOption), findsNWidgets(4));
        await t.tap(find.text(entry.value));
        await t.pumpAndSettle();
        expect(game.get(black ? 'b1' : 'b8')?.type.name, entry.key);
      }
    }
  });
  final lib = Platform.environment['TEST_STOCKFISH_LIB'];
  test(
    'generate unique mates, round trip through SQLite and replay',
    () async {
      final dir = Directory.systemTemp.createTempSync();
      final file = File('${dir.path}/test.db');
      final model = Trainer(
        Store(NativeDatabase(file)),
        [],
        Stockfish(library: lib!),
      );
      await model.refresh();
      await model.generate();
      expect(model.error, isNull);
      final codes = await model.store.puzzles();
      expect(codes, isNotEmpty);
      await model.store.setPalette(3);
      await model.store.close();
      model.engine.dispose();
      final db = Store(NativeDatabase(file));
      expect(await db.palette(), 3);
      expect(await db.puzzles(), codes);
      for (final code in codes) {
        final d = unpackPuzzle(code);
        final game = Chess.fromFEN(d.fen);
        for (final m in d.line) {
          game.play(m);
        }
        expect(game.in_checkmate, isTrue);
      }
      await db.close();
      await dir.delete(recursive: true);
    },
    skip: lib == null,
  );
}
