import 'package:flutter/material.dart';
import '../domain/training.dart';

const ink = Color(0xff152f29),
    forest = Color(0xff14614d),
    paper = Color(0xfff7f8f4),
    muted = Color(0xff576b64),
    wash = Color(0xffe1eee6),
    edge = Color(0xffdce4de);
const heading = TextStyle(
  fontSize: 26,
  fontWeight: FontWeight.w700,
  letterSpacing: -.8,
  color: ink,
  height: 1.16,
);
const subtitle = TextStyle(fontSize: 15, color: muted, height: 1.45);
const strong = TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: ink);
const small = TextStyle(
  fontSize: 12,
  letterSpacing: 1.35,
  fontWeight: FontWeight.w700,
  color: forest,
);
const gap = SizedBox(height: 16);
const icons = [
  Icons.center_focus_strong,
  Icons.menu_book_outlined,
  Icons.grid_view_rounded,
  Icons.flag_outlined,
  Icons.account_tree_outlined,
];

void openPage(BuildContext context, Widget screen) {
  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));
}

class Reading extends StatelessWidget {
  const Reading(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 540),
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ),
  );
}

class Panel extends StatelessWidget {
  const Panel(this.child, {super.key, this.color = Colors.white});
  final Widget child;
  final Color color;
  @override
  Widget build(BuildContext context) => Material(
    color: color,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: edge),
      borderRadius: BorderRadius.circular(16),
    ),
    child: child,
  );
}

class ActionButton extends StatelessWidget {
  const ActionButton(
    this.label,
    this.action, {
    super.key,
    this.icon = Icons.arrow_forward_rounded,
  });
  final String label;
  final void Function()? action;
  final IconData icon;
  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: action,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(child: Text(label)),
        const SizedBox(width: 12),
        Icon(icon, size: 20),
      ],
    ),
  );
}

class DrillTitle extends StatelessWidget {
  const DrillTitle(this.drill, this.white, {super.key, this.review = false});
  final Drill drill;
  final bool white, review;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Icon(icons[drill.skill.index], size: 17, color: forest),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              '${drill.skill.label.toUpperCase()}${review ? "  ·  REVIEW" : ""}',
              style: small,
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: white ? Colors.white : ink,
              border: Border.all(color: muted),
            ),
            child: const SizedBox.square(dimension: 12),
          ),
          const SizedBox(width: 7),
          Text(
            '${white ? "White" : "Black"} to move',
            style: subtitle.copyWith(fontSize: 14),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Text(drill.theme, style: heading),
    ],
  );
}
