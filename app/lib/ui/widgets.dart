import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import 'move_picture.dart';
import 'theme.dart';

/// Scrolling page with a big title, pull to refresh, and a readable width on large screens.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.title, this.subtitle, this.actions = const [], required this.children, this.onRefresh, this.maxWidth = 720, this.back = false});

  final String title;
  final String? subtitle;
  final List<Widget> actions, children;
  final Future<void> Function()? onRefresh;
  final double maxWidth;
  final bool back;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final list = ListView(
      padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 16, 20, 32 + MediaQuery.paddingOf(context).bottom),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (back)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Transform.translate(
                    offset: const Offset(-12, 0),
                    // Opened from a notification or a link there is nothing to go back to: go home.
                    child: BackButton(onPressed: () => context.canPop() ? context.pop() : context.go('/')),
                  ),
                ),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (subtitle != null) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(subtitle!, style: Type.small.copyWith(color: c.ink2))),
                    Semantics(header: true, child: Text(title, style: Type.title)),
                  ]),
                ),
                ...actions,
              ]),
              const SizedBox(height: 20),
              ...children,
            ]),
          ),
        ),
      ],
    );
    return onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, color: c.blue, child: list);
  }
}

class Section extends StatelessWidget {
  const Section({super.key, required this.title, this.trailing, required this.child, this.hint});

  final String title;
  final String? hint;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: Semantics(header: true, child: Text(title, style: Type.heading))),
            ?trailing,
          ]),
          if (hint != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(hint!, style: Type.small.copyWith(color: context.c.ink2))),
          const SizedBox(height: 10),
          child,
        ]),
      );
}

/// Rows on one surface, separated by hairlines.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.children, this.padding = EdgeInsets.zero});

  Panel.single({super.key, required Widget child, this.padding = const EdgeInsets.all(16)}) : children = [child];

  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Material(
        color: context.c.panel,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: padding,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, child) in children.indexed) ...[
              if (i > 0) const Divider(indent: 16, endIndent: 16),
              child,
            ],
          ]),
        ),
      );
}

/// Days spent at a weight out of the review period, as notches: each one is a day.
class DayNotches extends StatelessWidget {
  const DayNotches({super.key, required this.done, required this.total});

  final int done, total;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      label: t('Day $done of $total', 'Jour $done sur $total'),
      child: Row(children: [
        for (var i = 0; i < total; i++)
          Expanded(
            child: Container(
              height: 5,
              margin: EdgeInsets.only(right: i == total - 1 ? 0 : (total > 21 ? 1 : 2)),
              decoration: BoxDecoration(color: i < done ? c.blue : c.inset, borderRadius: BorderRadius.circular(1.5)),
            ),
          ),
      ]),
    );
  }
}

/// One exercise and what comes next for it.
class ProgressionRow extends StatelessWidget {
  const ProgressionRow({super.key, required this.progression, required this.today, this.onTap});

  final Progression progression;
  final DateTime today;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = progression, c = context.c;
    final left = daysBetween(today, p.dueOn);
    final next = switch (p.status) {
      _ when p.needsAttention => p.headline,
      Status.comeback => t('${p.headline}. Last done ${ago(p.lastDate, today)}', '${p.headline}. Dernière fois ${ago(p.lastDate, today)}'),
      _ when p.snoozedUntil != null => t('Reminder hidden until ${shortDay(p.snoozedUntil!)}', "Rappel masqué jusqu'au ${shortDay(p.snoozedUntil!)}"),
      _ when p.muted => t('Reminders off', 'Rappels désactivés'),
      _ when p.weightWhenDueKg > p.currentWeightKg =>
        left == 1 ? t('${kg(p.weightWhenDueKg)} kg tomorrow', '${kg(p.weightWhenDueKg)} kg demain') : t('${kg(p.weightWhenDueKg)} kg in $left days', '${kg(p.weightWhenDueKg)} kg dans $left jours'),
      _ => p.headline,
    };
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(children: [
          ExerciseThumb(exerciseId: p.exerciseId, name: p.name, equipment: p.equipment, heavier: p.readyForMore, size: 64),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name, style: Type.strong),
              const SizedBox(height: 1),
              Text(p.currentLabel, style: Type.small.copyWith(color: c.ink2)),
              if (p.status == Status.building) ...[
                const SizedBox(height: 8),
                DayNotches(done: p.daysAtWeight.clamp(0, p.reviewDays), total: p.reviewDays),
              ],
              const SizedBox(height: 6),
              Text(next, style: Type.smallStrong.copyWith(color: p.needsAttention ? c.heavierInk : c.ink2)),
            ]),
          ),
          if (onTap != null) Icon(Icons.chevron_right, color: c.ink3),
        ]),
      ),
    );
  }
}

