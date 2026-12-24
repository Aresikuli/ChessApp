import 'package:flutter/material.dart';
import '../domain/training.dart';
import '../data/trainer.dart';
import '../domain/position.dart';
import 'common.dart';
import 'practice.dart';

class Courses extends StatefulWidget {
  const Courses(this.model, {super.key});
  final Trainer model;
  @override
  State<Courses> createState() => _CoursesState();
}

class _CoursesState extends State<Courses> {
  bool white = true;
  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    final sets = <String, List<Drill>>{};
    for (final d in model.core.where((d) => d.id.startsWith('course-'))) {
      if (d.fen.contains(' w ') == white) (sets[d.theme] ??= []).add(d);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Opening lessons')),
      body: ListenableBuilder(
        listenable: model,
        builder: (_, _) => Reading([
          const Text(
            'Learn one decision at a time. Then play all three from memory.',
            style: subtitle,
          ),
          gap,
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('As White')),
              ButtonSegment(value: false, label: Text('As Black')),
            ],
            selected: {white},
            onSelectionChanged: (v) => setState(() => white = v.first),
          ),
          gap,
          for (final items in sets.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Panel(
                ExpansionTile(
                  key: ValueKey(items.first.theme),
                  shape: const Border(),
                  collapsedShape: const Border(),
                  title: Text(items.first.theme, style: strong),
                  subtitle: Text(
                    items.last.note.split('.').first,
                    style: subtitle,
                  ),
                  children: [
                    if (items.any((d) => !model.completed.contains(d.id)))
                      TextButton.icon(
                        icon: const Icon(Icons.play_arrow),
                        onPressed: () => openPage(
                          context,
                          Practice(
                            model,
                            items.firstWhere(
                              (d) => !model.completed.contains(d.id),
                            ),
                            pool: items,
                            course: true,
                          ),
                        ),
                        label: Text(
                          items.any((d) => model.completed.contains(d.id))
                              ? 'Continue lesson'
                              : 'Start lesson',
                        ),
                      ),
                    for (int i = 0; i < items.length; i++)
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: i == 3
                              ? const Color(0xffeeeaff)
                              : wash,
                          child: Text('${i + 1}'),
                        ),
                        title: Text(
                          i == 3 ? 'Recall the line' : items[i].prompt,
                        ),
                        subtitle: model.completed.contains(items[i].id)
                            ? const Text('Revisit')
                            : null,
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => openPage(
                          context,
                          Practice(model, items[i], pool: items, course: true),
                        ),
                      ),
                    TextButton.icon(
                      icon: const Icon(Icons.visibility_outlined),
                      label: const Text('Study the line'),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text(items.first.theme),
                          content: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  variation(items.last.fen, items.last.line),
                                  style: strong,
                                ),
                                for (final step in items.take(3)) ...[
                                  gap,
                                  Text(step.note, style: subtitle),
                                ],
                              ],
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('Close'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
