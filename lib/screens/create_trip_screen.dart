import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../services/maps_service.dart';
import '../services/trip_service.dart';
import 'waiting_room_screen.dart';

class CreateTripScreen extends StatefulWidget {
  const CreateTripScreen({super.key});

  @override
  State<CreateTripScreen> createState() => _CreateTripScreenState();
}

class _CreateTripScreenState extends State<CreateTripScreen> {
  final _searchController = TextEditingController();
  final _mapController = MapController();
  final _tripService = TripService();

  List<PlaceSuggestion> _suggestions = [];
  PlaceSuggestion? _selected;
  bool _isSearching = false;
  bool _isCreating = false;
  String? _searchError;
  String? _createError;
  Timer? _debounce;

  static const _defaultCenter = LatLng(20.5937, 78.9629);

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    setState(() => _searchError = null);

    if (query.trim().length < 2) {
      setState(() {
        _suggestions = [];
        _isSearching = false;
      });
      return;
    }

    // Show spinner immediately so user knows something is happening
    setState(() => _isSearching = true);

    _debounce = Timer(const Duration(milliseconds: 500), () async {
      final (:results, :error) =
          await MapsService.searchPlaces(query.trim());
      if (!mounted) return;
      setState(() {
        _suggestions = results;
        _isSearching = false;
        _searchError = results.isEmpty && error == null
            ? 'No places found for "$query"'
            : error;
      });
    });
  }

  void _selectPlace(PlaceSuggestion s) {
    setState(() {
      _selected = s;
      _suggestions = [];
      _searchError = null;
      _searchController.text = s.description.split(',').first;
    });
    _mapController.move(LatLng(s.lat, s.lng), 14);
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    setState(() {
      _suggestions = [];
      _selected = null;
      _isSearching = false;
      _searchError = null;
    });
  }

  Future<void> _createTrip() async {
    if (_selected == null) {
      setState(() => _createError = 'Please select a destination first.');
      return;
    }
    setState(() {
      _isCreating = true;
      _createError = null;
    });
    try {
      final trip = await _tripService.createTrip(
        destinationName: _selected!.description.split(',').first,
        destinationLat: _selected!.lat,
        destinationLng: _selected!.lng,
      );
      if (!mounted) return;
      _showCodeDialog(trip.code, trip.id);
    } catch (e) {
      setState(() => _createError = 'Failed to create trip. Try again.');
    } finally {
      if (mounted) setState(() => _isCreating = false);
    }
  }

  void _showCodeDialog(String code, String tripId) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Trip Created! 🎉',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Share this code with your travel partner:',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 20),
            Container(
              padding:
                  const EdgeInsets.symmetric(vertical: 16, horizontal: 32),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6C63FF), Color(0xFF9C8FFF)],
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                code,
                style: const TextStyle(
                  fontSize: 48,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: 8,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _selected?.description.split(',').first ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => WaitingRoomScreen(tripId: tripId),
                  ),
                );
              },
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF6C63FF),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Enter Waiting Room'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Create Trip',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          // ── Search area ──────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Search field
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: TextField(
                    controller: _searchController,
                    autofocus: false,
                    textInputAction: TextInputAction.search,
                    onChanged: _onSearchChanged,
                    decoration: InputDecoration(
                      hintText: 'Type a city or place name...',
                      prefixIcon: const Icon(Icons.search_rounded,
                          color: Color(0xFF6C63FF)),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 20),
                              onPressed: _clearSearch,
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                          vertical: 14, horizontal: 4),
                    ),
                  ),
                ),

                // Loading bar — visible full-width under the field
                if (_isSearching)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      color: Color(0xFF6C63FF),
                      backgroundColor: Color(0xFFE8E6FF),
                    ),
                  ),

                // Error / no-results message
                if (!_isSearching && _searchError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline,
                            size: 16, color: Colors.orange),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _searchError!,
                            style: const TextStyle(
                                color: Colors.orange, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Results list
                if (_suggestions.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    constraints: const BoxConstraints(maxHeight: 220),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      shrinkWrap: true,
                      itemCount: _suggestions.length,
                      separatorBuilder: (_, e) =>
                          const Divider(height: 1, indent: 52),
                      itemBuilder: (_, i) {
                        final s = _suggestions[i];
                        return ListTile(
                          leading: const CircleAvatar(
                            radius: 16,
                            backgroundColor: Color(0xFFEEECFF),
                            child: Icon(Icons.place_rounded,
                                color: Color(0xFF6C63FF), size: 18),
                          ),
                          title: Text(
                            s.description.split(',').first,
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            s.description.contains(',')
                                ? s.description
                                    .split(',')
                                    .skip(1)
                                    .join(',')
                                    .trim()
                                : '',
                            style: const TextStyle(fontSize: 12),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => _selectPlace(s),
                        );
                      },
                    ),
                  ),

                const SizedBox(height: 8),
              ],
            ),
          ),

          // ── Map ───────────────────────────────────────────────
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: const MapOptions(
                    initialCenter: _defaultCenter,
                    initialZoom: 4,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.example.my_app',
                    ),
                    if (_selected != null)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: LatLng(_selected!.lat, _selected!.lng),
                            child: const Icon(
                              Icons.location_pin,
                              color: Color(0xFF6C63FF),
                              size: 44,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                if (_selected == null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text(
                            'Search for a destination above',
                            style: TextStyle(
                                color: Colors.white, fontSize: 14),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // ── Bottom create button ──────────────────────────────
          if (_selected != null)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                      color: Colors.black12,
                      blurRadius: 8,
                      offset: Offset(0, -2)),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.place_rounded,
                          color: Color(0xFF6C63FF), size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _selected!.description.split(',').first,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      TextButton(
                        onPressed: _clearSearch,
                        child: const Text('Change'),
                      ),
                    ],
                  ),
                  if (_createError != null) ...[
                    const SizedBox(height: 4),
                    Text(_createError!,
                        style: const TextStyle(
                            color: Colors.red, fontSize: 13)),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _isCreating ? null : _createTrip,
                      icon: _isCreating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2),
                            )
                          : const Icon(Icons.add_location_alt_rounded),
                      label: const Text('Create Trip',
                          style: TextStyle(fontSize: 16)),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF6C63FF),
                        padding:
                            const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
