import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/auth.dart';
import '../core/i18n.dart';
import '../core/links.dart';
import '../core/store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Somebody, by their initial. One's own is blue, a linked account's is yellow: one look tells whose training this is.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, this.other = false, this.size = 40});

  final String? name;
  final bool other;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CircleAvatar(
          radius: size / 2, backgroundColor: other ? Palette.yellow : context.c.blue,
          child: Text(initialOf(name), textScaler: TextScaler.noScaling, style: Type.strong.copyWith(fontSize: size * 0.46, height: 1, color: other ? Palette.onYellow : context.c.onBlue)),
        ),
      );
}

String _mine(BuildContext context) => context.watch<Auth>().user?.displayName ?? t('You', 'Vous');

/// Shows somebody's training, in the tab [location] belongs to: a page further in may not exist for them.
void switchTo(BuildContext context, Link? who, String location) => _switch(GoRouter.of(context), context.read<TrainingStore>(), who, location);

void _switch(GoRouter router, TrainingStore store, Link? who, String location) {
  if (who?.userId == store.viewed?.userId) return;
  store.view(who);
  router.go(location == '/profile' ? '/' : location);
}

Future<void> _attempt(BuildContext context, Future<void> Function() work, [String? done]) async {
  try {
    await work();
    if (done != null && context.mounted) toast(context, done);
  } on ApiException catch (e) {
    if (context.mounted) toast(context, e.message);
  }
}

String _linkedTo(Link l) => t("Your account is linked to ${l.name}'s", 'Votre compte est lié à celui de ${l.name}');

class _LinkDialog extends StatefulWidget {
  const _LinkDialog();

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  final _email = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    if (_busy || _email.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final link = await context.read<TrainingStore>().link(_email.text.trim());
      if (mounted) Navigator.pop(context, link);
    } on ApiException catch (e) {
      // The app can be ahead of the server.
      final early = e.status == 404 && !e.message.contains('email');
      if (mounted) setState(() => _error = early ? t('The server does not know this yet. Try again in a few minutes.', 'Le serveur ne connaît pas encore cette fonction. Réessayez dans quelques minutes.') : e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(t('Link an account', 'Lier un compte')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            t('They receive your request in Palier. Once they accept, each of you can look at the training of the other, and change only your own.',
                "La personne reçoit votre demande dans Palier. Dès qu'elle accepte, chacun peut voir l'entraînement de l'autre, et ne modifie que le sien."),
            style: Type.small.copyWith(color: context.c.ink2),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _email, autofocus: true, autocorrect: false, keyboardType: TextInputType.emailAddress, onSubmitted: (_) => _ask(),
            decoration: InputDecoration(labelText: t('Email of their account', 'Email de son compte'), errorText: _error, errorMaxLines: 4),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('Cancel', 'Annuler'))),
          FilledButton(onPressed: _busy ? null : _ask, child: Text(t('Send', 'Envoyer'))),
        ],
      );
}

/// The linked accounts and the requests, with what can be done about each. [waiting]: only what waits for an answer.
class LinksPanel extends StatelessWidget {
  const LinksPanel({super.key, this.waiting = false});

  final bool waiting;

  Future<void> _ask(BuildContext context) async {
    final link = await showDialog<Link>(context: context, builder: (_) => const _LinkDialog());
    if (link != null && context.mounted) toast(context, link.status == LinkStatus.linked ? _linkedTo(link) : t('Request sent to ${link.name}', 'Demande envoyée à ${link.name}'));
  }

