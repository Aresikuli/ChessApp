import 'dart:convert';
import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quiet_chess/data/store.dart';
import 'package:quiet_chess/data/trainer.dart';
import 'package:quiet_chess/domain/training.dart';
import 'package:quiet_chess/engine/stockfish.dart';
import 'package:quiet_chess/ui/courses.dart';
import 'package:quiet_chess/ui/board.dart';

void main() {
  testWidgets('a learner can resume an opening and switch to Black', (t) async {
    t.view.physicalSize = const Size(375, 812);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final data =
        jsonDecode(File('assets/drills.json').readAsStringSync()) as List;
    final model = Trainer(
      Store(NativeDatabase.memory()),
      data.map((v) => Drill.fromJson(v)).toList(),
      Stockfish(),
    );
    await model.refresh();
    await t.pumpWidget(MaterialApp(home: Courses(model)));
    await t.pumpAndSettle();
    await t.tap(find.text('Italian Game'));
    await t.pumpAndSettle();
    await t.tap(find.text('Start lesson'));
    await t.pumpAndSettle();
    t.widget<Board>(find.byType(Board)).onMove!('g1f3');
    await t.pumpAndSettle();
    expect(find.text('Next decision'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('Continue lesson'));
    await t.pumpAndSettle();
    expect(find.text('Decision 2 / 3'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('As Black'));
    await t.pumpAndSettle();
    expect(find.text('Sicilian Defense'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    model.dispose();
  });
}
