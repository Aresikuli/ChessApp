import 'dart:math';
import 'package:chess/chess.dart';
import 'position.dart';
import 'training.dart';

// Low 27 bits: four squares, two piece types and side. High 36 bits:
// up to three from/to pairs. Zero is a safe terminator (a8-a8 is illegal).
String _name(int i) => 'abcdefgh'[i % 8] + (8 - i ~/ 8).toString();
int _square(String s) =>
    ('8'.codeUnitAt(0) - s.codeUnitAt(1)) * 8 + s.codeUnitAt(0) - 97;

String positionFor(int key) {
  final black = key & (1 << 26) != 0;
  final pieces = [
    'K',
    'k',
    key & (1 << 24) == 0 ? 'Q' : 'R',
    key & (1 << 25) == 0 ? 'N' : 'B',
  ];
  final cells = List.filled(64, '1');
  for (int i = 0; i < 4; i++) {
    final p = pieces[i];
    cells[(key >> (6 * i)) & 63] = black ? (i == 1 ? 'K' : p.toLowerCase()) : p;
  }
  final rows = [
    for (int i = 0; i < 64; i += 8)
      cells
          .sublist(i, i + 8)
          .join()
          .replaceAllMapped(RegExp('1+'), (m) => m[0]!.length.toString()),
  ];
  return "${rows.join('/')} ${black ? 'b' : 'w'} - - 0 1";
}

int packPuzzle(int key, List<String> line) {
  for (int i = 0; i < line.length; i++) {
    final m = line[i];
    key |= (_square(m) | (_square(m.substring(2)) << 6)) << (27 + 12 * i);
  }
  return key;
}

Drill unpackPuzzle(int value) {
  final line = <String>[];
  for (int n = value >> 27; n != 0; n >>= 12) {
    line.add(_name(n & 63) + _name((n >> 6) & 63));
  }
  final one = line.length == 1;
  return Drill(
    'local-${value & 0x7ffffff}',
    one ? Skill.tactics : Skill.calculation,
    one ? 'Mate in one' : 'Mate in two',
    one ? 850 : 1350,
    positionFor(value),
    line,
    one ? 'Find the only mating move.' : 'Force mate in two moves.',
    one
        ? 'Count the escape squares covered by your supporting pieces.'
        : 'The first move narrows the king’s options. Check every escape square before the final check.',
  );
}

typedef SearchMate = Future<List<String>?> Function(String fen);

Future<List<int>> compose(
  Random rng,
  Set<String> seen,
  int count,
  SearchMate search,
) async {
  final result = <int>[];
  for (int trial = 0; trial < 180 && result.length < count; trial++) {
    // The defending king is on an edge, the attacking king nearby.
    final file = rng.nextInt(8);
    final rank = rng.nextBool() ? 0 : 7;
    final defender = rank * 8 + file;
    final attacker =
        (rank == 0 ? 2 : 5) * 8 + (file + rng.nextInt(5) - 2).clamp(0, 7);
    final major = rng.nextInt(64), minor = rng.nextInt(64);
    if ({attacker, defender, major, minor}.length != 4) continue;
    final key =
        attacker |
        (defender << 6) |
        (major << 12) |
        (minor << 18) |
        (rng.nextInt(8) << 24);
    if (seen.contains('local-$key')) continue;
    final fen = positionFor(key);
    final board = Chess.fromFEN(fen, check_validity: false);
    if (board.king_attacked(board.white ? Color.BLACK : Color.WHITE)) continue;
    final line = await search(fen);
    if (line == null || !(line.length == 1 || line.length == 3)) continue;
    for (final move in line) {
      board.play(move);
    }
    if (!board.in_checkmate) continue;
    seen.add('local-$key');
    result.add(packPuzzle(key, line));
  }
  return result;
}
