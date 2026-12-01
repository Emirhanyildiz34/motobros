import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/appwrite/appwrite_providers.dart';
import '../features/auth/presentation/sign_in_screen.dart';
import '../features/auth/presentation/sign_up_screen.dart';
import '../features/auth/presentation/welcome_screen.dart';
import '../features/chat/presentation/inbox_screen.dart';
import '../features/feed/presentation/feed_screen.dart';
import '../features/garage/presentation/garage_screen.dart';
import '../features/market/presentation/chat_screen.dart';
import '../features/market/presentation/market_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/radar/presentation/poi_screen.dart';
import '../features/radar/presentation/radar_screen.dart';
import '../features/rides/presentation/group_rides_screen.dart';
import '../features/rides/presentation/ride_reports_screen.dart';
import '../features/routes/presentation/routes_screen.dart';
import '../features/shell/presentation/app_shell.dart';
import '../features/social/presentation/rider_search_screen.dart';

final _rootKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: '/',
    refreshListenable: _AuthRefresh(ref),
    redirect: (context, state) {
      final loggedIn = ref.read(currentUserProvider) != null;
      final loc = state.matchedLocation;
      final onAuth = loc == '/' || loc == '/giris' || loc == '/kayit';
      if (!loggedIn && !onAuth) return '/';
      if (loggedIn && onAuth) return '/radar';
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (context, state) => const WelcomeScreen()),
      GoRoute(
        path: '/giris',
        builder: (context, state) => const SignInScreen(),
      ),
      GoRoute(
        path: '/kayit',
        builder: (context, state) => const SignUpScreen(),
      ),
      GoRoute(
        path: '/suruculer',
        builder: (context, state) => const RiderSearchScreen(),
      ),
      GoRoute(
        path: '/rotalar',
        builder: (context, state) => const RoutesScreen(),
      ),
      GoRoute(
        path: '/duraklar',
        builder: (context, state) => const PoiScreen(),
      ),
      GoRoute(
        path: '/surus-raporlari',
        builder: (context, state) => const RideReportsScreen(),
      ),
      GoRoute(
        path: '/grup-surusleri',
        builder: (context, state) => const GroupRidesScreen(),
      ),
      GoRoute(
        path: '/sohbetler',
        builder: (context, state) => const InboxScreen(),
      ),
      GoRoute(
        path: '/sohbet/:conversationId',
        builder: (context, state) =>
            ChatScreen(conversationId: state.pathParameters['conversationId']!),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/radar',
                builder: (context, state) => const RadarScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/akis',
                builder: (context, state) => const FeedScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/pazar',
                builder: (context, state) => const MarketScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/garaj',
                builder: (context, state) => const GarageScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/sen',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh(this._ref) {
    _ref.listen(currentUserProvider, (_, _) => notifyListeners());
  }

  final Ref _ref;
}
