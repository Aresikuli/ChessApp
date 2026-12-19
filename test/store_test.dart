import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quiet_chess/domain/training.dart';
import 'package:quiet_chess/data/store.dart';

void main() {
  test(
    'atomic attempts, review dates and game drills survive reopen',
    () async {
      final folder = await Directory.systemTemp.createTemp('practice');
      final file = File('${folder.path}/chess.db');
      var store = Store(NativeDatabase(file));
      final now = DateTime.utc(2026);
      const d = Drill(
        'test',
        Skill.tactics,
        'fork',
        1000,
        '',
        ['e2e4'],
        '',
        '',
      );
      await store.record(d, false, now);
      final game = {
        'id': 1,
        'moves': ['e2e4'],
      };
      const custom = Drill(
        'game-1-0',
        Skill.calculation,
        'Mistake',
        1100,
        '',
        ['d2d4'],
        '',
        '',
      );
      await store.saveGame(game, '1. e4', errors: [custom]);
      await store.close();
      store = Store(NativeDatabase(file));
      addTearDown(() async {
        await store.close();
        await folder.delete(recursive: true);
      });
      final p = await store.load();
      expect(p.ratings.keys, [Skill.tactics]);
      expect(p.rating(Skill.tactics).value, lessThan(1200));
      expect(p.recent.single.correct, isFalse);
      expect(p.reviews[d.id]!.due.difference(now).inMinutes, 10);
      expect(await store.lastGame(), game);
      expect((await store.customDrills()).single.id, custom.id);
      await store.record(d, true, now.add(const Duration(minutes: 9)));
      expect((await store.load()).reviews[d.id]!.reps, 0);
      await store.record(d, true, now.add(const Duration(minutes: 10)));
      expect((await store.load()).reviews[d.id]!.days, 1);
    },
  );
}
