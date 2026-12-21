import 'package:chess/chess.dart';
import 'position.dart';
import '../engine/stockfish.dart';

class Replay {
  final String title, result;
  final List<String> moves, labels, positions;
  Replay(this.title, this.result, this.moves, this.labels, this.positions);
  String annotated(Map<String, dynamic> data) {
    final body = <String>[];
    for (int i = 0; i < positions.length; i++) {
      final note = (data['note$i'] ?? '').toString().replaceAll(
        RegExp(r'[{}]'),
        '',
      );
      if (note.isNotEmpty) body.add('{$note}');
      if (i == moves.length) break;
      body.add(labels[i]);
      final report = data['$i'];
      if (report != null) {
        final line = List<String>.from(report['lines'][0].skip(1));
        body.add(
          '{${grade(report["loss"])}. White score ${evaluation(report["played"])}. Best line ${variation(positions[i], line)}}',
        );
      }
    }
    return '${pgn.split("\n\n").first}\n\n${body.join(" ")} $result';
  }

  String get pgn {
    final start = positions.first;
    final setup = start == Chess.DEFAULT_POSITION
        ? ''
        : '[SetUp "1"]\n[FEN "$start"]\n';
    return '[Event "${title.replaceAll('"', "'")}"]\n$setup[Result "$result"]\n\n${labels.join(" ")} $result';
  }
}

String clean(String move) => move
    .replaceAll(RegExp(r'[+#?!]+$'), '')
    .replaceAll('0', 'O')
    .replaceAll('=', '');

