import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quiet_chess/domain/review.dart';
import 'package:quiet_chess/data/store.dart';
import 'package:quiet_chess/data/trainer.dart';
import 'package:quiet_chess/engine/stockfish.dart';
import 'package:quiet_chess/ui/review.dart';
import 'package:quiet_chess/ui/board.dart';

void main() {
  test('mainline PGN with tags, nested variations, comments and castling', () {
    final g = parseGame(r'''[White "Alice"]
[Black "Bob"]

1.e4 {centre} e5 2.Nf3 $1 (2. d4 exd4 (2...Nf6)) Nc6
3. Bb5 a6 ; main line
4.Ba4 Nf6 5.0-0! Be7 1/2-1/2''');
    expect(g.title, 'Alice vs Bob');
    expect(g.moves[8], 'e1g1');
    expect(parseGame(g.pgn).moves, g.moves);
    expect(parseGame(g.annotated({'note1': 'Test'})).moves, g.moves);
  });
  test('coordinates, black-to-move FEN, underpromotion and errors', () {
    expect(parseGame('e2e4 e7e5').moves, parseGame('1. e4 e5').moves);
    const fen = '7k/8/8/8/8/8/1p6/7K b - - 0 1';
    expect(parseGame(fen).positions.single, fen);
    expect(parseGame('[FEN "$fen"] 1... b1=R+').moves, ['b2b1r']);
    for (final text in [
      '',
      '1. e4 e5 e5',
      '1. e4 (d4',
      '8/8/8/8/8/8/8/8 w - - 0 1',
      'e4 * d4',
    ]) {
      expect(() => parseGame(text), throwsFormatException);
    }
  });
  test('migration preserves active game independently of imports', () async {
    final dir = Directory.systemTemp.createTempSync();
    final file = File('${dir.path}/old.db');
    final old = Store(NativeDatabase(file));
    await old.saveGame({'id': 1}, '1. e4');
    await old.customStatement('DROP TABLE archive');
    await old.customStatement('PRAGMA user_version=2');
    await old.close();
    final db = Store(NativeDatabase(file));
    await db.saveReview(2, '1. d4', {'note0': 'Plan'});
    expect((await db.lastGame())!['id'], 1);
    expect((await db.archive()).first['data']['note0'], 'Plan');
    expect(await db.archive(), hasLength(2));
    await db.close();
    await dir.delete(recursive: true);
  });
  final lib = Platform.environment['TEST_STOCKFISH_LIB'];
  test('engine identifies losing move and exports annotated PGN', () async {
    final fish = Stockfish(library: lib!);
    addTearDown(fish.dispose);
    final g = parseGame('1.f3 e5 2.g4 Qh4#');
    final report = await inspectMove(fish, g.positions[2], g.moves[2], false);
    expect(grade(report['loss']), 'Blunder');
    expect(parseGame(g.annotated({'2': report})).moves, g.moves);
  }, skip: lib == null);
  testWidgets('cached analysis renders a turning point and saves a bookmark', (
    t,
  ) async {
    t.view.physicalSize = const Size(375, 850);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final model = Trainer(Store(NativeDatabase.memory()), [], Stockfish());
    await model.refresh();
    final g = parseGame('1. f3 e5 2. g4 Qh4#');
    final data = <String, dynamic>{
      '0': {
        'deep': false,
        'eval': 40,
        'loss': 88,
        'played': -48,
        'lines': [
          [40, 'e2e4', 'e7e5'],
        ],
      },
    };
    await t.pumpWidget(MaterialApp(home: Analysis(model, g, 5, data)));
    await t.pumpAndSettle();
    expect(find.text('TURNING POINTS'), findsOneWidget);
    expect(find.byTooltip('Retry this position'), findsOneWidget);
    await t.tap(find.byTooltip('Bookmark position'));
    await t.pumpAndSettle();
    expect((await model.store.archive()).single['data']['pin0'], true);
    await t.pumpWidget(const SizedBox());
    model.dispose();
  });
  testWidgets('replay, explore and return to the original position', (t) async {
    t.view.physicalSize = const Size(390, 840);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final model = Trainer(Store(NativeDatabase.memory()), [], Stockfish());
    await model.refresh();
    final g = parseGame('e4 e5 Nf3');
    await t.pumpWidget(MaterialApp(home: Analysis(model, g, 2, {})));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Next'));
    await t.pumpAndSettle();
    Board board() => t.widget<Board>(find.byType(Board));
    expect(board().game.fen, g.positions[1]);
    board().onMove!('c7c5');
    await t.pumpAndSettle();
    expect(board().game.fen, isNot(g.positions[2]));
    await t.tap(find.text('Return to game'));
    await t.pumpAndSettle();
    expect(board().game.fen, g.positions[1]);
    await t.pumpWidget(const SizedBox());
    model.dispose();
  });
}
