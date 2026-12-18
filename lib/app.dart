import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import 'auth/auth_screens.dart';
import 'core/auth.dart';
import 'core/i18n.dart';
import 'core/models.dart';
import 'core/query.dart';
import 'core/theme.dart';
import 'customer/account_screens.dart';
import 'customer/checkout_screen.dart';
import 'customer/event_detail_screen.dart';
import 'customer/events_screen.dart';
import 'customer/home_screen.dart';
import 'customer/info_screens.dart';
import 'customer/people_screens.dart';
import 'customer/tickets_screen.dart';
import 'organizer/activity_screen.dart';
import 'organizer/artists_screens.dart';
import 'organizer/dashboard_screen.dart';
import 'organizer/event_manage_screen.dart';
import 'organizer/events_screen.dart';
import 'organizer/wizard_screen.dart';
import 'widgets/ui.dart';

final _root = GlobalKey<NavigatorState>();

/// Pages that need a buyer account. The "Vé của tôi" and "Yêu thích" tabs aren't here: signed out, they say what
/// they are for and offer to sign in.
bool _needsBuyer(String path) =>
    const ['/profile', '/memberships'].contains(path) || path.startsWith('/checkout/') || path.startsWith('/orders');

/// Same paths as the web, so links in emails and notifications open the matching screen.
GoRouter buildRouter() => GoRouter(
      navigatorKey: _root,
      initialLocation: auth.isOrganizer ? '/organization' : '/',
      refreshListenable: auth,
      redirect: (context, state) {
        final path = state.uri.path;
        if (path.startsWith('/organization') && !auth.isOrganizer) return '/login?role=organizer';
        if (auth.isOrganizer && (path == '/my-tickets' || path == '/favorites')) return '/organization';
        if (_needsBuyer(path) && !auth.isCustomer) {
          return auth.isOrganizer ? '/organization' : '/login?from=${Uri.encodeComponent(state.uri.toString())}';
        }
        return null;
      },
      errorBuilder: (context, state) => Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          tr('Không tìm thấy trang'),
          icon: Icons.explore_off_outlined,
          action: Btn(tr('Về trang chủ'), onTap: () => context.go(auth.isOrganizer ? '/organization' : '/')),
        ),
      ),
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (_, _, shell) => _TabShell(shell: shell, tabs: () => [
                (Icons.home_outlined, Icons.home, tr('Trang chủ')),
                (Icons.search, Icons.search, tr('Sự kiện')),
                (Icons.confirmation_number_outlined, Icons.confirmation_number, tr('Vé của tôi')),
                (Icons.favorite_border, Icons.favorite, tr('Yêu thích')),
                (Icons.person_outline, Icons.person, tr('Tài khoản')),
              ]),
          branches: [
            _branch('/', (_) => const HomeScreen()),
            _branch('/events', (s) => EventsScreen(uri: s.uri)),
            _branch('/my-tickets', (_) => const TicketsScreen()),
            _branch('/favorites', (_) => const FavoritesScreen()),
            _branch('/account', (_) => const AccountScreen()),
          ],
        ),
        _page('/search', (s) => SearchScreen(initial: s.uri.queryParameters['q'] ?? '')),
        _page('/events/:id', (s) => EventDetailScreen(key: ValueKey(s.pathParameters['id']), id: s.pathParameters['id']!)),
        _page('/artists', (_) => const ArtistsScreen()),
        _page('/artists/:id', (s) => ArtistScreen(id: s.pathParameters['id']!, tab: s.uri.queryParameters['tab'] ?? 'home')),
        _page('/organizers', (_) => const OrganizersScreen()),
        _page('/organizers/:id', (s) => OrganizerScreen(id: s.pathParameters['id']!, tab: s.uri.queryParameters['tab'] ?? 'home')),
        _page('/checkout/:id', (s) {
          final q = s.uri.queryParameters;
          return CheckoutScreen(orderId: s.pathParameters['id']!, result: q['ket-qua'], transferId: q['chuyen-khoan']);
        }),
        GoRoute(path: '/orders', redirect: (_, _) => '/my-tickets'),
        _page('/orders/:id', (s) => OrderScreen(id: s.pathParameters['id']!)),
        _page('/profile', (_) => const ProfileScreen()),
        _page('/memberships', (_) => const MembershipsScreen()),
        _page('/notifications', (_) => const NotificationsScreen()),
        _page('/contact', (_) => const ContactScreen()),
        for (final name in ['faq', 'terms', 'privacy', 'cancel-policy']) _page('/$name', (_) => DocumentScreen(name)),

        _page('/login', (s) {
          final q = s.uri.queryParameters;
          final extra = asJ(s.extra);
          return LoginScreen(
            key: ValueKey(s.uri.toString()),
            organizer: q['role'] == 'organizer',
            from: q['from'],
            email: toStr(extra['email']),
            notice: toStr(extra['notice']),
          );
        }),
        _page('/register', (s) => RegisterScreen(organizer: s.uri.queryParameters['type'] == 'organizer')),
        _page('/register/verify', (s) => VerifyEmailScreen(_token(s))),
        _page('/register/complete', (s) => VerifyEmailScreen(_token(s))),
        _page('/forgot-password', (_) => const ForgotPasswordScreen()),
        _page('/reset-password', (s) => NewPasswordScreen(_token(s))),
        _page('/accept-invite', (s) => NewPasswordScreen(_token(s), invite: true)),
        _page('/restore-account', (s) => RestoreAccountScreen(_token(s))),
        _page('/change-email', (s) => ChangeEmailScreen(_token(s))),

        StatefulShellRoute.indexedStack(
          builder: (_, _, shell) => _TabShell(shell: shell, tabs: () => const [
                (Icons.bar_chart_outlined, Icons.bar_chart, 'Thống kê'),
                (Icons.event_outlined, Icons.event, 'Sự kiện'),
                (Icons.mic_external_on_outlined, Icons.mic_external_on, 'Nghệ sĩ'),
                (Icons.person_outline, Icons.person, 'Hồ sơ'),
              ]),
          branches: [
            _branch('/organization', (_) => const DashboardScreen()),
            _branch('/organization/events', (_) => const OrganizerEventsScreen()),
            _branch('/organization/artists', (_) => const OrganizerArtistsScreen()),
            _branch('/organization/profile', (_) => const ProfileScreen(organizer: true)),
          ],
        ),
        // Before /:id, which would otherwise take "new" for an event.
        _page('/organization/events/new', (_) => const WizardScreen()),
        _page('/organization/events/:id/setup', (s) {
          final id = s.pathParameters['id']!;
          return WizardScreen(key: ValueKey(id), eventId: id, step: int.tryParse(s.uri.queryParameters['buoc'] ?? '') ?? 1);
        }),
        _page('/organization/events/:id/activity', (s) => EventActivityScreen(eventId: s.pathParameters['id']!)),
        _page('/organization/events/:id', (s) => EventManageScreen(id: s.pathParameters['id']!)),
        _page('/organization/artists/:id', (s) => OrganizerArtistScreen(id: s.pathParameters['id']!)),
      ],
    );

