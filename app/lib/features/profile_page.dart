import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/auth.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/performer.dart';
import '../core/reminders/reminders.dart';
import '../core/store.dart';
import '../moves/actor.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final _reminders = context.read<Reminders>();
  ReminderState? _state;
  bool _busy = false, _fetching = false;

  @override
  void initState() {
    super.initState();
    _reminders.state().then((s) => mounted ? setState(() => _state = s) : null);
  }

  Future<void> _update(Json changes) async {
    final store = context.read<TrainingStore>();
    try {
      await context.read<Auth>().update(changes);
      await store.refresh();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _toggleReminders(bool on) async {
    setState(() => _busy = true);
    final store = context.read<TrainingStore>();
    try {
      if (on) {
        final state = await _reminders.enable();
        if (mounted) setState(() => _state = state);
        if (state == ReminderState.on) await _update({'notificationsEnabled': true});
      } else {
        await _reminders.disable();
        if (mounted) setState(() => _state = ReminderState.off);
        await store.refresh();
      }
    } catch (e) {
      if (mounted) toast(context, e is ApiException ? e.message : t('Notifications could not be turned on.', "Impossible d'activer les notifications."));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _password() async {
    final current = TextEditingController(), next = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('Change password', 'Changer de mot de passe')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: current, obscureText: true, decoration: InputDecoration(labelText: t('Current password', 'Mot de passe actuel'))),
          const SizedBox(height: 12),
          TextField(controller: next, obscureText: true, decoration: InputDecoration(labelText: t('New password', 'Nouveau mot de passe'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('Cancel', 'Annuler'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('Change', 'Changer'))),
        ],
      ),
    );
    if (go != true || !mounted) return;
    try {
      await context.read<Auth>().changePassword(current.text, next.text);
      if (mounted) toast(context, t('Password changed', 'Mot de passe changé'));
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _export() async {
    try {
      final csv = await context.read<TrainingStore>().api.get('/api/me/export.csv') as String;
      await Clipboard.setData(ClipboardData(text: csv));
      if (mounted) toast(context, t('Copied. Paste it into a spreadsheet.', 'Copié. Collez-le dans un tableur.'));
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  /// A figure made from a 3D model of the user's own takes Azren's place.
  Future<void> _bring() async {
    try {
      // Phones do not know this kind of file, so any may be chosen: its content shows what it is.
      final file = await openFile();
      if (file == null || !mounted) return;
      setState(() => _fetching = true);
      await Performer.instance.bring(await file.readAsBytes());
      if (mounted) toast(context, t('Your figure shows the exercises now.', 'Votre personnage montre maintenant les exercices.'));
    } on FormatException catch (e) {
      debugPrint('Not a figure: $e');
      if (mounted) toast(context, t('This is not a .palier figure, or the file is damaged.', "Ce n'est pas un personnage .palier, ou le fichier est abîmé."));
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (e) {
      debugPrint('The figure was not taken in: $e');
      if (mounted) toast(context, t('This file could not be read.', "Ce fichier n'a pas pu être lu."));
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  Future<void> _dismiss() async {
    final sure = await confirm(
      context,
      title: t('Remove your figure?', 'Retirer votre personnage ?'),
      text: t('Its file is deleted from your account and your devices, and Azren takes over again.', 'Son fichier est supprimé de votre compte et de vos appareils, et Azren reprend sa place.'),
      action: t('Remove', 'Retirer'),
    );
    if (!sure || !mounted) return;
    setState(() => _fetching = true);
    try {
      await Performer.instance.dismiss();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  /// Whom the model is by, as its licence asks.
  static String _credit(OwnFigure own) => [
        [own.name, if (own.author.isNotEmpty) t('by ${own.author}', 'par ${own.author}'), if (own.licence.isNotEmpty) own.licence].join(', '),
        t('Adapted for this app. Nobody else sees it.', "Adapté pour cette app. Personne d'autre ne le voit."),
      ].join('. ');

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final user = context.watch<Auth>().user;
    if (user == null) return Scaffold(body: PageBody(back: true, title: t('Profile', 'Profil'), children: [LoadingOrError(error: t('You are offline.', 'Vous êtes hors ligne.'), onRetry: context.read<TrainingStore>().refresh)]));

    Widget line(String title, String? hint, Widget control, {VoidCallback? onTap}) => InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: Type.strong),
                if (hint != null) Text(hint, style: Type.small.copyWith(color: c.ink2)),
              ])),
              const SizedBox(width: 12),
              control,
            ]),
          ),
        );
    final chevron = Icon(Icons.chevron_right, color: c.ink3);

    return Scaffold(
      body: PageBody(back: true, title: user.displayName, subtitle: user.email, children: [
        Panel(children: [
          line(t('Connect Claude', 'Connecter Claude'), t('Log by voice or text from any chat', 'Notez à la voix ou par écrit depuis une conversation'), chevron, onTap: () => context.push('/profile/claude')),
        ]),
        Section(
          title: t('Progression', 'Progression'),
          child: Panel(children: [
            line(t('Go heavier after', 'Monter en charge après'), t('Days at the same weight. Can be changed per exercise.', 'Jours au même poids. Modifiable par exercice.'),
                Stepper2(value: user.reviewDays.toDouble(), step: 1, min: 3, max: 90, unit: t('days', 'jours'), label: t('Go heavier after', 'Monter en charge après'), onChanged: (v) => _update({'reviewDays': v.round()}))),
            line(t('Sessions per week', 'Séances par semaine'), null, Stepper2(value: user.weeklySessionsGoal.toDouble(), step: 1, min: 1, max: 7, label: t('Sessions per week', 'Séances par semaine'), onChanged: (v) => _update({'weeklySessionsGoal': v.round()}))),
          ]),
        ),
        Section(
          title: t('Reminders', 'Rappels'),
          child: Panel(children: [
            line(
              t('Tell me when to go heavier', 'Me dire quand monter en charge'),
              switch (_state) {
                ReminderState.blocked => t('Blocked. Allow notifications for Palier in your settings, then come back.', 'Bloqués. Autorisez les notifications de Palier dans vos réglages, puis revenez.'),
                ReminderState.unavailable => t('Not available on this device or server.', 'Pas disponible sur cet appareil ou ce serveur.'),
                ReminderState.needsInstall => t('On iPhone: Share, then "Add to Home Screen", and open Palier from there.', "Sur iPhone : Partager, puis « Sur l'écran d'accueil », et ouvrez Palier de là."),
                _ => t('A notification on this device', 'Une notification sur cet appareil'),
              },
              Switch(value: _state == ReminderState.on, onChanged: _busy || _state == null || _state == ReminderState.unavailable || _state == ReminderState.needsInstall ? null : _toggleReminders),
            ),
            line(t('Not before', 'Pas avant'), user.timeZone, Stepper2(value: user.notifyHour.toDouble(), step: 1, max: 23, unit: 'h', label: t('Not before', 'Pas avant'), onChanged: (v) => _update({'notifyHour': v.round()}))),
          ]),
        ),
        Section(
          title: t('Account', 'Compte'),
          child: Panel(children: [
            line(t('Language', 'Langue'), null, SegmentedButton<String>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(visualDensity: VisualDensity.compact, textStyle: Type.smallStrong, side: BorderSide(color: c.line), selectedBackgroundColor: c.ink, selectedForegroundColor: c.floor, foregroundColor: c.ink2),
              segments: const [ButtonSegment(value: 'en', label: Text('English')), ButtonSegment(value: 'fr', label: Text('Français'))],
              selected: {user.language},
              onSelectionChanged: (s) => _update({'language': s.first}),
            )),
            ListenableBuilder(
              listenable: Performer.instance,
              builder: (context, _) => line(
                t('Anime mode', 'Mode anime'),
                switch (Performer.instance.own) {
                  final own? => t('${own.name} in the 3D guide, Azren in the small pictures', '${own.name} dans le guide 3D, Azren dans les petites images'),
                  _ => t('Azren, a very muscular anime fighter, shows the exercises', "Azren, un combattant d'anime très musclé, montre les exercices"),
                },
                Semantics(label: t('Anime mode', 'Mode anime'), child: Switch(value: Performer.instance.anime, onChanged: (on) => Performer.instance.set(anime: on))),
                onTap: () => Performer.instance.set(anime: !Performer.instance.anime),
              ),
            ),
            ListenableBuilder(
              listenable: Performer.instance,
              builder: (context, _) => line(
                t('Your own figure', 'Votre propre personnage'),
                switch (Performer.instance.own) {
                  final own? => _credit(own),
                  _ => t("Takes Azren's place in the 3D guide on all your devices. Choose a .palier file: nobody else will see it.", "Prend la place d'Azren dans le guide 3D sur tous vos appareils. Choisissez un fichier .palier : personne d'autre ne le verra."),
                },
                _fetching
                    ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))
                    : Performer.instance.own == null
                        ? chevron
                        : IconButton(tooltip: t('Remove', 'Retirer'), onPressed: _dismiss, icon: const Icon(Icons.delete_outline)),
                onTap: _fetching ? null : _bring,
              ),
            ),
            line(t('Change password', 'Changer de mot de passe'), null, chevron, onTap: _password),
            line(t('Copy all my data', 'Copier toutes mes données'), t('Every set, as CSV', 'Chaque série, en CSV'), chevron, onTap: _export),
          ]),
        ),
        const SizedBox(height: 24),
        OutlinedButton(onPressed: () => context.read<Auth>().signOut(), child: Text(t('Sign out', 'Se déconnecter'))),
      ]),
    );
  }
}

