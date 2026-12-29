import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../config/app_config.dart';

class SearchResultPlace {
  const SearchResultPlace({
    required this.id,
    required this.name,
    required this.label,
    required this.category,
    required this.lat,
    required this.lng,
    this.osmId,
    this.indoor = false,
  });

  final String id;
  final String name;
  final String label;
  final String category;
  final double lat;
  final double lng;
  final String? osmId;
  final bool indoor;
}

class RouteStep {
  const RouteStep({
    required this.instruction,
    required this.distanceM,
    required this.durationS,
  });

  final String instruction;
  final double distanceM;
  final double durationS;

  Map<String, dynamic> toJson() => {
        'instruction': instruction,
        'distance_m': distanceM,
        'duration_s': durationS,
      };

  factory RouteStep.fromJson(Map<String, dynamic> json) => RouteStep(
        instruction: json['instruction']?.toString() ?? '',
        distanceM: (json['distance_m'] as num?)?.toDouble() ?? 0,
        durationS: (json['duration_s'] as num?)?.toDouble() ?? 0,
      );
}

class RouteLeg {
  const RouteLeg({
    required this.distanceM,
    required this.durationS,
    required this.steps,
  });

  final double distanceM;
  final double durationS;
  final List<RouteStep> steps;

  Map<String, dynamic> toJson() => {
        'distance_m': distanceM,
        'duration_s': durationS,
        'steps': steps.map((s) => s.toJson()).toList(),
      };