String _token(GoRouterState s) => s.uri.queryParameters['token'] ?? '';

/// A full-screen page above the tabs.
GoRoute _page(String path, Widget Function(GoRouterState) build) =>
    GoRoute(path: path, parentNavigatorKey: _root, builder: (_, state) => build(state));

StatefulShellBranch _branch(String path, Widget Function(GoRouterState) build) =>
    StatefulShellBranch(routes: [GoRoute(path: path, builder: (_, state) => build(state))]);

class _TabShell extends StatelessWidget {
  final StatefulNavigationShell shell;
  final List<(IconData, IconData, String)> Function() tabs;
  const _TabShell({required this.shell, required this.tabs});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: shell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
          destinations: [
            for (final (icon, selected, label) in tabs()) NavigationDestination(icon: Icon(icon), selectedIcon: Icon(selected), label: label),
          ],
        ),
      );
}

class EventPassApp extends StatefulWidget {
  const EventPassApp({super.key});
  @override
  State<EventPassApp> createState() => _EventPassAppState();
}

class _EventPassAppState extends State<EventPassApp> with WidgetsBindingObserver {
  late final GoRouter _router = buildRouter();
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    super.dispose();
  }

  /// Timers stop while the phone sleeps: what is on screen is refreshed on return (an order paid in the
  /// banking app, a place in the waiting room).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final since = _pausedAt;
      _pausedAt = null;
      if (since != null && DateTime.now().difference(since) > const Duration(seconds: 3)) queries.invalidateAll();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([i18n, auth]),
        builder: (context, _) {
          final locale = Locale(i18n.lang);
          return MaterialApp.router(
            title: 'EventPass',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(),
            locale: locale,
            supportedLocales: [for (final l in languages.keys) Locale(l)],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            routerConfig: _router,
            // Screens read the language and the account while building: when either changes, all of them (also the
            // ones behind the current page) are built again in place.
            builder: (context, child) => _RebuildAll(when: '${i18n.lang}/${auth.userId}', child: child ?? const SizedBox.shrink()),
          );
        },
      );
}

class _RebuildAll extends StatefulWidget {
  final String when;
  final Widget child;
  const _RebuildAll({required this.when, required this.child});
  @override
  State<_RebuildAll> createState() => _RebuildAllState();
}

class _RebuildAllState extends State<_RebuildAll> {
  @override
  void didUpdateWidget(_RebuildAll old) {
    super.didUpdateWidget(old);
    if (old.when == widget.when) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      void rebuild(Element e) {
        e.markNeedsBuild();
        e.visitChildren(rebuild);
      }

      if (mounted) (context as Element).visitChildren(rebuild);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
