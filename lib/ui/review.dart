import 'package:chess/chess.dart' show Chess;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/review.dart';
import '../domain/position.dart';
import '../domain/training.dart';
import '../data/trainer.dart';
import 'board.dart';
import 'common.dart';
import 'practice.dart';

class Library extends StatefulWidget {
  const Library(this.model, {super.key});
  final Trainer model;
  @override
  State<Library> createState() => _LibraryState();
}

class _LibraryState extends State<Library> {
  final input = TextEditingController();
  late var saved = widget.model.store.archive();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> open([Map<String, dynamic>? item]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final game = await compute(
        parseGame,
        (item?['pgn'] ?? input.text) as String,
      );
      if (!mounted) return;
      final int id = item?['id'] ?? DateTime.now().microsecondsSinceEpoch;
      final Map<String, dynamic> data = item?['data'] ?? {};
      // A bot game may have continued after its last position was analyzed.
      for (int i = 0; i < game.moves.length; i++) {
        if (data['$i']?['played'] == null) data.remove('$i');
      }
      if (item == null) {
        await widget.model.store.saveReview(id, game.pgn, data);
        if (mounted) input.clear();
      }
      if (!mounted) return;
      FocusScope.of(context).unfocus();
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => Analysis(widget.model, game, id, data),
        ),
      );
      if (mounted) saved = widget.model.store.archive();
    } catch (e) {
      error = e.toString().split('\n').first;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Reading([
    gap,
    const Text('Game review', style: heading),
    gap,
    const Text(
      'Paste a single PGN, SAN or UCI move list, or a FEN position. Only the main line is imported.',
      style: subtitle,
    ),
    gap,
    TextField(
      controller: input,
      minLines: 3,
      maxLines: 7,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: TextInputType.multiline,
      decoration: InputDecoration(
        hintText: '1. e4 e5 2. Nf3 Nc6 3. Bb5 a6',
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        errorText: error,
        errorMaxLines: 4,
      ),
    ),
    gap,
    ActionButton(
      busy ? 'Opening…' : 'Save & review',
      busy ? null : () => open(),
    ),
    gap,
    const Text('ON THIS DEVICE', style: small),
    gap,
    FutureBuilder(
      future: saved,
      builder: (_, snapshot) {
        if (snapshot.hasError) return const Text('Cannot load saved games.');
        if (!snapshot.hasData) return const LinearProgressIndicator();
        if (snapshot.data!.isEmpty) {
          return const Text(
            'Your imports and bot games will appear here.',
            style: subtitle,
          );
        }
        return Column(
          children: [
            for (final item in snapshot.data!)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  ListTile(
                    leading: const Icon(Icons.history, color: forest),
                    title: Text(
                      RegExp(
                            r'^\[Event "(.+)"\]',
                          ).firstMatch(item['pgn'])?.group(1) ??
                          'Bot game',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      (item['pgn'] as String).split('\n').last,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: busy ? null : () => open(item),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  ]);
}

class Analysis extends StatefulWidget {
  const Analysis(this.model, this.game, this.id, this.data, {super.key});
  final Trainer model;
  final Replay game;
  final int id;
  final Map<String, dynamic> data;
  @override
  State<Analysis> createState() => _AnalysisState();
}

class _AnalysisState extends State<Analysis> {
  Replay get game => widget.game;
  int ply = 0;
  bool flipped = false, busy = false, cancel = false, deep = false;
  int scanned = 0;
  String? error;
  final branch = <String>[];
  Map<String, dynamic>? trial;
  String get base => game.positions[ply];
  Chess get board {
    final b = Chess.fromFEN(base);
    for (final move in branch) {
      b.play(move);
    }
    return b;
  }

  Map<String, dynamic>? get info =>
      branch.isEmpty ? widget.data['$ply'] : trial;
  Future<void> save() =>
      widget.model.store.saveReview(widget.id, game.pgn, widget.data);
  final boardKey = GlobalKey();
  void jump(int n) {
    go(n);
    Scrollable.ensureVisible(
      boardKey.currentContext!,
      duration: const Duration(milliseconds: 200),
    );
  }

  void go(int n) => setState(() {
    ply = n;
    branch.clear();
    trial = null;
    error = null;
  });
  bool spar = false;
  Future<void> play(String m) async {
    tryMoves([m]);
    if (!spar || board.outcome != null) return;
    setState(() {
      busy = true;
      scanned = 0;
      cancel = false;
    });
    try {
      final lines = await widget.model.engine.search(
        board.fen,
        ms: 450,
        depth: 15,
      );
      if (mounted && !cancel) tryMoves([lines.first.move]);
    } catch (_) {
      error = 'Could not find a reply.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void tryMoves(Iterable<String> moves) => setState(() {
    branch.addAll(moves);
    trial = null;
    error = null;
  });
  Future<void> analyze(bool all) async {
    setState(() {
      busy = true;
      cancel = false;
      error = null;
      scanned = 0;
    });
    try {
      if (branch.isNotEmpty && !all) {
        final report = await inspectMove(
          widget.model.engine,
          board.fen,
          null,
          deep,
        );
        if (mounted) trial = report;
        return;
      }
      for (
        int i = all ? 0 : ply;
        i < (all ? game.moves.length : ply + 1);
        i++
      ) {
        if (!mounted || cancel) break;
        final prev = widget.data['$i'];
        if (!all || prev == null || deep && prev['deep'] != true) {
          final report = await inspectMove(
            widget.model.engine,
            game.positions[i],
            i < game.moves.length ? game.moves[i] : null,
            deep,
          );
          widget.data['$i'] = report;
          await save();
        }
        if (mounted) setState(() => scanned = i + 1);
      }
    } catch (e) {
      error = 'Analysis paused. Try again to continue.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> note() async {
    final key = 'note$ply';
    final text = TextEditingController(text: widget.data[key]);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Position note'),
        content: TextField(controller: text, autofocus: true, maxLines: 4),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, text.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != null && mounted) {
      setState(() => widget.data[key] = result);
      await save();
    }
  }

  Future<void> drill(String move, String fen, [int? index]) async {
    final d = Drill(
      'game-review-${widget.id}-${index ?? ply}-${branch.join()}-$move',
      Skill.calculation,
      'Game review',
      widget.model.state.rating(Skill.calculation).value.round(),
      fen,
      [move],
      'Find the strongest continuation.',
      'Stockfish recommends ${variation(fen, [move])}. Compare the forcing replies.',
    );
    await widget.model.store.addDrill(d);
    await widget.model.refresh();
    if (mounted) openPage(context, Practice(widget.model, d, pool: [d]));
  }

  @override
  Widget build(BuildContext context) {
    final b = board;
    final report = info;
    final total = game.moves.length;
    final ended = b.outcome;
    final current = branch.isEmpty && ply < total;
    final entries = [
      for (int i = 0; i < total; i++)
        if (widget.data['$i'] != null) i,
    ];
    final errors =
        entries.where((i) => widget.data['$i']['loss'] >= 40).toList()..sort(
          (a, b) => (widget.data['$b']['loss'] as int).compareTo(
            widget.data['$a']['loss'],
          ),
        );
    Widget arrow(IconData icon, String name, int n) => IconButton(
      tooltip: name,
      onPressed: busy || n < 0 || n > total ? null : () => go(n),
      icon: Icon(icon),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(game.title),
        actions: [
          if (branch.isEmpty)
            IconButton(
              tooltip: 'Bookmark position',
              onPressed: busy
                  ? null
                  : () async {
                      setState(
                        () => widget.data['pin$ply'] =
                            widget.data['pin$ply'] != true,
                      );
                      await save();
                    },
              icon: Icon(
                widget.data['pin$ply'] == true
                    ? Icons.bookmark
                    : Icons.bookmark_border,
              ),
            ),
          IconButton(
            tooltip: 'Flip board',
            onPressed: () => setState(() => flipped = !flipped),
            icon: const Icon(Icons.flip_camera_android_outlined),
          ),
          PopupMenuButton<String>(
            onSelected: (value) async {
              await Clipboard.setData(
                ClipboardData(
                  text: value == 'FEN'
                      ? b.fen
                      : value == 'annotated PGN'
                      ? game.annotated(widget.data)
                      : game.pgn,
                ),
              );
              if (context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text('$value copied')));
              }
            },
            itemBuilder: (_) => [
              for (final t in ['PGN', 'annotated PGN', 'FEN'])
                PopupMenuItem(value: t, child: Text('Copy $t')),
            ],
          ),
        ],
      ),
      body: Reading([
        Row(
          children: [
            Expanded(
              child: Text(
                ended ?? '${b.white ? "White" : "Black"} to move',
                style: strong,
              ),
            ),
            if (report != null)
              Text('White  ${evaluation(report['eval'])}', style: strong),
          ],
        ),
        gap,
        Board(
          b,
          key: boardKey,
          onMove: busy || ended != null ? null : play,
          flipped: flipped,
          last: branch.lastOrNull ?? (ply > 0 ? game.moves[ply - 1] : null),
        ),
        if (branch.isNotEmpty) ...[
          gap,
          Text('Variation  ·  ${variation(base, branch)}', style: strong),
          Wrap(
            children: [
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        branch.removeLast();
                        trial = null;
                      }),
                child: const Text('Undo'),
              ),
              TextButton(
                onPressed: busy ? null : () => go(ply),
                child: const Text('Return to game'),
              ),
            ],
          ),
        ] else ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              arrow(Icons.first_page, 'Start', 0),
              arrow(Icons.chevron_left, 'Previous', ply - 1),
              Text('$ply / $total', style: strong),
              arrow(Icons.chevron_right, 'Next', ply + 1),
              arrow(Icons.last_page, 'End', total),
            ],
          ),
          if (total > 0)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (int i = 0; i < total; i++)
                    TextButton(
                      style: TextButton.styleFrom(
                        backgroundColor: i == ply ? wash : null,
                      ),
                      onPressed: busy ? null : () => go(i),
                      child: Text(game.labels[i]),
                    ),
                ],
              ),
            ),
          if (current)
            Text(
              'Played  ·  ${game.labels[ply]}${report == null ? "" : "   ·   ${grade(report['loss'])}  (${evaluation(report['played'])})"}',
              style: strong,
            ),
          if ((widget.data['note$ply'] ?? '').isNotEmpty)
            Text(widget.data['note$ply'], style: subtitle),
        ],
        if (error != null) Text(error!),
        if (busy) ...[
          gap,
          LinearProgressIndicator(value: scanned == 0 ? null : scanned / total),
          TextButton(
            onPressed: () => setState(() => cancel = true),
            child: Text(cancel ? 'Stopping…' : 'Stop analysis'),
          ),
        ] else ...[
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              FilterChip(
                label: const Text('Deep'),
                selected: deep,
                onSelected: (v) => setState(() => deep = v),
              ),
              if (ended == null)
                FilterChip(
                  label: const Text('Bot replies'),
                  selected: spar,
                  onSelected: (v) => setState(() => spar = v),
                ),
              if (branch.isEmpty)
                TextButton.icon(
                  onPressed: note,
                  icon: const Icon(Icons.edit_note),
                  label: const Text('Notes'),
                ),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              if (ended == null)
                FilledButton(
                  onPressed: () => analyze(false),
                  child: const Text('Analyze position'),
                ),
              if (total > 0 && branch.isEmpty)
                OutlinedButton(
                  onPressed: () => analyze(true),
                  child: const Text('Scan game'),
                ),
            ],
          ),
        ],
        if (report != null) ...[
          gap,
          Text(
            'STOCKFISH  ·  ${report['deep'] ? "DEEP" : "QUICK"}  ·  WHITE SCORE',
            style: small,
          ),
          for (final line in report['lines'])
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                variation(b.fen, List<String>.from(line.skip(1))),
                style: strong,
              ),
              leading: Text(evaluation(line.first), style: subtitle),
              trailing: const Icon(Icons.play_arrow),
              onTap: busy
                  ? null
                  : () => tryMoves(List<String>.from(line.skip(1))),
            ),
          ActionButton(
            'Practice best move',
            busy ? null : () => drill(report['lines'][0][1], b.fen),
          ),
        ],
        if (branch.isEmpty &&
            widget.data.keys.any(
              (key) => key.startsWith('pin') && widget.data[key] == true,
            )) ...[
          gap,
          const Text('BOOKMARKS', style: small),
          Wrap(
            spacing: 8,
            children: [
              for (int i = 0; i <= total; i++)
                if (widget.data['pin$i'] == true)
                  ActionChip(
                    label: Text(i == total ? 'End' : game.labels[i]),
                    onPressed: busy ? null : () => jump(i),
                  ),
            ],
          ),
        ],
        if (entries.isNotEmpty && branch.isEmpty) ...[
          gap,
          const Text('GAME BALANCE  ·  AFTER EACH MOVE', style: small),
          gap,
          LayoutBuilder(
            builder: (_, box) => GestureDetector(
              onTapUp: busy
                  ? null
                  : (d) {
                      final w = box.maxWidth;
                      jump(
                        ((d.localPosition.dx / w) * total).floor().clamp(
                          0,
                          total - 1,
                        ),
                      );
                    },
              child: CustomPaint(
                size: const Size(double.infinity, 86),
                painter: Balance([
                  for (int i = 0; i < total; i++) widget.data['$i']?['played'],
                ], ply),
              ),
            ),
          ),
          Text(
            '${entries.length} of $total plies scanned · White above, Black below',
            style: subtitle,
          ),
          gap,
          const Text('TURNING POINTS', style: small),
          if (errors.isEmpty)
            const Text('No major swings in the moves scanned.'),
          for (final i in errors)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${game.positions[i].contains(" w ") ? "White" : "Black"} · ${game.labels[i]}',
              ),
              subtitle: Text(
                '${grade(widget.data['$i']['loss'])} · ${evaluation(widget.data['$i']['eval'])} → ${evaluation(widget.data['$i']['played'])}',
              ),
              trailing: IconButton(
                tooltip: 'Retry this position',
                icon: const Icon(Icons.replay),
                onPressed: busy
                    ? null
                    : () => drill(
                        widget.data['$i']['lines'][0][1],
                        game.positions[i],
                        i,
                      ),
              ),
              onTap: busy ? null : () => jump(i),
            ),
        ],
      ]),
    );
  }
}

class Balance extends CustomPainter {
  Balance(this.values, this.ply);
  final List<int?> values;
  final int ply;
  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2, w = size.width / values.length;
    final paint = Paint()..color = edge;
    canvas.drawRect(Offset.zero & size, paint);
    for (int i = 0; i < values.length; i++) {
      final value = values[i];
      if (value == null) continue;
      paint.color = value >= 0 ? forest : const Color(0xff6756a2);
      canvas.drawRect(
        Rect.fromPoints(
          Offset(i * w, mid),
          Offset((i + 1) * w, mid - mid * value.clamp(-500, 500) / 500),
        ),
        paint,
      );
    }
    paint
      ..color = const Color(0xffc47555)
      ..strokeWidth = 2;
    canvas.drawLine(
      Offset((ply + .5) * w, 0),
      Offset((ply + .5) * w, size.height),
      paint,
    );
  }

  @override
  bool shouldRepaint(Balance old) => true;
}
