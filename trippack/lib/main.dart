import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'core/config/app_config.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/liquid_glass.dart';
import 'core/utils/crash_logger.dart';
import 'features/onboarding/login_screen.dart';
import 'features/onboarding/splash_motion_screen.dart';
import 'features/pack/download_pack_screen.dart';
import 'features/pack/spike_offline_map_screen.dart';
import 'features/planner/add_place_screen.dart';
import 'features/planner/planner_screen.dart';
import 'features/planner/review_plan_screen.dart';
import 'features/share/about_screen.dart';
import 'features/share/share_screen.dart';
import 'features/shell/liquid_glass_shell.dart';
import 'features/travel/nearby_screen.dart';
import 'features/travel/trip_mode_screen.dart';
import 'features/trips/new_trip_screen.dart';
import 'features/trips/trips_home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (details) {
    CrashLogger.record(details.exception, details.stack, context: 'flutter');
    FlutterError.presentError(details);
  };

  runApp(const ProviderScope(child: TripPackApp()));
}

final _router = GoRouter(
  initialLocation: '/splash',
  routes: [
    GoRoute(
      path: '/splash',
      builder: (_, _) => const SplashMotionScreen(),
    ),
    GoRoute(
      path: '/login',
      builder: (_, _) => const LoginScreen(),
    ),
    GoRoute(
      path: '/',
      builder: (_, _) => const LiquidGlassShell(),
    ),
    GoRoute(
      path: '/trips',
      builder: (_, _) => const TripsHomeScreen(),
    ),
    GoRoute(
      path: '/spike',
      builder: (_, _) => const SpikeOfflineMapScreen(),
    ),
    GoRoute(
      path: '/about',
      builder: (_, _) => const AboutScreen(),
    ),
    GoRoute(
      path: '/trips/new',
      builder: (_, _) => const NewTripScreen(),
    ),
    GoRoute(
      path: '/trips/:id',
      builder: (_, state) => PlannerScreen(tripId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/trips/:id/add-place',
      builder: (_, state) => AddPlaceScreen(
        tripId: state.pathParameters['id']!,
        dayIndex: int.tryParse(state.uri.queryParameters['day'] ?? '0') ?? 0,
      ),
    ),
    GoRoute(
      path: '/trips/:id/review',
      builder: (_, state) => ReviewPlanScreen(tripId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/trips/:id/pack',
      builder: (_, state) => DownloadPackScreen(tripId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/trips/:id/travel',
      builder: (_, state) => TripModeScreen(tripId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/trips/:id/nearby',
      builder: (_, state) => NearbyScreen(tripId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/trips/:id/share',
      builder: (_, state) => ShareScreen(tripId: state.pathParameters['id']!),
    ),
  ],
);

class TripPackApp extends ConsumerWidget {
  const TripPackApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: _router,
    );
  }
}
