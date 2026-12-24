import 'package:chess/chess.dart' show Chess, PieceType;
import 'package:flutter/material.dart' hide Color;
import '../domain/position.dart';
import '../domain/training.dart';
import '../data/trainer.dart';
import 'board.dart';
import 'common.dart';

class Practice extends StatefulWidget {
  const Practice(
    this.model,
    this.drill, {
    super.key,
    this.initial,
    this.pool,
    this.reviews = false,
    this.lesson = false,
    this.course = false,
    this.combinations = false,
  });
  final Trainer model;
  final Drill drill;
  final String? initial;
  final List<Drill>? pool;
  final bool reviews, lesson, course, combinations;
  @override
  State<Practice> createState() => _PracticeState();
}

class _PracticeState extends State<Practice> {
  late Drill d = widget.drill;
  late Chess game = Chess.fromFEN(d.fen);
  int ply = 0;
  String? alternateMate;
  bool busy = false, marked = false, finished = false, shown = false;
  String? feedback, hint;
  late bool guide = widget.lesson;
  int stage = 0;
  @override
  void initState() {
    super.initState();
    if (widget.initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) move(widget.initial!);
      });
    }
  }

  Future<void> mark(bool correct) async {
    if (marked) return;
    marked = true;
    await widget.model.record(d, correct);
  }

  String explain(String input) {
    if (d.skill != Skill.openings) return 'Try another move. ${d.note}';
    final piece = game.get(input.substring(0, 2))!;
    final from = input.substring(0, 2);
    final back = game.white ? '1' : '8';
    if (piece.type == PieceType.QUEEN) {
      return 'An early queen move can give your opponent a developing move with tempo. ${d.note}';
    }
    if ([PieceType.KNIGHT, PieceType.BISHOP].contains(piece.type) &&
        from[1] != back &&
        d.line[ply].substring(0, 2) != from) {
      return 'Moving a developed piece again can slow development. ${d.note}';
    }
    return 'Outside this repertoire. ${d.note}';
  }

  Future<void> move(String input) async {
    if (busy || finished || guide) return;
    setState(() {
      busy = true;
      feedback = null;
      hint = null;
    });
    if (input != d.line[ply] && game.san(input).endsWith('#')) {
      // Tactical positions can have several equivalent mating moves.
      game.play(input);
      alternateMate = input;
      finished = true;
      await mark(true);
    } else if (input != d.line[ply]) {
      feedback = explain(input);
      await mark(false);
    } else {
      game.play(input);
      ply++;
      if (ply == d.line.length) {
        finished = true;
        await mark(true);
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 450));
        if (!mounted) return;
        game.play(d.line[ply++]);
      }
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> showLine() async {
    setState(() {
      busy = true;
      feedback = null;
      hint = null;
      game = Chess.fromFEN(d.fen);
      ply = 0;
    });
    if (!guide) await mark(false);
    for (final m in d.line) {
      await Future<void>.delayed(const Duration(milliseconds: 550));
      if (!mounted) return;
      setState(() {
        game.play(m);
        ply++;
      });
    }
    if (mounted) {
      setState(() {
        busy = false;
        finished = true;
        shown = true;
      });
    }
  }

  void reset(Drill next, {bool retry = false}) {
    setState(() {
      d = next;
      alternateMate = null;
      game = Chess.fromFEN(d.fen);
      ply = 0;
      feedback = null;
      hint = null;
      busy = false;
      finished = false;
      shown = false;
      guide = false;
      if (!retry) marked = false;
    });
  }

  Drill? following() {
    if (widget.course) {
      final items = widget.pool!;
      final n = items.indexOf(d) + 1;
      return n < items.length ? items[n] : null;
    }
    if (widget.combinations) return widget.model.next(widget.model.advanced);
    return widget.reviews
        ? widget.model.due.firstOrNull
        : widget.model.next(widget.pool);
  }

  void advance() {
    if (widget.lesson) {
      if (guide) {
        stage = 1;
        reset(d);
        return;
      }
      if (stage == 1) {
        stage = 2;
        reset(widget.pool!.firstWhere((item) => item.id != d.id));
        return;
      }
      Navigator.pop(context);
      return;
    }
    final next = following();
    if (next == null || next.id == d.id) {
      Navigator.pop(context);
      return;
    }
    reset(next);
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.course
        ? (widget.pool!.last == d
              ? 'Recall · 4 / 4'
              : 'Decision ${widget.pool!.indexOf(d) + 1} / 3')
        : widget.lesson
        ? ['Guided example', 'Active practice', 'Mastery check'][stage]
        : widget.reviews
        ? 'Due reviews'
        : 'Practice';
    final next = following();
    final end = next == null || next.id == d.id;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Reading([
        DrillTitle(d, game.white),
        gap,
        Board(
          game,
          hint: hint,
          flipped: d.fen.contains(' b '),
          last: alternateMate ?? (ply == 0 ? null : d.line[ply - 1]),
          onMove: busy || finished || guide ? null : move,
        ),
        gap,
        if (ply > 0 || alternateMate != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              variation(d.fen, [...d.line.take(ply), ?alternateMate]),
              style: strong,
            ),
          ),
        if (guide || finished || feedback != null)
          Panel(
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    guide
                        ? 'Key idea'
                        : finished
                        ? shown
                              ? 'Solution'
                              : 'Line complete'
                        : 'Review in 10 minutes',
                    style: strong,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    alternateMate == null
                        ? feedback ?? d.note
                        : "Checkmate. Your line also wins.",
                    style: subtitle,
                  ),
                ],
              ),
            ),
            color: wash,
          )
        else
          Text(d.prompt, style: strong),
        gap,
        if (!busy) ...[
          if (finished) ...[
            if (!guide && shown)
              ActionButton('Try again', () => reset(d, retry: true)),
            if (!shown || guide)
              ActionButton(
                widget.lesson
                    ? [
                        'Try it yourself',
                        'Start mastery check',
                        'Finish lesson',
                      ][stage]
                    : end
                    ? 'Finish'
                    : widget.course
                    ? (next == widget.pool!.last
                          ? 'Start recall'
                          : 'Next decision')
                    : 'Next drill',
                advance,
              ),
            if (shown && !guide)
              TextButton(onPressed: advance, child: const Text('Continue')),
          ] else if (guide)
            ActionButton(
              'Play example',
              showLine,
              icon: Icons.play_arrow_rounded,
            )
          else ...[
            if (feedback != null)
              ActionButton(
                'Retry from start',
                () => reset(d, retry: true),
                icon: Icons.refresh,
              ),
            if (feedback == null && hint == null)
              TextButton.icon(
                icon: const Icon(Icons.lightbulb_outline),
                label: const Text('Hint · reveal piece & schedule review'),
                onPressed: () async {
                  setState(() {
                    busy = true;
                    hint = d.line[ply].substring(0, 2);
                  });
                  await mark(false);
                  if (mounted) setState(() => busy = false);
                },
              ),
            if (hint != null)
              Text('Look for a move from $hint.', style: strong),
            TextButton(
              onPressed: showLine,
              child: const Text('Show solution & schedule review'),
            ),
          ],
        ] else
          const LinearProgressIndicator(),
      ]),
    );
  }
}
