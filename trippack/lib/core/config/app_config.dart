/// Central app configuration and third-party limits from TRD.md.
/// Secrets for external APIs NEVER live in the Flutter app.
class AppConfig {
  AppConfig._();

  static const String appName = 'TripPack';
  static const String appVersion = '1.0.0';
  static const String userAgent =
      'TripPack/$appVersion (com.trippack.trippack; offline-first trip planner)';

  // Neon-backed TripPack API URL (passed via --dart-define=API_BASE_URL=...)
  // Defaults to Android emulator host loopback; override with your LAN IP or deployed URL.
  // Never store DATABASE_URL or provider secrets in the Flutter app.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8787',
  );
  static bool get hasApiConfig => apiBaseUrl.isNotEmpty;

  // MapLibre + OpenFreeMap limits (verified against openfreemap.org/tos)
  static const String openFreeMapStyleUrl =
      'https://tiles.openfreemap.org/styles/liberty';
  static const int maxParallelTileRequests = 4;
  static const int openFreeMapHardTileLimit = 3000;
  static const int maxAreaTiles = 2500;
  static const double maxAreaEstimatedMb = 45.0;
  static const double estimatedBytesPerVectorTile = 18 * 1024; // ~18 KB conservative avg
  static const double areaMarginKm = 3.0;
  static const double minOfflineZoom = 0.0;
  static const double maxOfflineZoom = 14.0;

  // Product copy rules
  static const String rainCautionText =
      'Check locally before visiting water spots or trails.';
  static const String offlineSearchMessage =
      'Connect to the internet to search places.';
  static const String offlineRouteMessage =
      'Connect to the internet to update the route.';
  static const String offlineWeatherMessage =
      'Connect to the internet to refresh weather.';
  static const String offlineDownloadMessage =
      'Connect to the internet to download map areas.';

  static const List<Map<String, String>> attributions = [
    {
      'title': 'OpenFreeMap',
      'detail': 'Vector map hosting and liberty style. Offline areas downloaded per user action within tile limits.',
      'url': 'https://openfreemap.org',
    },
    {
      'title': 'OpenMapTiles',
      'detail': 'Vector tile schema powering map styles.',
      'url': 'https://openmaptiles.org',
    },
    {
      'title': 'OpenStreetMap contributors',
      'detail': 'Map data and nearby places © OpenStreetMap contributors (ODbL).',
      'url': 'https://www.openstreetmap.org/copyright',
    },
    {
      'title': 'openrouteservice / HeiGIT',
      'detail': 'Driving routes, turn-by-turn directions, and place search.',
      'url': 'https://openrouteservice.org',
    },
    {
      'title': 'Open-Meteo',
      'detail': 'Weather forecast data under CC BY 4.0 (non-commercial tier).',
      'url': 'https://open-meteo.com',
    },
  ];
}
