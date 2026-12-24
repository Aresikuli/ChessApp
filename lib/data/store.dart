import '../domain/advanced.dart';
import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import '../domain/training.dart';

class Store extends GeneratedDatabase {
  Store(super.executor);
  static Future<Store> open() async {
    final path = (await getApplicationSupportDirectory()).path;
    return Store(
      NativeDatabase.createInBackground(File('$path/practice.sqlite')),
    );
  }

  @override
  int get schemaVersion => 4;
  Future<void> _combinations() async {
    await customStatement(
      'CREATE TABLE IF NOT EXISTS combinations(id INTEGER PRIMARY KEY, line BLOB NOT NULL, used INTEGER NOT NULL DEFAULT 0)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS attempts_drill ON attempts(drill, id)',
    );
  }

  Future<Set<String>> completedSteps() async => {
    for (final r in await customSelect(
      "SELECT drill FROM attempts WHERE drill LIKE 'course-%' GROUP BY drill HAVING MAX(CASE WHEN correct=1 THEN id ELSE 0 END)=MAX(id)",
    ).get())
      r.read<String>('drill'),
  };
  Future<Set<int>> keys() async => {
    for (final r in await customSelect('SELECT id FROM combinations').get())
      r.read<int>('id'),
  };
  Future<List<Combination>> combinations() async => [
    for (final r in await customSelect(
      "SELECT c.id,c.line FROM combinations c LEFT JOIN reviews r ON r.drill='combo-'||c.id WHERE c.used=0 OR r.reps<4",
    ).get())
      Combination(r.read<int>('id'), r.read<Uint8List>('line')),
  ];
  Future<void> insertCombination(Combination c) => customStatement(
    'INSERT OR IGNORE INTO combinations(id,line) VALUES(?,?)',
    [c.key, c.bytes],
  );

  Future<void> _archive() => customStatement(
    'CREATE TABLE IF NOT EXISTS archive(id INTEGER PRIMARY KEY, pgn TEXT, analysis TEXT)',
  );
  Future<void> saveReview(int id, String pgn, Map<String, dynamic> analysis) =>
      customStatement('INSERT OR REPLACE INTO archive VALUES(?,?,?)', [
        id,
        pgn,
        jsonEncode(analysis),
      ]);
  Future<List<Map<String, dynamic>>> archive() async => [
    for (final row in await customSelect(
      'SELECT id,pgn,analysis FROM archive WHERE id NOT IN (SELECT id FROM games) UNION ALL SELECT games.id,games.pgn,archive.analysis FROM games LEFT JOIN archive ON games.id=archive.id WHERE games.pgn != ? ORDER BY id DESC',
      variables: [Variable.withString('')],
    ).get())
      {
        'id': row.read<int>('id'),
        'pgn': row.read<String>('pgn'),
        'data': jsonDecode(row.readNullable<String>('analysis') ?? '{}'),
      },
  ];
  Future<void> addDrill(Drill d) => transaction(() async {
    await customStatement('INSERT OR IGNORE INTO custom VALUES(?,?)', [
      d.id,
      jsonEncode(d),
    ]);
    await customStatement('INSERT OR IGNORE INTO reviews VALUES(?,?,0,0,2.5)', [
      d.id,
      DateTime.now().millisecondsSinceEpoch,
    ]);
  });

  Future<void> _extras() async {
    await customStatement('CREATE TABLE puzzles(code INTEGER PRIMARY KEY)');
    await customStatement(
      'CREATE TABLE preferences(id INTEGER PRIMARY KEY, palette INTEGER)',
    );
  }

