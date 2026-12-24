import '../domain/advanced.dart';
import 'dart:math';
import '../domain/generator.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../domain/training.dart';
import '../engine/stockfish.dart';
import 'store.dart';

class Trainer extends ChangeNotifier {
  final Store store;
  final Stockfish engine;
  final List<Drill> core;
  late List<Drill> pool;
  late Progress state;
  Map<String, dynamic>? game;
  Timer? _timer;
  Trainer(this.store, this.core, this.engine);
  static Future<Trainer> open() async {
    final data =
        jsonDecode(await rootBundle.loadString('assets/drills.json')) as List;
    final model = Trainer(
      await Store.open(),
      data.map((v) => Drill.fromJson(v)).toList(),
      Stockfish(),
    );
    try {
      model.generated.addAll((await model.store.puzzles()).map(unpackPuzzle));
      await model.refresh();
      return model;
    } catch (_) {
      await model.store.close();
      rethrow;
    }
  }

  final advanced = <Drill>[];
  Set<String> completed = {};
  bool composing = false, stop = false;
  int made = 0;
  String? generationError;
  List<Drill> get fresh =>
      advanced.where((d) => !state.reviews.containsKey(d.id)).toList();
  Future<void> more() async {
    if (composing) return;
    composing = true;
    stop = false;
    made = 0;
    generationError = null;
    notifyListeners();
    try {
      final seen = await store.keys();
      final rng = Random();
      while (!stop && made < 10) {
        final c = await findCombination(engine, rng, seen, () => stop);
        if (c == null) {
          if (!stop) {
            generationError =
                'No further clear mates found. Try another batch.';
          }
          break;
        }
        await store.insertCombination(c);
        if (!advanced.any((d) => d.id == c.drill.id)) {
          advanced.add(c.drill);
          pool = [...pool, c.drill];
        }
        made++;
        notifyListeners();
      }
    } catch (e) {
      generationError =
          'Generation interrupted. Saved puzzles are still available.';
    } finally {
      composing = false;
      notifyListeners();
    }
  }

  final generated = <Drill>[];
  bool generating = false;
  String? error;
  Future<void> generate() async {
    if (generating) return;
    generating = true;
    error = null;
    notifyListeners();
    try {
      final codes = await compose(
        Random(),
        generated.map((d) => d.id).toSet(),
        4,
        (fen) async {
          final lines = await engine.search(fen, depth: 6, ms: 90, count: 2);
          final best = lines.first;
          if (best.score < 29998 ||
              lines.length < 2 ||
              lines[1].score >= best.score) {
            return null;
          }
          return best.moves;
        },
      );
      if (codes.isEmpty) throw StateError('No unique mates');
      await store.savePuzzles(codes);
      generated.addAll(codes.map(unpackPuzzle));
      await refresh();
    } catch (e) {
      error = 'Could not create puzzles. Tap Generate to retry.';
    } finally {
      generating = false;
      notifyListeners();
    }
  }

  List<Drill> get due => state.due(pool, DateTime.now());
  Drill? next([List<Drill>? choices]) {
    // The starter example has a predicted success probability of 75%.
    if (choices == null && state.recent.isEmpty && state.reviews.isEmpty) {
      return core.first;
    }
    return state.recommend(choices ?? pool, DateTime.now());
  }

  Future<void> checkpoint(Map<String, dynamic> snapshot, String pgn) async {
    await store.saveGame(snapshot, pgn);
    game = snapshot;
    notifyListeners();
  }

  Future<void> refresh() async {
    state = await store.load();
    completed = await store.completedSteps();
    final saved = await store.combinations();
    advanced
      ..clear()
      ..addAll(saved.map((c) => c.drill));
    pool = [...core, ...await store.customDrills(), ...generated, ...advanced];
    game = await store.lastGame();
    _refreshDeadlines();
  }

  void _refreshDeadlines() {
    _timer?.cancel();
    final now = DateTime.now();
    final pending =
        state.reviews.values
            .where((r) => !r.mastered && r.due.isAfter(now))
            .map((r) => r.due)
            .toList()
          ..sort();
    if (pending.isNotEmpty) {
      _timer = Timer(
        pending.first.difference(now) + const Duration(milliseconds: 20),
        _refreshDeadlines,
      );
    }
    notifyListeners();
  }

  Future<void> record(Drill d, bool solved) async {
    await store.record(d, solved, DateTime.now());
    await refresh();
    if (d.id.startsWith('combo-') && fresh.length <= 2 && !composing) {
      unawaited(more());
    }
    if (d.id.startsWith('local-') &&
        !generated.reversed
            .take(4)
            .any((item) => !state.recent.any((a) => a.id == item.id))) {
      unawaited(generate());
    }
  }

  @override
  void dispose() {
    stop = true;
    _timer?.cancel();
    engine.dispose();
    store.close();
    super.dispose();
  }
}
