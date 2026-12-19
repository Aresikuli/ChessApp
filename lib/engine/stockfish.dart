import 'dart:ffi';
import 'dart:isolate';
import 'dart:math';
import 'package:chess/chess.dart';
import 'package:ffi/ffi.dart';
import '../domain/position.dart';
import '../domain/training.dart';

class Line {
  const Line(this.score, this.moves);
  final int score;
  final List<String> moves;
  String get move => moves.first;
}

List<Line> parseUci(String text) {
  final lines = <int, Line>{};
  for (final row in text.split('\n')) {
    if (!row.startsWith('info depth ') || !row.contains(' pv ')) continue;
    final words = row.trim().split(RegExp(r'\s+'));
    final index = words.indexOf('score');
    if (index < 0) continue;
    final score = int.parse(words[index + 2]);
    final cp = words[index + 1] == 'mate'
        ? score.sign * (30000 - score.abs())
        : score;
    lines[int.parse(words[words.indexOf('multipv') + 1])] = Line(
      cp,
      words.sublist(words.indexOf('pv') + 1),
    );
  }
  if (lines.isEmpty) throw StateError('No principal variation');
  return lines.values.toList();
}

typedef _Native = Pointer<Utf8> Function(Pointer<Utf8>);

void _worker((SendPort, String) config) {
  final inbox = ReceivePort();
  config.$1.send(inbox.sendPort);
  _Native? call;
  inbox.listen((request) {
    final (reply, commands) = request as (SendPort, String);
    final input = commands.toNativeUtf8();
    try {
      call ??= DynamicLibrary.open(
        config.$2,
      ).lookupFunction<_Native, _Native>('trainer_uci');
      reply.send(call!(input).toDartString());
    } catch (e) {
      reply.send(StateError(e.toString()));
    } finally {
      malloc.free(input);
    }
  });
}

/// One worker and one native engine for the app lifetime. A blocking FFI
/// search serializes the mailbox without ever blocking the rendering isolate.
class Stockfish {
  Stockfish({this.library = 'libtrainer.so'});
  final String library;
  late final Future<SendPort> _port = _start();
  Isolate? _isolate;
  Future<SendPort> _start() async {
    final ready = ReceivePort();
    _isolate = await Isolate.spawn(_worker, (ready.sendPort, library));
    try {
      return await ready.first as SendPort;
    } finally {
      ready.close();
    }
  }

  void dispose() => _isolate?.kill();
  Future<String> _send(String commands) async {
    final port = await _port;
    final answer = ReceivePort();
    try {
      port.send((answer.sendPort, commands));
      final result = await answer.first.timeout(const Duration(seconds: 20));
      if (result is! String) throw StateError('$result');
      return result;
    } finally {
      answer.close();
    }
  }

  Future<void> _handshake() async {
    final info = await _send('uci\nsetoption name Hash value 16\nisready');
    if (!info.contains('uciok') || !info.contains('readyok')) {
      throw StateError('Stockfish unavailable');
    }
  }

  late final Future<void> _ready = _handshake();
  Future<List<Line>> search(
    String fen, {
    int depth = 11,
    int count = 1,
    int ms = 220,
    String? only,
    List<String> history = const [],
  }) async {
    await _ready;
    final position = history.isEmpty
        ? 'fen $fen'
        : 'startpos moves ${history.join(' ')}';
    final answer = await _send(
      'setoption name MultiPV value $count\nposition $position\n'
      'go depth $depth movetime $ms${only == null ? "" : " searchmoves $only"}',
    );
    return parseUci(answer);
  }

  Future<String> reply(
    Chess game,
    List<String> history,
    int elo,
    Style style,
  ) async {
    final level = ((elo - 800) / 200).round().clamp(0, 7);
    final lines = await search(
      game.fen,
      depth: 4 + 2 * level,
      count: 8 - level,
      ms: 200 + level * 80,
      history: history,
    );
    return choose(game, lines, level, style, Random());
  }

  /// Compare from the same side and root, restricting the second search to
  /// the played move. This also handles mates and avoids sign inversion.
  Future<List<Drill>> analyze(
    int id,
    List<String> moves,
    bool white,
    void Function(int) progress,
  ) async {
    final board = Chess();
    final errors = <({int loss, Drill drill})>[];
    for (var i = 0; i < moves.length; i++) {
      final played = moves[i];
      if (board.white == white) {
        final history = moves.take(i).toList();
        final best = (await search(board.fen, history: history)).first;
        if (best.move != played) {
          final actual = (await search(
            board.fen,
            only: played,
            history: history,
          )).first;
          final loss = best.score - actual.score;
          if (loss >= 80) {
            final theme = loss >= 200 ? 'Blunder' : 'Mistake';
            final label = loss > 10000
                ? 'Mate swing'
                : '${(loss / 100).toStringAsFixed(1)} pawn loss';
            final note =
                'Move ${i ~/ 2 + 1} · ${board.san(played)} · $label. '
                'Stronger line — ${variation(board.fen, best.moves.take(5))}';
            errors.add((
              loss: loss,
              drill: Drill(
                'game-$id-$i',
                Skill.calculation,
                theme,
                1200,
                board.fen,
                [best.move],
                'Find the strongest move from your game.',
                note,
              ),
            ));
          }
        }
      }
      board.play(played);
      progress(i + 1);
    }
    errors.sort((a, b) => b.loss.compareTo(a.loss));
    return errors.take(3).map((e) => e.drill).toList();
  }
}

enum Style { solid, tactical, endgame }

extension StyleName on Style {
  String get label => switch (this) {
    Style.solid => 'Solid',
    Style.tactical => 'Tactical',
    Style.endgame => 'Endgame-focused',
  };
}

String choose(
  Chess game,
  List<Line> lines,
  int level,
  Style style,
  Random random,
) {
  final weights = <double>[];
  for (final line in lines) {
    final move = game.legal(line.move)!;
    final capture = move.captured != null;
    final san = game.move_to_san(move);
    final bonus = switch (style) {
      Style.tactical => san.endsWith('+') || capture ? 32 : 0,
      Style.solid => san.startsWith('O-O') ? 45 : (!capture ? 12 : 0),
      Style.endgame =>
        move.captured == PieceType.QUEEN ? 60 : (capture ? 26 : 0),
    };
    final temperature = 8 + 145 * pow(1 - level / 7, 2);
    weights.add(
      exp(
        ((line.score - lines.first.score + bonus) / temperature).clamp(-50, 20),
      ),
    );
  }
  var pick = random.nextDouble() * weights.reduce((a, b) => a + b);
  for (var i = 0; i < weights.length; i++) {
    pick -= weights[i];
    if (pick <= 0) return lines[i].move;
  }
  return lines.first.move;
}