  Future<void> _remove(BuildContext context, Link l) async {
    final store = context.read<TrainingStore>();
    if (l.status == LinkStatus.linked &&
        !await confirm(context,
            title: t('Unlink ${l.name}?', 'Délier ${l.name} ?'),
            text: t('Neither of you will see the training of the other any more.', "Aucun de vous deux ne verra plus l'entraînement de l'autre."),
            action: t('Unlink', 'Délier'))) {
      return;
    }
    if (context.mounted) await _attempt(context, () => store.removeLink(l));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, store = context.watch<TrainingStore>();
    return Panel(children: [
      for (final l in store.links)
        if (!waiting || l.status != LinkStatus.linked)
          Padding(
            key: ValueKey(l.id),
            padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
            child: Row(children: [
              Avatar(name: l.name, other: true),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.name, style: Type.strong, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  switch (l.status) { LinkStatus.received => t('Wants to link', 'Demande de lien'), LinkStatus.sent => t('Waiting for their answer', 'En attente de sa réponse'), _ => l.email },
                  style: Type.small.copyWith(color: c.ink2), maxLines: 1, overflow: TextOverflow.ellipsis,
                ),
              ])),
              if (l.status == LinkStatus.received) FilledButton(onPressed: () => _attempt(context, () => store.acceptLink(l), _linkedTo(l)), child: Text(t('Accept', 'Accepter'))),
              IconButton(
                tooltip: switch (l.status) { LinkStatus.linked => t('Unlink ${l.name}', 'Délier ${l.name}'), LinkStatus.sent => t('Take the request back', 'Annuler la demande'), _ => t('Refuse ${l.name}', 'Refuser ${l.name}') },
                onPressed: () => _remove(context, l), icon: Icon(Icons.close, size: 20, color: c.ink2),
              ),
            ]),
          ),
      _Line(leading: const _Ring(Icons.add), title: t('Link an account', 'Lier un compte'), onTap: () => _ask(context)),
    ]);
  }
}

class _Ring extends StatelessWidget {
  const _Ring(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => CircleAvatar(radius: 20, backgroundColor: context.c.inset, child: Icon(icon, size: 20, color: context.c.ink2));
}

class _Line extends StatelessWidget {
  const _Line({required this.leading, required this.title, this.hint, this.trailing, this.selected, required this.onTap});

  final Widget leading;
  final String title;
  final String? hint;
  final Widget? trailing;
  final bool? selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected, button: true,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
            child: Row(children: [
              leading,
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: Type.strong, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (hint != null) Text(hint!, style: Type.small.copyWith(color: context.c.ink2)),
              ])),
              ?trailing,
            ]),
          ),
        ),
      );
}

/// Whose training to look at, and the way to one's settings.
class _PeopleSheet extends StatelessWidget {
  const _PeopleSheet({required this.location});

  final String location;

  @override
  Widget build(BuildContext context) {
    final c = context.c, store = context.watch<TrainingStore>(), me = _mine(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t('Profiles', 'Profils'), style: Type.heading),
          const SizedBox(height: 12),
          Panel(children: [
            for (final p in store.people)
              _Line(
                leading: Avatar(name: p?.name ?? me, other: p != null),
                title: p?.name ?? me, hint: p == null ? t('You', 'Vous') : t('Read only', 'Lecture seule'),
                selected: p?.userId == store.viewed?.userId,
                trailing: p?.userId == store.viewed?.userId ? Icon(Icons.check_circle, color: c.blue) : null,
                onTap: () {
                  final router = GoRouter.of(context);
                  Navigator.pop(context);
                  _switch(router, store, p, location);
                },
              ),
          ]),
          if (store.people.length > 1 && MediaQuery.sizeOf(context).width < 900)
            Padding(padding: const EdgeInsets.only(top: 12), child: Text(t('Swiping the bar with the tabs switches too.', "Faire glisser la barre d'onglets change aussi de profil."), style: Type.small.copyWith(color: c.ink3))),
          const SizedBox(height: 12),
          const LinksPanel(waiting: true),
          const SizedBox(height: 12),
          Panel(children: [
            _Line(
              leading: const _Ring(Icons.settings_outlined), title: t('My profile and settings', 'Mon profil et réglages'), trailing: Icon(Icons.chevron_right, color: c.ink3),
              onTap: () {
                final router = GoRouter.of(context);
                Navigator.pop(context);
                router.push('/profile');
              },
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Who is on screen, in the bar or the menu: touch it for the others.
class WhoButton extends StatelessWidget {
  const WhoButton({super.key, required this.location, this.beside = false});

  final String location;

  /// The name beside the picture, not below.
  final bool beside;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<TrainingStore>(), name = store.viewed?.name ?? _mine(context);
    final asking = store.links.where((l) => l.status == LinkStatus.received).length;
    void open() => showModalBottomSheet<void>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => _PeopleSheet(location: location));
    final picture = Badge(isLabelVisible: asking > 0, backgroundColor: context.c.red, textColor: context.c.panel, label: Text('$asking'), child: Avatar(name: name, other: store.viewed != null, size: beside ? 36 : 26));
    return Semantics(
      button: true, excludeSemantics: true, onTap: open, label: t('Profile of $name. Switch', 'Profil de $name. Changer'),
      child: beside
          ? InkWell(
              borderRadius: BorderRadius.circular(10), onTap: open,
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8), child: Row(children: [picture, const SizedBox(width: 12), Expanded(child: Text(name, style: Type.strong, maxLines: 1, overflow: TextOverflow.ellipsis))])),
            )
          : InkResponse(
              onTap: open, radius: 40,
              child: SizedBox(
                height: 60,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  picture,
                  const SizedBox(height: 3),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: Text(firstName(name), style: Type.tiny.copyWith(color: context.c.ink), maxLines: 1, overflow: TextOverflow.ellipsis)),
                ]),
              ),
            ),
    );
  }
}