Replay parseGame(String raw) {
  if (raw.length > 150000) {
    throw const FormatException('Paste one game at a time.');
  }
  final tags = <String, String>{};
  var text = raw.trim().replaceAllMapped(
    RegExp(r'\[(\w+)\s+"([^"\n]*)"\s*\]'),
    (m) {
      final key = m[1]!;
      if (tags.containsKey(key)) {
        throw const FormatException(
          'Paste a single game with one set of headers.',
        );
      }
      tags[key] = m[2]!;
      return ' ';
    },
  );
  text = text.replaceAll(RegExp(r'\{[^}]*\}|;[^\n]*'), ' ');
  final main = StringBuffer();
  int nesting = 0;
  for (final rune in text.runes) {
    if (rune == 40) {
      nesting++;
      main.write(' ');
    } else if (rune == 41) {
      if (--nesting < 0) throw const FormatException('Unmatched variation.');
    } else if (nesting == 0) {
      main.writeCharCode(rune);
    }
  }
  if (nesting != 0) throw const FormatException('Unclosed variation.');
  text = main.toString().trim();
  final fen =
      tags['FEN'] ??
      (text.split(' ').first.split('/').length == 8
          ? text
          : Chess.DEFAULT_POSITION);
  if (text == fen) text = '';
  final board = Chess();
  try {
    final fields = fen.split(' ');
    if (fields.length != 6 ||
        !fields.first.contains('K') ||
        !fields.first.contains('k') ||
        fields.first.replaceAll(RegExp('[0-9/]'), '').length > 32 ||
        int.parse(fields[4]) > 1000 ||
        int.parse(fields[5]) > 100000) {
      throw const FormatException();
    }
    if (!board.load(fen) ||
        board.king_attacked(board.white ? Color.BLACK : Color.WHITE)) {
      throw const FormatException();
    }
    for (final right in fields[2].split('')) {
      if (right == '-') continue;
      final white = right == right.toUpperCase();
      final rank = white ? '1' : '8';
      final rook = board.get((right.toLowerCase() == 'k' ? 'h' : 'a') + rank);
      final king = board.get('e$rank');
      final side = white ? Color.WHITE : Color.BLACK;
      if (rook?.type != PieceType.ROOK ||
          rook?.color != side ||
          king?.type != PieceType.KING ||
          king?.color != side) {
        throw const FormatException();
      }
    }
    final ep = fields[3];
    if (ep != '-') {
      final pawn = board.get(ep[0] + (board.white ? '5' : '4'));
      if (ep[1] != (board.white ? '6' : '3') ||
          board.get(ep) != null ||
          pawn?.type != PieceType.PAWN ||
          pawn?.color == board.turn) {
        throw const FormatException();
      }
    }
  } catch (_) {
    throw const FormatException(
      'Invalid starting FEN. Use a legal six-field position.',
    );
  }
  final positions = [board.fen], moves = <String>[], labels = <String>[];
  const results = ['1-0', '0-1', '1/2-1/2', '*'];
  var result = tags['Result'] ?? '*';
  bool ended = false;
  for (final word
      in text
          .replaceAll(RegExp(r'\$\d+|\d+\.{1,3}|\.\.\.'), ' ')
          .split(RegExp(r'\s+'))) {
    if (word.isEmpty || word == 'e.p.' || RegExp(r'^[!?]+$').hasMatch(word)) {
      continue;
    }
    if (ended) {
      throw const FormatException('Extra moves after result. Paste one game.');
    }
    if (results.contains(word)) {
      result = word;
      ended = true;
      continue;
    }
    if (moves.length >= 800) {
      throw const FormatException('Maximum 400 full moves.');
    }
    final token = clean(word);
    final options = board.generate_moves();
    final m = options
        .where(
          (move) =>
              uci(move) == token || clean(board.move_to_san(move)) == token,
        )
        .firstOrNull;
    if (m == null) {
      throw FormatException(
        'Check move ${board.move_number}${board.white ? "." : "..."} $word',
      );
    }
    final prefix = board.white
        ? '${board.move_number}. '
        : moves.isEmpty
        ? '${board.move_number}... '
        : '';
    labels.add(prefix + board.move_to_san(m));
    moves.add(uci(m));
    board.make_move(m);
    positions.add(board.fen);
  }
  if (moves.isEmpty && fen == Chess.DEFAULT_POSITION && raw.trim() != fen) {
    throw const FormatException('Enter PGN, moves or a FEN.');
  }
  final title = tags.containsKey('White') || tags.containsKey('Black')
      ? '${tags["White"] ?? "White"} vs ${tags["Black"] ?? "Black"}'
      : tags['Event'] ??
            (moves.isEmpty ? 'Position' : labels.take(4).join(' '));
  return Replay(
    title,
    results.contains(result) ? result : '*',
    moves,
    labels,
    positions,
  );
}

String evaluation(int cp) => cp.abs() >= 29000
    ? '${cp < 0 ? "−" : ""}M${30000 - cp.abs()}'
    : '${cp > 0 ? "+" : ""}${(cp / 100).toStringAsFixed(2)}';
String grade(int loss) => loss >= 200
    ? 'Blunder'
    : loss >= 80
    ? 'Mistake'
    : loss >= 40
    ? 'Inaccuracy'
    : loss == 0
    ? 'Best or equal'
    : 'Close';

Future<Map<String, dynamic>> inspectMove(
  Stockfish engine,
  String fen,
  String? played,
  bool deep,
) async {
  final depth = deep ? 18 : 11, ms = deep ? 1400 : 200;
  final lines = await engine.search(fen, count: 3, depth: depth, ms: ms);
  final best = lines.first;
  Line? actual;
  if (played != null) {
    actual =
        lines.where((l) => l.move == played).firstOrNull ??
        (await engine.search(fen, only: played, depth: depth, ms: ms)).first;
  }
  final sign = fen.contains(' w ') ? 1 : -1;
  return {
    'deep': deep,
    'eval': sign * best.score,
    'played': actual == null ? null : sign * actual.score,
    'loss': actual == null ? 0 : (best.score - actual.score).clamp(0, 60000),
    'lines': [
      for (final l in lines) [sign * l.score, ...l.moves.take(8)],
    ],
  };
}
