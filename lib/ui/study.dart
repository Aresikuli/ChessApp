import 'courses.dart';
import 'board.dart';
import 'package:flutter/material.dart';
import '../domain/training.dart';
import '../data/trainer.dart';
import 'common.dart';
import 'practice.dart';

const concepts = [
  'Start with checks, captures and threats. Look for two targets that one move can attack.',
  'Control the centre, develop with tempo and move the king to safety. Learn the reason for each move.',
  'Check your opponent’s threat, then improve your least active piece. Look for open files and permanent outposts.',
  'Map the squares each king controls. Count pawn moves and test for stalemate before committing.',
  'Choose candidate moves and visualize the strongest reply to each. Calculate to a quiet position before touching a piece.',
];

class Study extends StatelessWidget {
  const Study(this.model, {super.key});
  final Trainer model;
  @override
  Widget build(BuildContext context) => Reading([
    gap,
    const Text('Study', style: heading),
    gap,
    Panel(
      ListTile(
        leading: const Icon(Icons.menu_book, color: forest),
        title: const Text('Opening lessons', style: strong),
        subtitle: const Text('16 openings · 3 decisions + recall'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openPage(context, Courses(model)),
      ),
      color: wash,
    ),
    gap,
    Panel(
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.auto_awesome_mosaic_outlined,
                  color: Color(0xff6756a2),
                ),
                SizedBox(width: 10),
                Text('Puzzle workshop', style: strong),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              model.error ??
                  'Mate in one or two · ${model.generated.length} saved offline',
              style: subtitle,
            ),
            if (model.generating) const LinearProgressIndicator(),
            Wrap(
              spacing: 10,
              children: [
                if (model.generated.isNotEmpty)
                  FilledButton(
                    onPressed: () {
                      final items = model.generated.reversed.toList();
                      openPage(
                        context,
                        Practice(
                          model,
                          model.next(items) ?? items.first,
                          pool: items,
                        ),
                      );
                    },
                    child: const Text('Practice'),
                  ),
                OutlinedButton(
                  onPressed: model.generating ? null : model.generate,
                  child: Text(model.generating ? 'Finding mates…' : 'Generate'),
                ),
              ],
            ),
          ],
        ),
      ),
      color: const Color(0xffeeeaff),
    ),
    gap,
    Panel(
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Advanced combinations', style: strong),
            Text(
              'Mate in 3–5 · ${model.fresh.length} fresh · ${model.advanced.length - model.fresh.length} in review',
              style: subtitle,
            ),
            if (model.composing) ...[
              gap,
              LinearProgressIndicator(value: model.made / 10),
              Text('${model.made} / 10 saved', style: subtitle),
            ],
            if (model.generationError != null)
              Text(model.generationError!, style: subtitle),
            Wrap(
              spacing: 8,
              children: [
                if (model.next(model.advanced) != null)
                  FilledButton(
                    onPressed: () => openPage(
                      context,
                      Practice(
                        model,
                        model.next(model.advanced)!,
                        combinations: true,
                      ),
                    ),
                    child: const Text('Practice'),
                  ),
                OutlinedButton(
                  onPressed: model.composing
                      ? () {
                          model.stop = true;
                        }
                      : model.more,
                  child: Text(model.composing ? 'Stop' : 'Generate 10'),
                ),
              ],
            ),
            const Text(
              'New batches start when two fresh puzzles remain.',
              style: subtitle,
            ),
          ],
        ),
      ),
      color: const Color(0xffffeedc),
    ),
    gap,
    const Text('BOARD COLORS', style: small),
    ValueListenableBuilder<int>(
      valueListenable: boardPalette,
      builder: (_, active, _) => Wrap(
        spacing: 8,
        children: [
          for (int i = 0; i < palettes.length; i++)
            ChoiceChip(
              selected: i == active,
              showCheckmark: false,
              avatar: CircleAvatar(
                backgroundColor: palettes[i].$3,
                child: i == active
                    ? const Icon(Icons.check, size: 15, color: Colors.white)
                    : null,
              ),
              label: Text(palettes[i].$1),
              selectedColor: palettes[i].$2,
              onSelected: (_) async {
                boardPalette.value = i;
                await model.store.setPalette(i);
              },
            ),
        ],
      ),
    ),
    gap,
    const Text('SKILL MODULES', style: small),
    gap,
    for (final skill in Skill.values)
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Panel(
          ListTile(
            leading: CircleAvatar(
              backgroundColor: const [
                Color(0xffffe2bf),
                Color(0xffdbeafe),
                Color(0xfffcdde6),
                wash,
                Color(0xffe8ddff),
              ][skill.index],
              child: Icon(icons[skill.index], color: ink),
            ),
            title: Text(skill.label, style: strong),
            subtitle: Text(
              [
                'Patterns & forcing moves',
                'Repertoire & principles',
                'Plans & threats',
                'Conversion & defense',
                'Candidates & visualization',
              ][skill.index],
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openPage(context, Module(model, skill)),
          ),
        ),
      ),
    if (model.pool.any((d) => d.id.startsWith("game-"))) ...[
      gap,
      const Text('FROM YOUR GAMES', style: small),
      for (final d
          in model.pool
              .where((d) => d.id.startsWith('game-'))
              .toList()
              .reversed)
        ListTile(
          title: Text(d.theme),
          subtitle: Text(d.note.split('. ').first),
          trailing: const Icon(Icons.play_arrow),
          onTap: () => openPage(context, Practice(model, d, pool: [d])),
        ),
    ],
  ]);
}

