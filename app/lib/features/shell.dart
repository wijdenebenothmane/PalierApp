import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../core/store.dart';
import '../ui/people.dart';
import '../ui/theme.dart';
import 'auth_page.dart';

/// Tabs along the bottom on a phone, down the side on a large screen. Logging is always one tap away.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  DateTime _left = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Coming back from Claude: show what was just logged there.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && DateTime.now().difference(_left).inSeconds > 5) context.read<TrainingStore>().refresh();
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) _left = DateTime.now();
  }

  @override
  Widget build(BuildContext context) {
    // Pictures on a tab hold still while a page or a sheet lies over it.
    final child = TickerMode(enabled: ModalRoute.isCurrentOf(context) ?? true, child: widget.child);
    if (_wide(context)) return WithSidebar(location: widget.location, child: child);

    final c = context.c, mine = context.select<TrainingStore, bool>((s) => s.mine);
    final tabs = _tabs();
    Widget item(int i) {
      final on = widget.location == tabs[i].$1;
      return Expanded(
        child: Semantics(
          selected: on, button: true,
          child: InkResponse(
            onTap: () => context.go(tabs[i].$1),
            radius: 40,
            child: SizedBox(
              height: 60,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                _TabIcon(tabs[i].$2, on: on, counts: i == 0),
                const SizedBox(height: 3),
                // Five names on a narrow phone: the longest one shrinks a little rather than touch the edge.
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(tabs[i].$3, style: Type.tiny.copyWith(color: on ? c.ink : c.ink3), maxLines: 1)),
                ),
              ]),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: GuestFrame(location: widget.location, child: child),
      bottomNavigationBar: SwipeWho(
        location: widget.location,
        child: Material(
        color: c.panel,
        child: SafeArea(
          top: false,
          child: Row(children: [
            item(0),
            item(1),
            if (mine)
              Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: IconButton.filled(
                tooltip: t('Log a workout', 'Noter une séance'),
                style: IconButton.styleFrom(backgroundColor: c.blue, foregroundColor: c.onBlue, minimumSize: const Size(48, 46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                onPressed: () => context.push('/log'),
                icon: const Icon(Icons.add, size: 26),
              ),
            ),
            item(2),
            item(3),
            item(4),
            SizedBox(width: 52, child: WhoButton(location: widget.location)),
          ]),
        ),
      ),
      ),
    );
  }
}

bool _wide(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;

List<(String, IconData, String)> _tabs() => [
      ('/', Icons.fitness_center, t('Today', "Aujourd'hui")),
      ('/plan', Icons.event_available_outlined, t('Plan', 'Planning')),
      ('/exercises', Icons.format_list_bulleted, t('Exercises', 'Exercices')),
      ('/journal', Icons.calendar_month_outlined, t('Journal', 'Journal')),
      ('/progress', Icons.stairs_outlined, t('Progress', 'Progrès')),
    ];

class _TabIcon extends StatelessWidget {
  const _TabIcon(this.icon, {required this.on, required this.counts});

  final IconData icon;
  final bool on, counts;

  @override
  Widget build(BuildContext context) {
    final due = counts ? context.select<TrainingStore, int>((s) => s.board?.due.length ?? 0) : 0;
    return Badge(
      isLabelVisible: due > 0, backgroundColor: Palette.yellow, textColor: Palette.onYellow, label: Text('$due'),
      child: Icon(icon, color: on ? context.c.ink : context.c.ink3),
    );
  }
}

/// Keeps the menu beside a page on a large screen; on a phone the page stands alone.
class WithSidebar extends StatelessWidget {
  const WithSidebar({super.key, required this.location, required this.child});

  /// The menu entry this page belongs to.
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!_wide(context)) return GuestFrame(location: location, child: child);
    return Scaffold(
      body: Row(children: [
        SizedBox(
          width: 232,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.only(left: 12, bottom: 24),
                child: Row(children: [const PalierMark(size: 30), const SizedBox(width: 10), Text('Palier', style: Type.load(20))]),
              ),
              for (final (i, tab) in _tabs().indexed)
                _SideItem(icon: _TabIcon(tab.$2, on: location == tab.$1, counts: i == 0), label: tab.$3, on: location == tab.$1, onTap: () => context.go(tab.$1)),
              const SizedBox(height: 16),
              if (context.select<TrainingStore, bool>((s) => s.mine)) FilledButton.icon(onPressed: () => context.push('/log'), icon: const Icon(Icons.add), label: Text(t('Log a workout', 'Noter une séance'))),
              const Spacer(),
              _SideItem(icon: Icon(Icons.settings_outlined, color: context.c.ink3), label: t('Settings', 'Réglages'), on: location == '/profile', onTap: () => context.go('/profile')),
              WhoButton(location: location, beside: true),
            ]),
          ),
        ),
        VerticalDivider(width: 1, color: context.c.line),
        Expanded(child: GuestFrame(location: location, child: child)),
      ]),
    );
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({required this.icon, required this.label, required this.on, required this.onTap});

  final Widget icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Material(
          color: on ? context.c.inset : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(children: [icon, const SizedBox(width: 14), Text(label, style: Type.strong.copyWith(color: on ? context.c.ink : context.c.ink2))]),
            ),
          ),
        ),
      );
}
