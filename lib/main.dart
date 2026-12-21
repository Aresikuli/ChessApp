import 'ui/review.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:chess/chess.dart' show Chess;
import 'data/trainer.dart';
import 'domain/position.dart';
import 'ui/board.dart';
import 'ui/bot.dart';
import 'ui/common.dart';
import 'ui/practice.dart';
import 'ui/study.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Quiet Chess',
      'Stockfish',
      'Chess pieces',
    ], await rootBundle.loadString('assets/notices.txt'));
  });
  runApp(
    Startup(() async {
      final trainer = await Trainer.open();
      boardPalette.value = await trainer.store.palette();
      if (trainer.generated.isEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          trainer.generate();
        });
      }
      return trainer;
    }),
  );
}

class Startup extends StatefulWidget {
  const Startup(this.open, {super.key});
  final Future<Trainer> Function() open;
  @override
  State<Startup> createState() => _StartupState();
}

class _StartupState extends State<Startup> {
  late Future<Trainer> loading = widget.open();
  @override
  Widget build(BuildContext context) => FutureBuilder<Trainer>(
    future: loading,
    builder: (context, snapshot) {
      if (snapshot.hasData) return QuietChess(snapshot.requireData);
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: paper,
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Quiet Chess', style: heading),
                  gap,
                  if (snapshot.hasError) ...[
                    const Text(
                      'Could not open your local training data.',
                      style: strong,
                    ),
                    gap,
                    SelectableText(snapshot.error.toString()),
                    gap,
                    FilledButton(
                      onPressed: () => setState(() {
                        loading = widget.open();
                      }),
                      child: const Text('Retry'),
                    ),
                  ] else
                    const CircularProgressIndicator(color: forest),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class QuietChess extends StatelessWidget {
  const QuietChess(this.model, {super.key});
  final Trainer model;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Quiet Chess',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: paper,
      colorScheme: ColorScheme.fromSeed(
        seedColor: forest,
        primary: forest,
        onSurface: ink,
        surface: paper,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: paper,
        centerTitle: false,
        titleTextStyle: strong,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        height: 68,
        backgroundColor: Colors.white,
        indicatorColor: wash,
        labelTextStyle: WidgetStatePropertyAll(
          TextStyle(color: ink, fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 56),
          textStyle: const TextStyle(
            fontFamily: "Roboto",
            fontWeight: FontWeight.w600,
            fontSize: 16,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    ),
    home: Shell(model),
  );
}

class Shell extends StatefulWidget {
  const Shell(this.model, {super.key});
  final Trainer model;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int page = 0;
  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    return Scaffold(
      bottomNavigationBar: NavigationBar(
        selectedIndex: page,
        onDestinationSelected: (i) => setState(() => page = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.grid_view_rounded),
            label: 'Train',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_stories_outlined),
            label: 'Study',
          ),
          NavigationDestination(
            icon: Icon(Icons.manage_search),
            label: 'Review',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_rounded),
            label: 'Insights',
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: model,
        builder: (_, _) => switch (page) {
          1 => Study(model),
          2 => Library(model),
          3 => Insights(model),
          _ => Home(model),
        },
      ),
    );
  }
}

class Home extends StatelessWidget {
  const Home(this.model, {super.key});
  final Trainer model;
  @override
  Widget build(BuildContext context) {
    final due = model.due;
    final d = model.next();
    final board = d == null ? null : Chess.fromFEN(d.fen);
    final resume = model.game != null && model.game?['result'] == null;
    final pending =
        model.game?['result'] != null && model.game?['analyzed'] == false;
    void play([String? input]) {
      if (d != null) {
        openPage(
          context,
          Practice(model, d, initial: input, reviews: due.isNotEmpty),
        );
      }
    }

    return Reading([
      Row(
        children: [
          Container(
            width: 38,
            height: 38,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: forest,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Image.asset('assets/pieces/wN.png'),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Quiet Chess', style: heading.copyWith(fontSize: 21)),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(
              backgroundColor: wash,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: () {
              if (due.isNotEmpty) {
                play();
                return;
              }
              final pending =
                  model.state.reviews.values
                      .where((r) => !r.mastered)
                      .map((r) => r.due)
                      .toList()
                    ..sort();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    pending.isEmpty
                        ? 'No reviews due. Missed drills will appear here.'
                        : 'Next review in ${pending.first.difference(DateTime.now()).inMinutes + 1} minutes.',
                  ),
                ),
              );
            },
            icon: const Icon(Icons.history_rounded, size: 19),
            label: Text('Due reviews  ${due.length}'),
          ),
        ],
      ),
      const SizedBox(height: 24),
      if (d != null && board != null) ...[
        DrillTitle(d, board.white, review: due.isNotEmpty),
        gap,
        Board(board, onMove: play, flipped: !board.white),
        gap,
        ActionButton(
          due.isNotEmpty ? 'Start due review' : 'Recommended next drill',
          play,
        ),
      ] else
        const Text(
          'Your next drills are scheduled. Use Study for more practice.',
          style: strong,
        ),
      const SizedBox(height: 12),
      Panel(
        ListTile(
          contentPadding: const EdgeInsets.only(left: 16, right: 8),
          leading: const Icon(
            Icons.smart_toy_outlined,
            color: forest,
            size: 26,
          ),
          title: Text(
            resume
                ? 'Resume bot game'
                : pending
                ? 'Resume analysis'
                : 'Quick bot game',
            style: strong,
          ),
          subtitle: Text(
            resume || pending
                ? 'Stockfish · ${model.game!['elo']}'
                : 'White  ·  1200  ·  Solid',
            style: subtitle,
          ),
          onTap: () =>
              openPage(context, BotGame(model, resume: resume || pending)),
          trailing: resume || pending
              ? const Icon(Icons.chevron_right)
              : IconButton(
                  tooltip: 'Game settings',
                  onPressed: () => configure(context, model),
                  icon: const Icon(Icons.tune_rounded, color: forest),
                ),
        ),
      ),
      if (model.game?['analyzed'] == true)
        TextButton(
          onPressed: () => openPage(context, BotGame(model, resume: true)),
          child: const Text('Last game analysis'),
        ),
    ]);
  }
}
