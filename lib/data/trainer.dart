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
      await model.refresh();
      return model;
    } catch (_) {
      await model.store.close();
      rethrow;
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
    pool = [...core, ...await store.customDrills()];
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
  }

  @override
  void dispose() {
    _timer?.cancel();
    engine.dispose();
    store.close();
    super.dispose();
  }
}
