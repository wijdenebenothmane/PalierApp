import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/api.dart';
import 'core/auth.dart';
import 'core/cardio.dart';
import 'core/i18n.dart';
import 'core/performer.dart';
import 'core/reminders/reminders.dart';
import 'core/store.dart';
import 'features/auth_page.dart';
import 'features/exercise_page.dart';
import 'features/exercises_page.dart';
import 'features/journal_page.dart';
import 'features/log_page.dart';
import 'features/machine_page.dart';
import 'features/onboarding_page.dart';
import 'features/plan_page.dart';
import 'features/profile_page.dart';
import 'features/session_page.dart';
import 'features/shell.dart';
import 'features/stats_page.dart';
import 'features/today_page.dart';
import 'ui/people.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  await initializeDateFormatting();
  await I18n.instance.load();
  await Performer.instance.load();

  final api = ApiClient();
  final auth = Auth(api);
  final reminders = Reminders(api);
  final store = TrainingStore(api, auth, reminders);
  final router = buildRouter(auth, store);
  Performer.instance.follow(auth);
  reminders.onOpen = (path) {
    store.view(null); // a reminder is about oneself
    router.go(path);
  };
  auth.restore();

  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider.value(value: store),
      Provider.value(value: reminders),
    ],
    child: PalierApp(router: router),
  ));
}

GoRouter buildRouter(Auth auth, TrainingStore store) {
  Page<void> page(GoRouterState state, Widget child) => MaterialPage(key: state.pageKey, child: child);
  Page<void> tab(GoRouterState state, Widget child) => NoTransitionPage(key: state.pageKey, child: child);
  /// Only one's own training can be changed.
  String? own() => store.mine ? null : '/';
  String? wanted;

  return GoRouter(
    refreshListenable: auth,
    redirect: (context, state) {
      final here = state.matchedLocation;
      if (!auth.ready) {
        if (here != '/start') wanted = state.uri.toString();
        return '/start';
      }
      if (!auth.signedIn) return here == '/sign-in' ? null : '/sign-in';
      if (here == '/start' || here == '/sign-in') {
        final to = auth.isNew ? '/plan/new?welcome=1' : wanted ?? '/';
        auth.isNew = false;
        wanted = null;
        return to == '/sign-in' ? '/' : to;
      }
      return null;
    },
    errorPageBuilder: (context, state) => page(state, const _NotFound()),
    routes: [
      GoRoute(path: '/start', pageBuilder: (_, s) => tab(s, const Scaffold(body: Center(child: PalierMark(size: 72))))),
      GoRoute(path: '/sign-in', pageBuilder: (_, s) => tab(s, const AuthPage())),
      ShellRoute(
        pageBuilder: (_, state, child) => NoTransitionPage(child: Shell(location: state.matchedLocation, child: child)),
        routes: [
          GoRoute(path: '/', pageBuilder: (_, s) => tab(s, const PerProfile(child: TodayPage()))),
          GoRoute(path: '/plan', pageBuilder: (_, s) => tab(s, const PerProfile(child: PlanPage()))),
          GoRoute(path: '/exercises', pageBuilder: (_, s) => tab(s, const PerProfile(child: ExercisesPage()))),
          GoRoute(path: '/journal', pageBuilder: (_, s) => tab(s, const PerProfile(child: JournalPage()))),
          GoRoute(path: '/progress', pageBuilder: (_, s) => tab(s, const PerProfile(child: StatsPage()))),
        ],
      ),
      GoRoute(path: '/log', redirect: (_, _) => own(), pageBuilder: (_, s) => page(s, LogPage(startWith: s.uri.queryParameters['exercise'], on: DateTime.tryParse(s.uri.queryParameters['on'] ?? '')))),
      GoRoute(path: '/plan/new', redirect: (_, _) => own(), pageBuilder: (_, s) => page(s, OnboardingPage(welcome: s.uri.queryParameters.containsKey('welcome')))),
      GoRoute(
        path: '/plan/day/:weekday',
        redirect: (_, s) => switch (int.tryParse(s.pathParameters['weekday']!)) { final d? when d >= 1 && d <= 7 => own(), _ => '/plan' },
        pageBuilder: (_, s) => page(s, WithSidebar(location: '/plan', child: PlanDayPage(weekday: int.parse(s.pathParameters['weekday']!)))),
      ),
      GoRoute(
        path: '/plan/:date',
        redirect: (_, s) => DateTime.tryParse(s.pathParameters['date']!) == null ? '/plan' : null,
        pageBuilder: (_, s) => page(s, WithSidebar(location: '/plan', child: PerProfile(child: SessionPage(key: ValueKey(s.pathParameters['date']), date: DateTime.parse(s.pathParameters['date']!))))),
      ),
      GoRoute(path: '/exercise/:id', pageBuilder: (_, s) => page(s, WithSidebar(location: '/exercises', child: PerProfile(child: ExercisePage(key: ValueKey(s.pathParameters['id']), id: s.pathParameters['id']!))))),
      GoRoute(
        path: '/cardio/:slug',
        redirect: (_, s) => cardioMachines.any((m) => m.slug == s.pathParameters['slug']) ? null : '/exercises',
        pageBuilder: (_, s) => page(s, WithSidebar(location: '/exercises', child: PerProfile(child: MachinePage(slug: s.pathParameters['slug']!)))),
      ),
      GoRoute(
        path: '/workout/:date',
        redirect: (_, s) => DateTime.tryParse(s.pathParameters['date']!) == null ? '/journal' : null,
        pageBuilder: (_, s) => page(s, WithSidebar(location: '/journal', child: PerProfile(child: WorkoutPage(date: DateTime.parse(s.pathParameters['date']!), change: s.uri.queryParameters['change'])))),
      ),
      GoRoute(path: '/profile', pageBuilder: (_, s) => page(s, const WithSidebar(location: '/profile', child: ProfilePage()))),
      GoRoute(path: '/profile/claude', pageBuilder: (_, s) => page(s, const WithSidebar(location: '/profile', child: ClaudePage()))),
    ],
  );
}

class PalierApp extends StatelessWidget {
  const PalierApp({super.key, required this.router});

  final GoRouter router;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: I18n.instance,
        builder: (context, _) => MaterialApp.router(
          // A new key rebuilds every screen in the new language.
          key: ValueKey(I18n.instance.lang),
          title: 'Palier',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          locale: I18n.instance.locale,
          supportedLocales: const [Locale('en'), Locale('fr')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          routerConfig: router,
          builder: (context, child) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.4, child: child!),
        ),
      );
}

class _NotFound extends StatelessWidget {
  const _NotFound();

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(t('This page does not exist', "Cette page n'existe pas"), style: Type.heading),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => context.go('/'), child: Text(t("Go to today's plan", 'Voir le programme du jour'))),
          ]),
        ),
      );
}
