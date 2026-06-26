import 'dart:convert';
import 'dart:developer' as dev;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class PlaceSuggestion {
  final String description;
  final double lat;
  final double lng;
  const PlaceSuggestion({
    required this.description,
    required this.lat,
    required this.lng,
  });
}

class RouteInfo {
  final List<LatLng> polylinePoints;
  final String distanceText;
  final String durationText;
  final int distanceMeters;
  final int durationSeconds;
  const RouteInfo({
    required this.polylinePoints,
    required this.distanceText,
    required this.durationText,
    required this.distanceMeters,
    required this.durationSeconds,
  });
}

class MapsService {
  static const _ua = {'User-Agent': 'TripTracker/1.0'};

  /// Photon (komoot.io) — free OSM geocoding, no key, no rate limit issues
  static Future<({List<PlaceSuggestion> results, String? error})>
      searchPlaces(String query) async {
    if (query.trim().isEmpty) {
      return (results: <PlaceSuggestion>[], error: null);
    }

    final url = Uri.parse(
      'https://photon.komoot.io/api/'
      '?q=${Uri.encodeComponent(query.trim())}&limit=5&lang=en',
    );

    dev.log('Searching: $url', name: 'MapsService');

    try {
      final response = await http
          .get(url, headers: _ua)
          .timeout(const Duration(seconds: 10));

      dev.log('Status: ${response.statusCode}', name: 'MapsService');
      dev.log('Body: ${response.body.substring(0, response.body.length.clamp(0, 300))}',
          name: 'MapsService');

      if (response.statusCode != 200) {
        return (
          results: <PlaceSuggestion>[],
          error: 'Search failed (HTTP ${response.statusCode})'
        );
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final features = data['features'] as List? ?? [];

      final suggestions = features.map((f) {
        final props = f['properties'] as Map<String, dynamic>;
        final coords = f['geometry']['coordinates'] as List;
        final parts = <String>[
          if (props['name'] != null) props['name'] as String,
          if (props['city'] != null) props['city'] as String,
          if (props['state'] != null) props['state'] as String,
          if (props['country'] != null) props['country'] as String,
        ];
        return PlaceSuggestion(
          description: parts.join(', '),
          lng: (coords[0] as num).toDouble(),
          lat: (coords[1] as num).toDouble(),
        );
      }).where((s) => s.description.isNotEmpty).toList();

      dev.log('Results: ${suggestions.length}', name: 'MapsService');
      return (results: suggestions, error: null);
    } catch (e) {
      dev.log('Error: $e', name: 'MapsService');
      return (results: <PlaceSuggestion>[], error: 'Network error: $e');
    }
  }

  /// OSRM — free routing, no API key needed
  static Future<RouteInfo?> getRoute(LatLng origin, LatLng destination) async {
    final url = Uri.parse(
      'https://router.project-osrm.org/route/v1/driving/'
      '${origin.longitude},${origin.latitude};'
      '${destination.longitude},${destination.latitude}'
      '?overview=full&geometries=geojson',
    );
    try {
      final response = await http
          .get(url, headers: _ua)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body);
      if (data['code'] != 'Ok') return null;
      final routes = data['routes'] as List;
      if (routes.isEmpty) return null;

      final route = routes[0];
      final distM = (route['distance'] as num).toDouble();
      final durS = (route['duration'] as num).toDouble();
      final coords = route['geometry']['coordinates'] as List;
      final points = coords
          .map((c) =>
              LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
          .toList();

      return RouteInfo(
        polylinePoints: points,
        distanceText: _fmtDist(distM),
        durationText: _fmtDur(durS),
        distanceMeters: distM.round(),
        durationSeconds: durS.round(),
      );
    } catch (e) {
      dev.log('getRoute error: $e', name: 'MapsService');
      return null;
    }
  }

  static String _fmtDist(double m) =>
      m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} km' : '${m.round()} m';

  static String _fmtDur(double s) {
    final mins = (s / 60).round();
    if (mins >= 60) {
      final h = mins ~/ 60;
      final r = mins % 60;
      return r > 0 ? '${h}h ${r}m' : '${h}h';
    }
    return '$mins min';
  }
}