/// Creates the key Claude uses, and says exactly where to paste it.
class ClaudePage extends StatefulWidget {
  const ClaudePage({super.key});

  @override
  State<ClaudePage> createState() => _ClaudePageState();
}

class _ClaudePageState extends State<ClaudePage> {
  List<ApiKey>? _keys;
  String? _secret, _error;
  bool _busy = false;

  ApiClient get _api => context.read<TrainingStore>().api;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final keys = [for (final k in await _api.get('/api/api-keys') as List) ApiKey.fromJson(k)];
      if (mounted) {
        setState(() {
_keys = keys;
_error = null;
});
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _create() async {
    setState(() => _busy = true);
    try {
      final r = await _api.post('/api/api-keys', {'name': 'Claude'});
      _secret = r['secret'];
      await _load();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(ApiKey key) async {
    if (!await confirm(context, title: t('Remove this key?', 'Retirer cette clé ?'), text: t('Claude will no longer be able to log workouts with it.', 'Claude ne pourra plus noter de séances avec elle.'), action: t('Remove', 'Retirer'))) return;
    try {
      await _api.delete('/api/api-keys/${key.id}');
      await _load();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final url = '$apiUrl/mcp';
    final secret = _secret;
    return Scaffold(
      body: PageBody(back: true, title: t('Connect Claude', 'Connecter Claude'), children: [
        Text(t('Once connected, tell Claude what you did, by voice or text, and ask it what to lift next.', 'Une fois connecté, dites à Claude ce que vous avez fait, à la voix ou par écrit, et demandez-lui quoi soulever ensuite.'), style: Type.body.copyWith(color: c.ink2)),
        Section(
          title: t('1. Create a key', '1. Créez une clé'),
          child: Panel.single(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (secret == null)
                FilledButton(onPressed: _busy ? null : _create, child: Text(t('Create a key', 'Créer une clé')))
              else ...[
                Text(t('Copy it now: it will not be shown again.', 'Copiez-la maintenant : elle ne sera plus affichée.'), style: Type.smallStrong.copyWith(color: c.heavierInk)),
                const SizedBox(height: 8),
                _Copy(secret),
              ],
            ]),
          ),
        ),
        Section(
          title: t('2. Add Palier to Claude', '2. Ajoutez Palier à Claude'),
          hint: t('Do it once on claude.ai: it then works in the phone app too.', "À faire une fois sur claude.ai : ça marche ensuite aussi dans l'app du téléphone."),
          child: Panel(children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(t('In claude.ai, open Settings, Connectors, Add custom connector. Paste this address:', 'Dans claude.ai, ouvrez Paramètres, Connecteurs, Ajouter un connecteur personnalisé. Collez cette adresse :'), style: Type.body),
                const SizedBox(height: 8),
                _Copy(url),
                const SizedBox(height: 14),
                Text(t('Under Request headers, add Authorization with this value:', 'Sous Request headers, ajoutez Authorization avec cette valeur :'), style: Type.body),
                const SizedBox(height: 8),
                _Copy('Bearer ${secret ?? t('<your key>', '<votre clé>')}'),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(t('Or in Claude Code:', 'Ou dans Claude Code :'), style: Type.body),
                const SizedBox(height: 8),
                _Copy('claude mcp add --transport http palier $url --header "Authorization: Bearer ${secret ?? t('<your key>', '<votre clé>')}"'),
              ]),
            ),
          ]),
        ),
        Section(
          title: t('3. Say it', '3. Dites-le'),
          child: Panel(children: [
            for (final s in [
              t('"Log lat pulldown 60 kilos, 3 sets of 10, and face pulls at 10 kilos"', '« Note tirage vertical 60 kilos, 3 séries de 10, et face pull à 10 kilos »'),
              t('"What should I go heavier on today?"', "« Sur quoi je monte en charge aujourd'hui ? »"),
              t('"The long pull was 10 reps, not 1"', '« Le long pull c\'était 10 reps, pas 1 »'),
            ])
              Padding(padding: const EdgeInsets.all(16), child: Text(s, style: Type.body)),
          ]),
        ),
        if (_error != null) Remark.warning(_error!, context: context),
        if (_keys case final keys? when keys.isNotEmpty)
          Section(
            title: t('Your keys', 'Vos clés'),
            child: Panel(children: [
              for (final k in keys)
                ListTile(
                  title: Text('${k.name}  ${k.prefix}…', style: Type.strong),
                  subtitle: Text(k.lastUsedAt == null ? t('Never used', 'Jamais utilisée') : t('Last used ${ago(k.lastUsedAt!.toLocal(), today())}', 'Dernière utilisation ${ago(k.lastUsedAt!.toLocal(), today())}'), style: Type.small.copyWith(color: c.ink2)),
                  trailing: IconButton(tooltip: t('Remove', 'Retirer'), onPressed: () => _revoke(k), icon: const Icon(Icons.delete_outline)),
                ),
            ]),
          ),
      ]),
    );
  }
}

class _Copy extends StatelessWidget {
  const _Copy(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Material(
        color: context.c.inset,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted) toast(context, t('Copied', 'Copié'));
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(child: Text(text, style: const TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.4))),
              const SizedBox(width: 8),
              Icon(Icons.copy, size: 18, color: context.c.ink2),
            ]),
          ),
        ),
      );
}
