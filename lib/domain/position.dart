import 'package:chess/chess.dart';

String uci(Move m) =>
    m.fromAlgebraic + m.toAlgebraic + (m.promotion?.name ?? '');

extension Position on Chess {
  bool get white => turn == Color.WHITE;
  Move? legal(String move) =>
      generate_moves().where((m) => uci(m) == move).firstOrNull;
  String san(String move) => move_to_san(
    legal(move) ?? (throw FormatException('Illegal move $move in $fen')),
  );
  void play(String move) => make_move(
    legal(move) ?? (throw FormatException('Illegal move $move in $fen')),
  );
  String? get outcome {
    if (in_checkmate) {
      return white ? 'Black wins by checkmate' : 'White wins by checkmate';
    }
    if (in_stalemate) return 'Draw by stalemate';
    if (insufficient_material) return 'Draw by insufficient material';
    if (in_threefold_repetition) return 'Draw by repetition';
    if (in_draw) return 'Draw by fifty-move rule';
    return null;
  }
}

String variation(String fen, Iterable<String> line) {
  final game = Chess.fromFEN(fen);
  return line
      .map((move) {
        final text = game.san(move);
        game.play(move);
        return text;
      })
      .join('  ');
}
