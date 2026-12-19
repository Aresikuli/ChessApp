import 'package:chess/chess.dart' show Chess;
import 'package:flutter/material.dart';
import '../domain/position.dart';
import '../data/trainer.dart';
import '../engine/stockfish.dart';
import 'common.dart';
import 'board.dart';
import 'practice.dart';

Future<void> configure(BuildContext context, Trainer model) async {
  bool white = model.game?['white'] ?? true;
  int elo = model.game?['elo'] ?? 1200;
  Style style = Style.values.byName(model.game?['style'] ?? 'solid');
  final start = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => Reading([
        gap,
        const Text('Bot game', style: heading),
        gap,
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('White')),
            ButtonSegment(value: false, label: Text('Black')),
          ],
          selected: {white},
          onSelectionChanged: (v) => update(() => white = v.first),
        ),
        gap,
        Text('Target Elo  ·  $elo', style: strong),
        Slider(
          min: 800,
          max: 2200,
          divisions: 7,
          value: elo.toDouble(),
          onChanged: (v) => update(() => elo = v.round()),
        ),
        for (final item in Style.values)
          RadioListTile<Style>(
            value: item,
            groupValue: style,
            title: Text(item.label),
            onChanged: (v) => update(() => style = item),
          ),
        gap,
        ActionButton('Start game', () => Navigator.pop(context, true)),
      ]),
    ),
  );
  if (start == true && context.mounted) {
    openPage(context, BotGame(model, white: white, style: style, elo: elo));
  }
}

class BotGame extends StatefulWidget {
  const BotGame(
    this.model, {
    super.key,
    this.resume = false,
    this.white = true,
    this.elo = 1200,
    this.style = Style.solid,
  });
  final Trainer model;
  final bool white, resume;
  final int elo;
  final Style style;
  @override
  State<BotGame> createState() => _BotGameState();
}

class _BotGameState extends State<BotGame> {
  final board = Chess();
  late final Map<String, dynamic> saved = widget.resume
      ? widget.model.game!
      : {};
  late final int id = saved['id'] ?? DateTime.now().microsecondsSinceEpoch;
  late final bool white = saved['white'] ?? widget.white;
  late final Style style = Style.values.byName(
    saved['style'] ?? widget.style.name,
  );
  late final int elo = saved['elo'] ?? widget.elo;
  late final List<String> moves = List<String>.from(saved['moves'] ?? []);
  late String? result = saved['result'];
  late bool analyzed = saved['analyzed'] ?? false;
  bool busy = true, failed = false;
  int progress = 0;
  final notation = <String>[];

  @override
  void initState() {
    super.initState();
    for (final m in moves) {
      notation.add(board.san(m));
      board.play(m);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) run();
    });
  }

  Map<String, dynamic> snapshot() => {
    'id': id,
    'moves': List<String>.of(moves),
    'white': white,
    'style': style.name,
    'elo': elo,
    'result': result,
    'analyzed': analyzed,
  };
  void push(String move) {
    notation.add(board.san(move));
    board.play(move);
    moves.add(move);
    result = board.outcome;
  }

  // Reuse cached SAN so checkpointing does not replay the game on every ply.
  String get pgn => [
    for (int i = 0; i < notation.length; i++)
      '${i.isEven ? "${i ~/ 2 + 1}. " : ""}${notation[i]}',
  ].join(' ');
  Future<void> persist() => widget.model.checkpoint(snapshot(), pgn);

  Future<void> run({String? move, bool resign = false}) async {
    if (!mounted) return;
    setState(() {
      failed = false;
      busy = true;
      if (move != null) push(move);
      if (resign) result = 'Resigned';
    });
    try {
      await persist();
      if (!mounted) return;
      if (result == null && board.white != white) {
        final reply = await widget.model.engine.reply(board, moves, elo, style);
        if (!mounted) return;
        setState(() => push(reply));
        await persist();
      }
      if (result != null && !analyzed && mounted) {
        final errors = await widget.model.engine.analyze(id, moves, white, (n) {
          if (mounted) setState(() => progress = n);
        });
        await widget.model.store.saveGame(
          {...snapshot(), 'analyzed': true},
          pgn,
          errors: errors,
        );
        await widget.model.refresh();
        analyzed = true;
      }
    } catch (e) {
      debugPrint('Game error: $e');
      failed = true;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final errors = widget.model.pool.where((d) => d.id.startsWith('game-$id-'));
    final thinking = board.white != white;
    return Scaffold(
      appBar: AppBar(title: const Text('Bot game')),
      body: Reading([
        Text(
          'STOCKFISH 17.1   /   $elo   /   ${style.label.toUpperCase()}',
          style: small,
        ),
        gap,
        Text(
          result ??
              (thinking
                  ? 'Stockfish to move'
                  : board.in_check
                  ? 'You’re in check'
                  : 'Your move'),
          style: heading,
        ),
        gap,
        Board(
          board,
          onMove: busy || thinking || failed || result != null
              ? null
              : (m) => run(move: m),
          last: moves.lastOrNull,
          flipped: !white,
        ),
        gap,
        if (notation.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: Text(
              [
                for (int i = 0; i < notation.length; i++)
                  '${i.isEven ? "${i ~/ 2 + 1}. " : ""}${notation[i]}',
              ].join('   '),
              style: strong,
            ),
          ),
        gap,
        if (failed) ...[
          const Text(
            'Could not complete the local game operation.',
            style: subtitle,
          ),
          ActionButton('Retry', run),
        ] else if (result != null && !analyzed) ...[
          const Text('Checking your moves…', style: subtitle),
          gap,
          LinearProgressIndicator(
            value: moves.isEmpty ? null : progress / moves.length,
          ),
        ] else if (result != null) ...[
          Text(
            errors.isEmpty
                ? 'No major mistakes found.'
                : 'Turning points · added to reviews',
            style: strong,
          ),
          for (final d in errors)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Panel(
                ListTile(
                  title: Text(d.theme),
                  subtitle: Text(d.note),
                  trailing: const Icon(Icons.play_arrow_rounded, color: forest),
                  onTap: () =>
                      openPage(context, Practice(widget.model, d, pool: [d])),
                ),
              ),
            ),
          gap,
          ActionButton('Back to training', () => Navigator.pop(context)),
        ] else ...[
          if (busy) const LinearProgressIndicator(),
          Text(
            'Playing as ${white ? "White" : "Black"} · Game saved on this device',
            style: subtitle,
          ),
          TextButton.icon(
            onPressed: busy
                ? null
                : () async {
                    final yes = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('End game and analyze?'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Keep playing'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Resign'),
                          ),
                        ],
                      ),
                    );
                    if (yes == true && mounted) run(resign: true);
                  },
            icon: const Icon(Icons.flag_outlined),
            label: const Text('Resign & analyze'),
          ),
        ],
      ]),
    );
  }
}