class Module extends StatelessWidget {
  const Module(this.model, this.skill, {super.key});
  final Trainer model;
  final Skill skill;
  @override
  Widget build(BuildContext context) {
    final items =
        model.core
            .where((d) => d.skill == skill && !d.id.startsWith("course-"))
            .toList()
          ..sort((a, b) => a.level.compareTo(b.level));
    final lesson = items.where((d) => !d.id.startsWith('lc-')).toList();
    final groups = <String, List<Drill>>{};
    for (final d in items) {
      (groups[d.theme] ??= []).add(d);
    }
    return Scaffold(
      appBar: AppBar(title: Text(skill.label)),
      body: Reading([
        const Text('CONCEPT', style: small),
        gap,
        Text(concepts[skill.index], style: strong),
        gap,
        if (skill == Skill.openings)
          ActionButton(
            'Opening lessons',
            () => openPage(context, Courses(model)),
          )
        else
          ActionButton(
            'Start guided lesson',
            () => openPage(
              context,
              Practice(model, lesson.first, pool: lesson, lesson: true),
            ),
            icon: Icons.play_arrow_rounded,
          ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () => openPage(
            context,
            Practice(model, model.next(items) ?? items.first, pool: items),
          ),
          child: const Text('Adaptive practice'),
        ),
        gap,
        const Text('CHOOSE A THEME', style: small),
        gap,
        for (final group in groups.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Panel(
              ListTile(
                title: Text(group.first.theme, style: strong),
                subtitle: Text(
                  group.length == 1
                      ? group.first.prompt
                      : '${group.length} positions · ${group.first.level}–${group.last.level}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openPage(
                  context,
                  Practice(
                    model,
                    model.next(group) ?? group.first,
                    pool: group,
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

class Insights extends StatelessWidget {
  const Insights(this.model, {super.key});
  final Trainer model;
  String accuracy(Iterable<Attempt> list) => list.isEmpty
      ? '—'
      : '${(100 * list.where((a) => a.correct).length / list.length).round()}%';
  @override
  Widget build(BuildContext context) {
    final data = model.state;
    final misses = <String, int>{};
    for (final a in data.recent.where((a) => !a.correct)) {
      misses[a.theme] = (misses[a.theme] ?? 0) + 1;
    }
    final themes = misses.keys.toList()
      ..sort((a, b) => misses[b]!.compareTo(misses[a]!));
    return Reading([
      gap,
      const Text('Insights', style: heading),
      gap,
      const Text('SKILL RATINGS', style: small),
      gap,
      Panel(
        Column(
          children: [
            for (final skill in Skill.values)
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: const [
                    Color(0xffffe2bf),
                    Color(0xffdbeafe),
                    Color(0xfffcdde6),
                    wash,
                    Color(0xffe8ddff),
                  ][skill.index],
                  child: Icon(icons[skill.index], color: ink),
                ),
                title: Text(skill.label, style: strong),
                subtitle: Text(
                  'Volatility ${data.rating(skill).sigma.toStringAsFixed(5)}',
                ),
                trailing: Text(
                  '${data.rating(skill).value.round()}  ± ${data.rating(skill).rd.round()}',
                  style: strong,
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      const Text(
        '± shows rating deviation. Smaller values mean greater confidence.',
        style: subtitle,
      ),
      gap,
      const Text('FIRST-TRY ACCURACY', style: small),
      gap,
      Panel(
        Row(
          children: [
            for (final i in [0, 1])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text(
                        i == 0 ? 'Latest 10' : 'Previous 10',
                        style: subtitle,
                      ),
                      Text(
                        accuracy(data.recent.skip(i * 10).take(10)),
                        style: heading,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      gap,
      const Text('COMMON MISSES  ·  LAST 100 ATTEMPTS', style: small),
      gap,
      if (themes.isEmpty) const Text('No missed drills yet.', style: subtitle),
      for (final t in themes.take(5))
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t, style: strong),
          trailing: Text('${misses[t]} misses', style: subtitle),
          onTap: !model.pool.any((d) => d.theme == t)
              ? null
              : () {
                  final items = model.pool.where((d) => d.theme == t).toList();
                  openPage(
                    context,
                    Practice(
                      model,
                      model.next(items) ?? items.first,
                      pool: items,
                    ),
                  );
                },
        ),
      gap,
      TextButton(
        onPressed: () =>
            showLicensePage(context: context, applicationName: 'Quiet Chess'),
        child: const Text('Open-source licenses'),
      ),
    ]);
  }
}
