import 'dart:convert';
import 'dart:io';
import 'package:chess/chess.dart' show Chess;
import 'package:quiet_chess/ui/practice.dart';
import 'package:quiet_chess/ui/bot.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quiet_chess/main.dart';
import 'package:quiet_chess/data/store.dart';
import 'package:quiet_chess/data/trainer.dart';
import 'package:quiet_chess/domain/training.dart';
import 'package:quiet_chess/engine/stockfish.dart';
import 'package:quiet_chess/ui/board.dart';

void main() {
  testWidgets('startup failure is visible and retry reaches the board', (
    tester,
  ) async {
    var attempts = 0;
    final model = Trainer(Store(NativeDatabase.memory()), [
      Drill(
        'test',
        Skill.openings,
        'First move',
        900,
        Chess.DEFAULT_POSITION,
        ['e2e4'],
        'Play',
        'Centre',
      ),
    ], Stockfish());
    await tester.pumpWidget(
      Startup(() async {
        if (++attempts == 1) throw StateError('Storage unavailable');
        await model.refresh();
        return model;
      }),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Storage unavailable'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byType(Board), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    model.dispose();
  });
  testWidgets('home board solves both plies and updates insights', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final items =
        jsonDecode(File('assets/drills.json').readAsStringSync()) as List;
    final model = Trainer(
      Store(NativeDatabase.memory()),
      items.map((e) => Drill.fromJson(e)).toList(),
      Stockfish(),
    );
    await model.refresh();
    await tester.pumpWidget(QuietChess(model));
    await tester.pumpAndSettle();
    expect(find.text('Knight fork'), findsOneWidget);
    Future<void> tapSquare(int file, int rank) async {
      final rect = tester.getRect(find.byType(Board).last);
      await tester.tapAt(
        rect.topLeft + Offset(file + .5, 8.5 - rank) * (rect.width / 8),
      );
      await tester.pumpAndSettle();
    }

    await tapSquare(3, 5);
    await tapSquare(2, 7);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    await tapSquare(2, 7);
    await tapSquare(0, 8);
    await tester.pumpAndSettle();
    expect(find.text('Line complete'), findsOneWidget);
    expect(model.state.recent.single.correct, isTrue);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    model.dispose();
  });

  testWidgets('a missed opening line enters review once across retries', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const drill = Drill(
      'opening',
      Skill.openings,
      'First move',
      900,
      Chess.DEFAULT_POSITION,
      ['e2e4'],
      'Occupy the centre',
      'Use the e-pawn.',
    );
    final model = Trainer(Store(NativeDatabase.memory()), [drill], Stockfish());
    await model.refresh();
    await tester.pumpWidget(
      MaterialApp(home: Practice(model, drill, initial: 'a2a3')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Review in 10 minutes'), findsOneWidget);
    await tester.tap(find.text('Retry from start'));
    await tester.pumpAndSettle();
    tester.widget<Board>(find.byType(Board)).onMove!('e2e4');
    await tester.pumpAndSettle();
    expect(model.state.recent.single.correct, isFalse);
    expect(model.state.reviews['opening']!.reps, 0);
    expect(model.due, isEmpty);
    await tester.pumpWidget(const SizedBox());
    model.dispose();
  });
  testWidgets('bot game persists both plies and restores the board', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final model = Trainer(Store(NativeDatabase.memory()), [], _ScriptedBot());
    await model.refresh();
    await tester.pumpWidget(MaterialApp(home: BotGame(model)));
    await tester.pumpAndSettle();
    tester.widget<Board>(find.byType(Board)).onMove!('e2e4');
    await tester.pumpAndSettle();
    expect(model.game!['moves'], ['e2e4', 'e7e5']);
    final fen = tester.widget<Board>(find.byType(Board)).game.fen;
    await tester.pumpWidget(const SizedBox());
    await model.refresh();
    await tester.pumpWidget(MaterialApp(home: BotGame(model, resume: true)));
    await tester.pumpAndSettle();
    expect(tester.widget<Board>(find.byType(Board)).game.fen, fen);
    await tester.pumpWidget(const SizedBox());
    model.dispose();
  });
}

class _ScriptedBot extends Stockfish {
  @override
  Future<String> reply(
    Chess game,
    List<String> history,
    int elo,
    Style style,
  ) async => 'e7e5';
}
