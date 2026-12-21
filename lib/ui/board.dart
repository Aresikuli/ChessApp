import 'package:chess/chess.dart' as c;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/position.dart';

const palettes = [
  ('Forest', Color(0xfff3eed9), Color(0xff709686)),
  ('Ocean', Color(0xffe6f4ff), Color(0xff5982ac)),
  ('Orchid', Color(0xffffefff), Color(0xff9675b4)),
  ('Sunset', Color(0xffffedc9), Color(0xffc47555)),
];
final boardPalette = ValueNotifier<int>(0);
String square(int i) => 'abcdefgh'[i % 8] + (8 - i ~/ 8).toString();

class Board extends StatefulWidget {
  const Board(
    this.game, {
    super.key,
    required this.onMove,
    this.flipped = false,
    this.last,
    this.hint,
  });
  final c.Chess game;
  final bool flipped;
  final String? last, hint;
  final ValueChanged<String>? onMove;
  @override
  State<Board> createState() => _BoardState();
}

class _BoardState extends State<Board> {
  String? selected;
  Offset? drag;
  int index(int i) => widget.flipped ? 63 - i : i;
  @override
  void didUpdateWidget(Board oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.last != oldWidget.last ||
        widget.game.fen != oldWidget.game.fen ||
        widget.onMove == null) {
      selected = null;
      drag = null;
    }
  }

  Future<void> tap(String to) async {
    if (widget.onMove == null) return;
    final game = widget.game;
    final targets = game
        .generate_moves()
        .where((m) => m.fromAlgebraic == selected && m.toAlgebraic == to)
        .toList(growable: false);
    if (targets.isEmpty) {
      setState(() {
        selected = game.get(to)?.color == game.turn && to != selected
            ? to
            : null;
        drag = null;
      });
      return;
    }
    var move = targets.first;
    setState(() {
      selected = null;
      drag = null;
    });
    if (move.promotion != null) {
      final choice = await showDialog<c.Move>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Promote to'),
          children: [
            for (final m in targets)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, m),
                child: Row(
                  children: [
                    Image.asset(
                      "assets/pieces/${game.white ? 'w' : 'b'}${m.promotion!.name.toUpperCase()}.png",
                      width: 36,
                    ),
                    const SizedBox(width: 16),
                    Text(
                      const {
                        'r': 'Rook',
                        'q': 'Queen',
                        'n': 'Knight',
                        'b': 'Bishop',
                      }[m.promotion!.name]!,
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
      if (choice == null || !mounted || game.fen != widget.game.fen) return;
      move = choice;
    }
    if (move.captured == null) {
      HapticFeedback.selectionClick();
    } else {
      HapticFeedback.mediumImpact();
    }
    widget.onMove?.call(uci(move));
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final destinations = selected == null
        ? <String>{}
        : game
              .generate_moves()
              .where((m) => m.fromAlgebraic == selected)
              .map((m) => m.toAlgebraic)
              .toSet();
    final last = widget.last;
    return ValueListenableBuilder<int>(
      valueListenable: boardPalette,
      builder: (_, i, _) {
        final (_, lightTile, darkTile) = palettes[i];
        return RepaintBoundary(
          child: AspectRatio(
            aspectRatio: 1,
            child: LayoutBuilder(
              builder: (context, box) {
                final size = box.maxWidth / 8;
                String? hit(Offset p) => box.biggest.contains(p)
                    ? square(index((p.dy ~/ size) * 8 + (p.dx ~/ size)))
                    : null;
                Widget tile(int i) {
                  final sq = square(index(i));
                  final light = (i % 8 + i ~/ 8).isEven;
                  final label = TextStyle(
                    fontSize: size * .217,
                    fontWeight: FontWeight.w800,
                    color: light ? const Color(0xff426959) : lightTile,
                  );
                  final target = destinations.contains(sq);
                  final piece = game.get(sq);
                  final focus = selected == sq || widget.hint == sq;
                  final check =
                      piece?.type == c.PieceType.KING &&
                      piece?.color == game.turn &&
                      game.in_check;
                  return Positioned(
                    left: i % 8 * size,
                    top: i ~/ 8 * size,
                    width: size + .2,
                    height: size + .2,
                    child: Semantics(
                      label:
                          '$sq ${piece == null ? "empty" : "${piece.color == c.Color.WHITE ? "white" : "black"} ${piece.type.name}"}',
                      button: widget.onMove != null,
                      onTap: widget.onMove == null ? null : () => tap(sq),
                      child: ColoredBox(
                        color: check
                            ? const Color(0xffe28d78)
                            : focus
                            ? const Color(0xfff3c963)
                            : last?.contains(sq) == true
                            ? (light
                                  ? const Color(0xffe9e9a1)
                                  : const Color(0xffb5c569))
                            : light
                            ? lightTile
                            : darkTile,
                        child: Stack(
                          children: [
                            if (i % 8 == 0)
                              Positioned(
                                left: 2,
                                top: 0,
                                child: Text(sq[1], style: label),
                              ),
                            if (i >= 56)
                              Positioned(
                                right: 2,
                                bottom: 0,
                                child: Text(sq[0], style: label),
                              ),
                            if (target)
                              Center(
                                child: Container(
                                  width: piece == null
                                      ? size * .28
                                      : size * .96,
                                  height: piece == null
                                      ? size * .28
                                      : size * .96,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: piece == null
                                        ? Colors.black26
                                        : null,
                                    border: piece == null
                                        ? null
                                        : Border.all(
                                            width: 4,
                                            color: Colors.black26,
                                          ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                Widget image(c.Piece p) => Image.asset(
                  'assets/pieces/${p.color == c.Color.WHITE ? "w" : "b"}${p.type.name.toUpperCase()}.png',
                  width: size * .9,
                  height: size * .9,
                  excludeFromSemantics: true,
                );
                Widget man(int i, c.Piece p) {
                  final sq = square(index(i));
                  final moving = last != null && last.substring(2, 4) == sq;
                  final from = moving
                      ? index(
                          List.generate(
                            64,
                            square,
                          ).indexOf(last.substring(0, 2)),
                        )
                      : i;
                  return Positioned(
                    left: i % 8 * size,
                    top: i ~/ 8 * size,
                    width: size,
                    height: size,
                    child: IgnorePointer(
                      child: TweenAnimationBuilder<Offset>(
                        key: ValueKey('$sq-${moving ? last : ""}'),
                        tween: Tween(
                          begin: Offset(
                            (from % 8 - i % 8) * size,
                            (from ~/ 8 - i ~/ 8) * size,
                          ),
                          end: Offset.zero,
                        ),
                        duration: const Duration(milliseconds: 135),
                        curve: Curves.easeOutCubic,
                        builder: (_, value, child) =>
                            Transform.translate(offset: value, child: child),
                        child: Center(child: image(p)),
                      ),
                    ),
                  );
                }

                return ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (d) {
                      final sq = hit(d.localPosition);
                      if (sq != null) tap(sq);
                    },
                    onPanDown: (d) {
                      final sq = hit(d.localPosition);
                      _origin = null;
                      if (widget.onMove != null && sq != null) {
                        if (game.get(sq)?.color == game.turn) {
                          _origin = sq;
                        } else {
                          _origin = null;
                        }
                      }
                    },
                    onPanUpdate: (d) {
                      if (_origin != null && widget.onMove != null) {
                        setState(() {
                          selected = _origin;
                          drag = d.localPosition;
                        });
                      }
                    },
                    onPanCancel: () {
                      if (drag != null) setState(() => drag = null);
                    },
                    onPanEnd: (_) {
                      if (drag == null) return;
                      final sq = hit(drag!);
                      setState(() => drag = null);
                      if (sq != null && sq != selected) tap(sq);
                    },
                    child: Stack(
                      children: [
                        for (int i = 0; i < 64; i++) tile(i),
                        for (int i = 0; i < 64; i++)
                          if (selected != square(index(i)) || drag == null)
                            if (game.get(square(index(i))) case final c.Piece p)
                              man(i, p),
                        if (drag != null && selected != null)
                          Positioned(
                            left: drag!.dx - size * .45,
                            top: drag!.dy - size * .6,
                            child: image(game.get(selected!)!),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  String? _origin;
}
