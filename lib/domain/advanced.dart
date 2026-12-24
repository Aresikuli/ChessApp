import 'dart:math';
import 'dart:typed_data';
import 'package:chess/chess.dart';
import '../engine/stockfish.dart';
import 'position.dart';
import 'training.dart';

// Seven 6-bit squares, four type bits and one side bit. The piece
// assignment is fixed for this format, so the position key is stable.
String advancedFen(int key) {
  final cells = List.filled(64, '1');
  final side = key & (1 << 46) != 0;
  final pieces = [
    'K',
    'k',
    key & (1 << 42) == 0 ? 'Q' : 'R',
    key & (1 << 43) == 0 ? 'N' : 'B',
    'R',
    key & (1 << 44) == 0 ? 'r' : 'b',
    key & (1 << 45) == 0 ? 'n' : 'r',
  ];
  for (int i = 0; i < 7; i++) {
    final p = pieces[i];
    cells[(key >> (6 * i)) & 63] = !side
        ? p
        : p == p.toUpperCase()
        ? p.toLowerCase()
        : p.toUpperCase();
  }
  final rows = [
    for (int i = 0; i < 64; i += 8)
      cells
          .sublist(i, i + 8)
          .join()
          .replaceAllMapped(RegExp('1+'), (m) => m[0]!.length.toString()),
  ];
  return "${rows.join('/')} ${side ? 'b' : 'w'} - - 0 1";
}

int _index(String s) =>
    ('8'.codeUnitAt(0) - s.codeUnitAt(1)) * 8 + s.codeUnitAt(0) - 97;
String _name(int i) => 'abcdefgh'[i % 8] + (8 - i ~/ 8).toString();

class Combination {
  final int key;
  final Uint8List bytes;
  Combination(this.key, this.bytes);
  factory Combination.encode(int key, List<String> moves) {
    final bytes = Uint8List((moves.length * 12 + 7) ~/ 8);
    for (int i = 0; i < moves.length; i++) {
      final m = moves[i];
      final offset = i * 12 ~/ 8;
      final value =
          (_index(m) | (_index(m.substring(2)) << 6)) << ((i % 2) * 4);
      bytes[offset] |= value & 255;
      bytes[offset + 1] = value >> 8;
    }
    return Combination(key, bytes);
  }
  Drill get drill {
    final line = <String>[];
    for (int i = 0; i < bytes.length * 8 ~/ 12; i++) {
      final j = i * 12 ~/ 8;
      final value = (bytes[j] | bytes[j + 1] << 8) >> ((i % 2) * 4);
      line.add(_name(value & 63) + _name((value >> 6) & 63));
    }
    final moves = (line.length + 1) ~/ 2;
    return Drill(
      'combo-$key',
      Skill.calculation,
      'Mate in $moves',
      1050 + 200 * moves,
      advancedFen(key),
      line,
      'Calculate all $moves moves before you start.',
      'Check the defender’s captures and blocks before committing to the first move.',
    );
  }
}

int? candidate(Random rng) {
  final rank = rng.nextBool() ? 0 : 7;
  final file = rng.nextInt(8);
  final squares = [
    (rank == 0 ? 2 : 5) * 8 + (file + rng.nextInt(5) - 2).clamp(0, 7),
    rank * 8 + file,
    for (int i = 0; i < 5; i++) rng.nextInt(64),
  ];
  if (squares.toSet().length != 7) return null;
  int key = rng.nextInt(32) << 42;
  // Canonicalize identical rooks before checking the saved position IDs.
  if (key & (1 << 42) != 0 && squares[2] > squares[4]) {
    final t = squares[2];
    squares[2] = squares[4];
    squares[4] = t;
  }
  if (key & (1 << 44) == 0 && key & (1 << 45) != 0 && squares[5] > squares[6]) {
    final t = squares[5];
    squares[5] = squares[6];
    squares[6] = t;
  }
  for (int i = 0; i < 7; i++) {
    key |= squares[i] << (6 * i);
  }
  return key;
}

Future<Combination?> findCombination(
  Stockfish engine,
  Random rng,
  Set<int> seen,
  bool Function() stop,
) async {
  for (int tries = 0; tries < 1200 && !stop(); tries++) {
    final key = candidate(rng);
    if (key == null || seen.contains(key)) continue;
    final fen = advancedFen(key);
    final game = Chess.fromFEN(fen, check_validity: false);
    if (game.king_attacked(game.white ? Color.BLACK : Color.WHITE) ||
        game.in_check) {
      continue;
    }
    final lines = await engine.search(fen, depth: 8, count: 2, ms: 60);
    if (lines.length < 2 ||
        lines.first.score < 29995 ||
        lines.first.score > 29997 ||
        lines[1].score >= lines.first.score) {
      continue;
    }
    final length = (30000 - lines.first.score) * 2 - 1;
    final solution = <String>[];
    for (int i = 0; i < length && !stop(); i += 2) {
      final remaining = (length - i + 1) ~/ 2;
      final check = await engine.search(
        game.fen,
        depth: remaining + 6,
        count: 2,
        ms: 140,
      );
      if (check.first.score != 30000 - remaining ||
          check.length > 1 && check[1].score >= check.first.score) {
        break;
      }
      final pair = check.first.moves.take(remaining == 1 ? 1 : 2).toList();
      if (pair.length != (remaining == 1 ? 1 : 2)) break;
      for (final m in pair) {
        game.play(m);
        solution.add(m);
      }
    }
    if (solution.length == length && game.in_checkmate) {
      seen.add(key);
      return Combination.encode(key, solution);
    }
  }
  return null;
}