/// A short remark with an icon: something assumed, something odd, a record.
class Remark extends StatelessWidget {
  const Remark(this.text, {super.key, required this.icon, required this.color});

  Remark.assumed(this.text, {super.key, required BuildContext context}) : icon = Icons.help_outline, color = context.c.heavierInk;
  Remark.warning(this.text, {super.key, required BuildContext context}) : icon = Icons.error_outline, color = context.c.red;
  Remark.record(this.text, {super.key, required BuildContext context}) : icon = Icons.military_tech_outlined, color = context.c.green;

  final String text;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: Type.small.copyWith(color: color))),
        ]),
      );
}

/// What to show instead of data: why, and what to do about it.
class EmptyNote extends StatelessWidget {
  const EmptyNote({super.key, required this.title, required this.text, this.action});

  final String title, text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Type.heading),
          const SizedBox(height: 6),
          Text(text, style: Type.body.copyWith(color: context.c.ink2)),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      );
}

class LoadingOrError extends StatelessWidget {
  const LoadingOrError({super.key, this.error, required this.onRetry});

  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => error == null
      ? const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
      : EmptyNote(
          title: t('Could not load your training', "Impossible de charger votre entraînement"),
          text: error!,
          action: OutlinedButton(onPressed: onRetry, child: Text(t('Try again', 'Réessayer'))),
        );
}

void toast(BuildContext context, String message, {SnackBarAction? action}) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(message), action: action, persist: false, duration: const Duration(seconds: 4)));

Future<bool> confirm(BuildContext context, {required String title, required String text, required String action}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('Cancel', 'Annuler'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.c.red, foregroundColor: context.c.panel),
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// A number with big minus and plus buttons, made for sweaty thumbs; tap the number to type it.
class Stepper2 extends StatelessWidget {
  const Stepper2({super.key, required this.value, required this.onChanged, required this.step, this.min = 0, this.max = 999, this.unit, required this.label});

  final double value, step, min, max;
  final ValueChanged<double> onChanged;
  final String? unit;
  final String label;

  Future<void> _type(BuildContext context) async {
    final field = TextEditingController(text: kg(value));
    field.selection = TextSelection(baseOffset: 0, extentOffset: field.text.length);
    final typed = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(label),
        content: TextField(
          controller: field, autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(suffixText: unit),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('Cancel', 'Annuler'))),
          FilledButton(onPressed: () => Navigator.pop(context, field.text), child: const Text('OK')),
        ],
      ),
    );
    final parsed = double.tryParse((typed ?? '').replaceFirst(',', '.').trim());
    if (parsed != null) onChanged(parsed.clamp(min, max));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget button(IconData icon, String tip, double next) => IconButton(
          tooltip: tip, icon: Icon(icon, size: 20), color: c.ink, visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
          onPressed: next < min || next > max ? null : () => onChanged(next),
        );
    return Semantics(
      label: '$label ${kg(value)} ${unit ?? ''}',
      child: DecoratedBox(
        decoration: BoxDecoration(color: c.inset, borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          button(Icons.remove, t('Less', 'Moins'), value - step),
          InkWell(
            onTap: () => _type(context),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              child: Center(
                widthFactor: 1,
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: kg(value), style: Type.load(17)),
                  if (unit != null) TextSpan(text: ' $unit', style: Type.tiny.copyWith(color: c.ink2)),
                ])),
              ),
            ),
          ),
          button(Icons.add, t('More', 'Plus'), value + step),
        ]),
      ),
    );
  }
}