/// Swiped sideways, goes to the next profile. The switcher does the same for whoever cannot swipe.
class SwipeWho extends StatefulWidget {
  const SwipeWho({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  State<SwipeWho> createState() => _SwipeWhoState();
}

class _SwipeWhoState extends State<SwipeWho> {
  double _x = 0;
  bool get _far => _x.abs() > 70;

  void _move(double by) {
    final was = _far;
    setState(() => _x += by);
    if (!was && _far) HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, store = context.watch<TrainingStore>(), all = store.people;
    if (all.length < 2) return widget.child;
    // To the left, the one after; to the right, the one before; round and round.
    final at = all.indexWhere((p) => p?.userId == store.viewed?.userId), next = all[(at + (_x < 0 ? 1 : -1)) % all.length];
    final name = next?.name ?? _mine(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _x = 0,
      onHorizontalDragUpdate: (d) => _move(d.delta.dx),
      onHorizontalDragCancel: () => setState(() => _x = 0),
      onHorizontalDragEnd: (_) {
        final sure = _far;
        setState(() => _x = 0);
        if (sure) switchTo(context, next, widget.location);
      },
      child: Stack(clipBehavior: Clip.none, children: [
        widget.child,
        if (_x != 0)
          Positioned(
            left: 0, right: 0, top: -58,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Opacity(
                  opacity: (_x.abs() / 60).clamp(0, 1),
                  child: Transform.translate(
                    offset: Offset(_x * 0.4, 0),
                    child: Center(
                      child: Material(
                        color: c.panel, elevation: 6, shape: StadiumBorder(side: BorderSide(color: _far ? c.blue : c.line, width: 2)),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [Avatar(name: name, other: next != null, size: 28), const SizedBox(width: 10), Text(name, style: Type.smallStrong.copyWith(color: c.ink))]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Whose training this is, always in sight above a page when it is not one's own. The settings are always one's own.
class GuestFrame extends StatelessWidget {
  const GuestFrame({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final who = context.select<TrainingStore, Link?>((s) => s.viewed), shown = who != null && location != '/profile';
    return Column(children: [
      if (shown)
        Material(
          color: Palette.yellow,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 8, 2),
              child: Row(children: [
                const Icon(Icons.visibility_outlined, size: 20, color: Palette.onYellow),
                const SizedBox(width: 10),
                Expanded(child: Text(t("${who.name}'s profile, read only", 'Profil de ${who.name}, lecture seule'), style: Type.smallStrong.copyWith(color: Palette.onYellow))),
                TextButton(style: TextButton.styleFrom(foregroundColor: Palette.onYellow), onPressed: () => switchTo(context, null, location), child: Text(t('Back to mine', 'Revenir au mien'))),
              ]),
            ),
          ),
        ),
      Expanded(key: const ValueKey('page'), child: MediaQuery.removePadding(context: context, removeTop: shown, child: child)),
    ]);
  }
}

/// A page starts afresh when the training on it becomes somebody else's.
class PerProfile extends StatelessWidget {
  const PerProfile({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => KeyedSubtree(key: ValueKey(context.select<TrainingStore, String?>((s) => s.viewed?.userId)), child: child);
}