  factory RouteLeg.fromJson(Map<String, dynamic> json) => RouteLeg(
        distanceM: (json['distance_m'] as num?)?.toDouble() ?? 0,
        durationS: (json['duration_s'] as num?)?.toDouble() ?? 0,
        steps: ((json['steps'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(RouteStep.fromJson)
            .toList(),
      );
}

class ComputedRoute {
  const ComputedRoute({
    required this.polyline,
    required this.legs,
    required this.distanceM,
    required this.durationS,
    required this.fetchedAt,
  });

  /// Each entry is [lat, lng].
  final List<List<double>> polyline;
  final List<RouteLeg> legs;
  final double distanceM;
  final double durationS;
  final DateTime fetchedAt;
}

class WeatherForecast {
  const WeatherForecast({
    required this.available,
    required this.summary,
    this.tempMaxC,
    this.tempMinC,
    this.precipProbPercent,
    this.fetchedAt,
  });

  final bool available;
  final String summary;
  final double? tempMaxC;
  final double? tempMinC;
  final int? precipProbPercent;
  final DateTime? fetchedAt;

  bool get rainLikely => (precipProbPercent ?? 0) >= 50;

  Map<String, dynamic> toJson() => {
        'available': available,
        'summary': summary,
        'temp_max_c': tempMaxC,
        'temp_min_c': tempMinC,
        'precip_prob_percent': precipProbPercent,
        'fetched_at': fetchedAt?.toIso8601String(),
      };

  factory WeatherForecast.fromJson(Map<String, dynamic> json) => WeatherForecast(
        available: json['available'] == true,
        summary: json['summary']?.toString() ?? 'Not available yet',
        tempMaxC: (json['temp_max_c'] as num?)?.toDouble(),
        tempMinC: (json['temp_min_c'] as num?)?.toDouble(),
        precipProbPercent: (json['precip_prob_percent'] as num?)?.toInt(),
        fetchedAt: json['fetched_at'] != null
            ? DateTime.tryParse(json['fetched_at'].toString())
            : null,
      );
}

class AiSuggestion {
  const AiSuggestion({
    required this.id,
    required this.reason,
    required this.caution,
  });

  final String id;
  final String reason;
  final String caution;
}

/// Validates AI output strictly against candidate IDs so invented places
/// are never shown and no place is ever labeled "safe".
List<AiSuggestion> validateAiSuggestions({
  required List<Map<String, dynamic>> rawSuggestions,
  required Set<String> allowedIds,
}) {
  return rawSuggestions
      .where((item) => allowedIds.contains(item['id']?.toString() ?? ''))
      .map((item) {
    final reason = (item['reason']?.toString() ?? '')
        .replaceAll(RegExp(r'\bsafe\b', caseSensitive: false), 'suitable');
    final rawCaution = item['caution']?.toString().trim() ?? '';
    final caution =
        rawCaution.isEmpty ? AppConfig.rainCautionText : rawCaution;
    return AiSuggestion(
      id: item['id'].toString(),
      reason: reason,
      caution: caution,
    );
  }).toList();
}

/// External Google Maps reviews link — never stores or scrapes Google content.
Future<bool> openGoogleMapsReviews({
  required String placeName,
  required double lat,
  required double lng,
}) async {
  final encoded = Uri.encodeComponent('$placeName @$lat,$lng');
  final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$encoded');
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Online services for weather (Open-Meteo) and TripPack's Neon API server.
class OnlineServices {
  OnlineServices({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Uri _uri(String path) => Uri.parse('${AppConfig.apiBaseUrl}$path');

  /// Fetches daily weather forecast directly from Open-Meteo (free non-commercial tier, CC BY 4.0).
  Future<WeatherForecast> fetchWeather({
    required double lat,
    required double lng,
    required String date, // yyyy-MM-dd
  }) async {
    final targetDate = DateTime.tryParse(date);
    final now = DateTime.now();
    if (targetDate != null && targetDate.difference(now).inDays > 16) {
      return const WeatherForecast(
        available: false,
        summary: 'Not available yet',
      );
    }

    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': lat.toStringAsFixed(4),
      'longitude': lng.toStringAsFixed(4),
      'daily': 'temperature_2m_max,temperature_2m_min,precipitation_probability_max',
      'timezone': 'auto',
      'start_date': date,
      'end_date': date,
    });

    final res = await _client.get(
      uri,
      headers: {'User-Agent': AppConfig.userAgent},
    ).timeout(const Duration(seconds: 12));

    if (res.statusCode != 200) {
      throw Exception('Weather unavailable (HTTP ${res.statusCode}).');
    }

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final daily = data['daily'] as Map<String, dynamic>?;
    final maxList = daily?['temperature_2m_max'] as List?;
    final minList = daily?['temperature_2m_min'] as List?;
    final rainList = daily?['precipitation_probability_max'] as List?;

    if (maxList == null || maxList.isEmpty) {
      return const WeatherForecast(
        available: false,
        summary: 'Not available yet',
      );
    }

    final tempMax = (maxList.first as num?)?.toDouble();
    final tempMin = (minList?.isNotEmpty == true ? minList!.first as num? : null)?.toDouble();
    final rainProb = (rainList?.isNotEmpty == true ? rainList!.first as num? : null)?.toInt();
    final summary = (rainProb ?? 0) >= 50
        ? 'Rain likely ($rainProb%)'
        : (rainProb ?? 0) >= 25
            ? 'Chance of rain ($rainProb%)'
            : 'Mostly dry';

    return WeatherForecast(
      available: true,
      summary: summary,
      tempMaxC: tempMax,
      tempMinC: tempMin,
      precipProbPercent: rainProb,
      fetchedAt: DateTime.now().toUtc(),
    );
  }

  /// Calls Neon API `/search` endpoint (when deployed).
  Future<List<SearchResultPlace>> searchPlaces({
    required String query,
    double? nearLat,
    double? nearLng,
  }) async {
    final res = await _client
        .post(
          _uri('/search'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'text': query,
            if (nearLat != null && nearLng != null)
              'near': {'lat': nearLat, 'lng': nearLng},
          }),
        )
        .timeout(const Duration(seconds: 12));
    if (res.statusCode == 404) {
      throw StateError(
        'Place search endpoint is not added to the Neon API server yet. Use "Pick on map" or "Add coordinates" anytime.',
      );
    }
    if (res.statusCode != 200) {
      throw Exception('Place search failed (HTTP ${res.statusCode}).');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>?;
    final raw = (data?['results'] as List?) ?? const [];
    return raw.whereType<Map<String, dynamic>>().map((item) {
      return SearchResultPlace(
        id: item['id']?.toString() ?? '',
        osmId: item['osm_id']?.toString(),
        name: item['name']?.toString() ?? 'Place',
        label: item['label']?.toString() ?? '',
        category: item['category']?.toString() ?? 'place',
        lat: (item['lat'] as num?)?.toDouble() ?? 0,
        lng: (item['lng'] as num?)?.toDouble() ?? 0,
      );
    }).toList();
  }

  /// Calls Neon API `/route` endpoint (when deployed).
  Future<ComputedRoute> computeRoute(List<Map<String, double>> stops) async {
    final res = await _client
        .post(
          _uri('/route'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'stops': stops}),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode == 404) {
      throw StateError(
        'Route endpoint is not added to the Neon API server yet. You can still plan stops and reorder them offline.',
      );
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>?;
    if (res.statusCode != 200 || data == null || data['error'] != null) {
      throw Exception(data?['error']?.toString() ?? 'Could not compute route.');
    }
    final polyline = ((data['polyline'] as List?) ?? const [])
        .whereType<List>()
        .map((pair) => [(pair[0] as num).toDouble(), (pair[1] as num).toDouble()])
        .toList();
    final legs = ((data['legs'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(RouteLeg.fromJson)
        .toList();
    return ComputedRoute(
      polyline: polyline,
      legs: legs,
      distanceM: (data['distance_m'] as num?)?.toDouble() ?? 0,
      durationS: (data['duration_s'] as num?)?.toDouble() ?? 0,
      fetchedAt: DateTime.tryParse(data['fetched_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }

  /// Calls Neon API `/nearby` endpoint (when deployed).
  Future<List<SearchResultPlace>> fetchNearby({
    required double lat,
    required double lng,
    int radiusMeters = 10000,
  }) async {
    final res = await _client
        .post(
          _uri('/nearby'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'lat': lat,
            'lng': lng,
            'radius': radiusMeters,
          }),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode == 404) {
      throw StateError('Nearby search endpoint is not added to the Neon API server yet.');
    }
    if (res.statusCode != 200) {
      throw Exception('Nearby search failed (HTTP ${res.statusCode}).');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>?;
    final raw = (data?['places'] as List?) ?? const [];
    return raw.whereType<Map<String, dynamic>>().map((item) {
      return SearchResultPlace(
        id: item['id']?.toString() ?? '',
        osmId: item['osm_id']?.toString(),
        name: item['name']?.toString() ?? 'Place',
        label: item['category']?.toString() ?? '',
        category: item['category']?.toString() ?? 'place',
        lat: (item['lat'] as num?)?.toDouble() ?? lat,
        lng: (item['lng'] as num?)?.toDouble() ?? lng,
        indoor: item['indoor'] == true,
      );
    }).toList();
  }

  /// Calls Neon API `/suggest` endpoint and strictly filters returned IDs.
  Future<List<AiSuggestion>> fetchSuggestions({
    required String location,
    required String date,
    required String forecastSummary,
    required List<SearchResultPlace> candidates,
    String preferences = 'general sightseeing',
  }) async {
    if (candidates.isEmpty) return const [];
    final allowedIds = candidates.map((c) => c.id).toSet();
    final res = await _client
        .post(
          _uri('/suggest'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'location': location,
            'date': date,
            'forecast_summary': forecastSummary,
            'preferences': preferences,
            'candidates': candidates
                .map((c) => {
                      'id': c.id,
                      'name': c.name,
                      'category': c.category,
                      'distance_km': 0,
                    })
                .toList(),
          }),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return const [];
    final data = jsonDecode(res.body) as Map<String, dynamic>?;
    final raw = ((data?['suggestions'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    return validateAiSuggestions(rawSuggestions: raw, allowedIds: allowedIds);
  }
}