  Future<List<int>> puzzles() async => [
    for (final row in await customSelect('SELECT code FROM puzzles').get())
      row.read<int>('code'),
  ];
  Future<void> savePuzzles(List<int> codes) => transaction(() async {
    for (final code in codes) {
      await customStatement('INSERT OR IGNORE INTO puzzles VALUES(?)', [code]);
    }
  });
  Future<int> palette() async =>
      (await customSelect(
        'SELECT palette FROM preferences WHERE id=1',
      ).getSingleOrNull())?.read<int>('palette') ??
      0;
  Future<void> setPalette(int value) => customStatement(
    'INSERT OR REPLACE INTO preferences VALUES(1,?)',
    [value],
  );
  // This small schema uses Drift's parameterized custom SQL API exclusively.
  @override
  Iterable<TableInfo> get allTables => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (_, from, to) async {
      if (from < 2) await _extras();
      await _archive();
      await _combinations();
    },
    onCreate: (_) async {
      await _archive();
      await _extras();
      for (final sql in [
        'CREATE TABLE ratings(skill TEXT PRIMARY KEY, rating REAL, rd REAL, sigma REAL)',
        'CREATE TABLE attempts(id INTEGER PRIMARY KEY, drill TEXT, skill TEXT, theme TEXT, correct INTEGER, at INTEGER)',
        'CREATE TABLE reviews(drill TEXT PRIMARY KEY, due INTEGER, reps INTEGER, days INTEGER, ease REAL)',
        'CREATE TABLE custom(drill TEXT PRIMARY KEY, body TEXT)',
        'CREATE TABLE games(id INTEGER PRIMARY KEY, state TEXT, pgn TEXT)',
      ]) {
        await customStatement(sql);
      }
      await _combinations();
    },
  );
  Future<List<Drill>> customDrills() async => [
    for (final row in await customSelect('SELECT body FROM custom').get())
      Drill.fromJson(jsonDecode(row.read<String>('body'))),
  ];
  Future<Progress> load() async {
    final ratings = await customSelect('SELECT * FROM ratings').get();
    final reviews = await customSelect('SELECT * FROM reviews').get();
    final attempts = await customSelect(
      'SELECT * FROM attempts ORDER BY id DESC LIMIT 100',
    ).get();
    return Progress(
      {
        for (final r in ratings)
          Skill.values.byName(r.read('skill')): Rating(
            r.read('rating'),
            r.read('rd'),
            r.read('sigma'),
          ),
      },
      {
        for (final r in reviews)
          r.read<String>('drill'): Review(
            DateTime.fromMillisecondsSinceEpoch(r.read('due')),
            reps: r.read('reps'),
            days: r.read('days'),
            ease: r.read('ease'),
          ),
      },
      [
        for (final r in attempts)
          (
            id: r.read<String>('drill'),
            skill: Skill.values.byName(r.read('skill')),
            theme: r.read<String>('theme'),
            correct: r.read<int>('correct') == 1,
          ),
      ],
    );
  }

  Future<void> _schedule(String id, Review r) => customStatement(
    'INSERT OR REPLACE INTO reviews VALUES(?,?,?,?,?)',
    [id, r.due.millisecondsSinceEpoch, r.reps, r.days, r.ease],
  );

  Future<void> record(
    Drill d,
    bool solved,
    DateTime now,
  ) => transaction(() async {
    if (d.id.startsWith('combo-')) {
      await customStatement('UPDATE combinations SET used=1 WHERE id=?', [
        int.parse(d.id.substring(6)),
      ]);
    }
    final state = await load();
    final next = state.rating(d.skill).update([
      (rating: d.level.toDouble(), rd: 60.0, score: solved ? 1.0 : 0.0),
    ]);
    await customStatement('INSERT OR REPLACE INTO ratings VALUES(?,?,?,?)', [
      d.skill.name,
      next.value,
      next.rd,
      next.sigma,
    ]);
    await customStatement(
      'INSERT INTO attempts(drill,skill,theme,correct,at) VALUES(?,?,?,?,?)',
      [d.id, d.skill.name, d.theme, solved ? 1 : 0, now.millisecondsSinceEpoch],
    );
    final previous = state.reviews[d.id];
    if (!solved ||
        previous != null && !previous.mastered && !previous.due.isAfter(now)) {
      await _schedule(
        d.id,
        (previous ?? Review(now)).grade(solved ? 4 : 2, now),
      );
    }
  });

  Future<Map<String, dynamic>?> lastGame() async {
    final row = await customSelect(
      'SELECT state FROM games ORDER BY id DESC LIMIT 1',
    ).getSingleOrNull();
    return row == null ? null : jsonDecode(row.read<String>('state'));
  }

  Future<void> saveGame(
    Map<String, dynamic> game,
    String pgn, {
    List<Drill> errors = const [],
  }) => transaction(() async {
    await customStatement('INSERT OR REPLACE INTO games VALUES(?,?,?)', [
      game['id'],
      jsonEncode(game),
      pgn,
    ]);
    for (final d in errors) {
      await customStatement('INSERT OR IGNORE INTO custom VALUES(?,?)', [
        d.id,
        jsonEncode(d),
      ]);
      await customStatement(
        'INSERT OR IGNORE INTO reviews VALUES(?,?,0,0,2.5)',
        [d.id, DateTime.now().millisecondsSinceEpoch],
      );
    }
  });
}
