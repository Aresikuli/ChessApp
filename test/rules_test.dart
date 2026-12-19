import 'dart:convert';
import 'dart:io';
import 'package:chess/chess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quiet_chess/domain/position.dart';
import 'package:quiet_chess/domain/training.dart';

void main() {
  test('legal moves, checkmate, FEN and PGN round trip', () {
    final game = Chess();
    expect(game.generate_moves(), hasLength(20));
    expect(game.legal('e2e5'), isNull);
    for (final m in ['f2f3', 'e7e5', 'g2g4', 'd8h4']) {
      game.play(m);
    }
    expect(game.outcome, 'Black wins by checkmate');
    final copy = Chess();
    expect(copy.load_pgn(game.pgn()), isTrue);
    expect(copy.fen, game.fen);
  });
  test('castling, en passant and promotion', () {
    final game = Chess.fromFEN('4k3/8/8/3pP3/8/8/8/4K2R w K d6 0 1');
    expect(game.san('e1g1'), 'O-O');
    game.play('e5d6');
    expect(game.get('d5'), isNull);
    final end = Chess.fromFEN('8/k1P5/2K5/8/8/8/8/8 w - - 0 1');
    end.play('c7c8q');
    expect(end.outcome, 'Draw by stalemate');
    end.undo_move();
    end.play('c7c8r');
    expect(end.outcome, isNull);
  });
  test('threefold repetition survives move history', () {
    final game = Chess();
    for (var i = 0; i < 2; i++) {
      for (final m in ['g1f3', 'g8f6', 'f3g1', 'f6g8']) {
        game.play(m);
      }
    }
    expect(game.outcome, 'Draw by repetition');
  });
  test('all asset lines legal, complete and uniquely identified', () {
    final dataset =
        jsonDecode(File('assets/drills.json').readAsStringSync()) as List;
    final ids = <String>{};
    final skills = <Skill, int>{};
    for (final row in dataset) {
      final d = Drill.fromJson(row);
      expect(ids.add(d.id), isTrue);
      skills[d.skill] = (skills[d.skill] ?? 0) + 1;
      expect(d.line.length.isOdd, isTrue);
      final game = Chess.fromFEN(d.fen);
      for (final m in d.line) {
        expect(game.game_over, isFalse, reason: d.id);
        expect(game.legal(m), isNotNull, reason: '${d.id} $m');
        game.play(m);
      }
    }
    for (final s in Skill.values) {
      expect(skills[s], greaterThanOrEqualTo(2));
    }
  });
}
