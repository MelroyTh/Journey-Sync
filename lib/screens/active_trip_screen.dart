import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:vibration/vibration.dart';
import '../models/trip_model.dart';
import '../services/trip_service.dart';
import '../services/location_service.dart';
import '../services/maps_service.dart';

class ActiveTripScreen extends StatefulWidget {
  final String tripId;
  const ActiveTripScreen({super.key, required this.tripId});

  @override
  State<ActiveTripScreen> createState() => _ActiveTripScreenState();
}

class _ActiveTripScreenState extends State<ActiveTripScreen> {
  final _tripService = TripService();
  final _mapController = MapController();
  final _uid = FirebaseAuth.instance.currentUser!.uid;

  StreamSubscription<Position>? _locationSub;
  StreamSubscription<TripModel>? _tripSub;

  TripModel? _trip;
  LatLng? _myPosition;
  double _myHeading = 0;
  RouteInfo? _myRoute;
  RouteInfo? _partnerRoute;

  bool _sosDialogShown = false;
  bool _arrivedShown = false;
  bool _partnerArrivedShown = false;
  bool _routeFetching = false;

  // Colours
  static const _myColor = Color(0xFF0D47A1);      // dark blue — me
  static const _partnerColor = Color(0xFFB71C1C); // dark red  — partner
  static const _destColor = Color(0xFF1B5E20);    // dark green — destination

  @override
  void initState() {
    super.initState();
    _startTracking();
    _listenToTrip();
  }

  @override
  void dispose() {
    _locationSub?.cancel();
    _tripSub?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  // ── Location tracking ────────────────────────────────────────────────
  void _startTracking() async {
    final allowed = await LocationService.requestPermission();
    if (!allowed) return;

    _locationSub = LocationService.positionStream().listen((pos) async {
      if (!mounted) return;
      final myPos = LatLng(pos.latitude, pos.longitude);
      setState(() {
        _myPosition = myPos;
        _myHeading = pos.heading;
      });
      await _tripService.updateLocation(
          widget.tripId, pos.latitude, pos.longitude, pos.heading);
      if (_trip != null && !_routeFetching) _fetchMyRoute(myPos);
    });
  }

  void _listenToTrip() {
    _tripSub = _tripService.tripStream(widget.tripId).listen((trip) {
      if (!mounted) return;
      setState(() => _trip = trip);

      if (trip.status == 'ended') {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        });
        return;
      }

      _fetchPartnerRoute(trip);
      _checkArrivals(trip);
      _checkSOS(trip);
    });
  }

  // ── Route fetching ───────────────────────────────────────────────────
  Future<void> _fetchMyRoute(LatLng pos) async {
    final trip = _trip;
    if (trip == null || _routeFetching) return;
    _routeFetching = true;
    final dest = LatLng(trip.destinationLat, trip.destinationLng);
    final route = await MapsService.getRoute(pos, dest);
    _routeFetching = false;
    if (mounted && route != null) setState(() => _myRoute = route);
  }

  Future<void> _fetchPartnerRoute(TripModel trip) async {
    final isHost = trip.hostId == _uid;
    final pLat = isHost ? trip.guestLat : trip.hostLat;
    final pLng = isHost ? trip.guestLng : trip.hostLng;
    if (pLat == null || pLng == null) return;
    final dest = LatLng(trip.destinationLat, trip.destinationLng);
    final route = await MapsService.getRoute(LatLng(pLat, pLng), dest);
    if (mounted && route != null) setState(() => _partnerRoute = route);
  }

  // ── Arrival & SOS ────────────────────────────────────────────────────
  void _checkArrivals(TripModel trip) {
    final isHost = trip.hostId == _uid;
    final myArrived = isHost ? trip.hostArrived : trip.guestArrived;
    final partnerArrived = isHost ? trip.guestArrived : trip.hostArrived;
    final partnerName = isHost ? trip.guestName : trip.hostName;

    if (myArrived && !_arrivedShown) {
      _arrivedShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showSnack('You have arrived! 🎉', Colors.green);
      });
    }
    if (partnerArrived && !_partnerArrivedShown) {
      _partnerArrivedShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showSnack(
              '${partnerName ?? "Your partner"} has arrived! 🎉', Colors.teal);
        }
      });
    }
  }

  void _checkSOS(TripModel trip) {
    final sos = trip.sosAlert;
    if (sos == null) { _sosDialogShown = false; return; }
    if (sos['fromUserId'] != _uid && !_sosDialogShown) {
      _sosDialogShown = true;
      Vibration.vibrate(pattern: [0, 500, 200, 500, 200, 500]);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showSOSDialog(sos);
      });
    }
  }

  void _showSOSDialog(Map<String, dynamic> sos) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.red.shade50,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(children: [
          Icon(Icons.warning_rounded, color: Colors.red, size: 28),
          SizedBox(width: 8),
          Text('Emergency Alert!',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
        ]),
        content: Text(
          '${sos['fromUserName']} has sent an SOS alert.\n\n'
          'Lat: ${(sos['lat'] as num).toStringAsFixed(5)}\n'
          'Lng: ${(sos['lng'] as num).toStringAsFixed(5)}',
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              Navigator.pop(ctx);
              _tripService.clearSOS(widget.tripId);
              setState(() => _sosDialogShown = false);
            },
            child: const Text('Acknowledge'),
          ),
        ],
      ),
    );
  }

  Future<void> _sendSOS() async {
    final pos = _myPosition;
    if (pos == null) {
      _showSnack('Location not available yet.', Colors.orange);
      return;
    }
    Vibration.vibrate(duration: 400);
    await _tripService.sendSOS(widget.tripId, pos.latitude, pos.longitude);
    if (mounted) _showSnack('SOS alert sent to your partner.', Colors.red);
  }

  void _showSnack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  void _fitAll() {
    final points = <LatLng>[];
    if (_myPosition != null) points.add(_myPosition!);
    final trip = _trip;
    if (trip != null) {
      final isHost = trip.hostId == _uid;
      final pLat = isHost ? trip.guestLat : trip.hostLat;
      final pLng = isHost ? trip.guestLng : trip.hostLng;
      if (pLat != null && pLng != null) points.add(LatLng(pLat, pLng));
      points.add(LatLng(trip.destinationLat, trip.destinationLng));
    }
    if (points.length < 2) return;
    _mapController.fitCamera(CameraFit.bounds(
      bounds: LatLngBounds.fromPoints(points),
      padding: const EdgeInsets.all(80),
    ));
  }

  void _confirmEndTrip() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('End Trip?'),
        content: const Text('This will end the trip for both users.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);
              await _tripService.endTrip(widget.tripId);
            },
            child: const Text('End Trip'),
          ),
        ],
      ),
    );
  }

  // ── Build ────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final trip = _trip;
    final isHost = trip?.hostId == _uid;
    final myName =
        isHost ? (trip?.hostName ?? 'You') : (trip?.guestName ?? 'You');
    final partnerName =
        isHost ? (trip?.guestName ?? 'Partner') : (trip?.hostName ?? 'Partner');

    final myArrived =
        isHost ? (trip?.hostArrived ?? false) : (trip?.guestArrived ?? false);
    final partnerArrived =
        isHost ? (trip?.guestArrived ?? false) : (trip?.hostArrived ?? false);

    final pLat = isHost ? trip?.guestLat : trip?.hostLat;
    final pLng = isHost ? trip?.guestLng : trip?.hostLng;
    final pHeading = isHost ? (trip?.guestHeading ?? 0) : (trip?.hostHeading ?? 0);

    return Scaffold(
      body: Stack(
        children: [
          // ── Map ────────────────────────────────────────────────────
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: trip != null
                  ? LatLng(trip.destinationLat, trip.destinationLng)
                  : const LatLng(20.5937, 78.9629),
              initialZoom: 13,
              onMapReady: () =>
                  Future.delayed(const Duration(seconds: 2), _fitAll),
            ),
            children: [
              TileLayer(
                urlTemplate:
                    'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.my_app',
              ),

              // Route lines
              PolylineLayer(polylines: [
                if (_myRoute != null)
                  Polyline(
                    points: _myRoute!.polylinePoints,
                    color: _myColor,
                    strokeWidth: 5,
                  ),
                if (_partnerRoute != null)
                  Polyline(
                    points: _partnerRoute!.polylinePoints,
                    color: _partnerColor,
                    strokeWidth: 5,
                  ),
              ]),

              // Markers
              MarkerLayer(markers: [
                // My arrow marker
                if (_myPosition != null)
                  Marker(
                    point: _myPosition!,
                    width: 70,
                    height: 80,
                    child: _ArrowMarker(
                      name: myName.split(' ').first,
                      heading: _myHeading,
                      color: _myColor,
                      isMe: true,
                    ),
                  ),

                // Partner arrow marker
                if (pLat != null && pLng != null)
                  Marker(
                    point: LatLng(pLat, pLng),
                    width: 70,
                    height: 80,
                    child: _ArrowMarker(
                      name: partnerName.split(' ').first,
                      heading: pHeading,
                      color: _partnerColor,
                      isMe: false,
                    ),
                  ),

                // Destination flag marker
                if (trip != null)
                  Marker(
                    point:
                        LatLng(trip.destinationLat, trip.destinationLng),
                    width: 80,
                    height: 70,
                    child: _DestinationMarker(
                        name: trip.destinationName.split(',').first),
                  ),
              ]),
            ],
          ),

          // ── Top bar ───────────────────────────────────────────────
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              color: Colors.white,
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + 6,
                bottom: 6,
                left: 8,
                right: 8,
              ),
              child: Row(
                children: [
                  // Legend dots
                  _LegendDot(color: _myColor, label: myName.split(' ').first),
                  const SizedBox(width: 10),
                  _LegendDot(
                      color: _partnerColor,
                      label: partnerName.split(' ').first),
                  const SizedBox(width: 10),
                  _LegendDot(color: _destColor, label: 'Dest'),
                  const Spacer(),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.fit_screen_rounded, size: 20),
                      onPressed: _fitAll,
                      tooltip: 'Fit all',
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _confirmEndTrip,
                    icon: const Icon(Icons.stop_circle_rounded,
                        color: Colors.red, size: 18),
                    label: const Text('End',
                        style: TextStyle(color: Colors.red)),
                  ),
                ],
              ),
            ),
          ),

          // ── SOS button ───────────────────────────────────────────
          Positioned(
            right: 16,
            bottom: 210,
            child: GestureDetector(
              onLongPress: _sendSOS,
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.red.withValues(alpha: 0.4),
                      blurRadius: 12,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.sos_rounded, color: Colors.white, size: 22),
                    Text('SOS',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
          ),

          // ── Bottom info panel ────────────────────────────────────
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black12,
                      blurRadius: 16,
                      offset: Offset(0, -4)),
                ],
              ),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 30),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _InfoTile(
                          color: _myColor,
                          label: myName,
                          distance: _myRoute?.distanceText ?? '--',
                          durationText: _myRoute?.durationText ?? '--',
                          durationSeconds: _myRoute?.durationSeconds,
                          arrived: myArrived,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _InfoTile(
                          color: _partnerColor,
                          label: partnerName,
                          distance: _partnerRoute?.distanceText ?? '--',
                          durationText: _partnerRoute?.durationText ?? '--',
                          durationSeconds: _partnerRoute?.durationSeconds,
                          arrived: partnerArrived,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Hold SOS button for emergency alert',
                    style: TextStyle(color: Colors.grey, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Arrow marker (rotates with heading) ─────────────────────────────────────
class _ArrowMarker extends StatelessWidget {
  final String name;
  final double heading;
  final Color color;
  final bool isMe;

  const _ArrowMarker({
    required this.name,
    required this.heading,
    required this.color,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Name label
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.4),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            name,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 2),
        // Rotating arrow
        Transform.rotate(
          angle: heading * math.pi / 180,
          child: Icon(
            Icons.navigation_rounded,
            color: color,
            size: 36,
            shadows: [
              Shadow(
                color: color.withValues(alpha: 0.4),
                blurRadius: 8,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Destination marker ───────────────────────────────────────────────────────
class _DestinationMarker extends StatelessWidget {
  final String name;
  const _DestinationMarker({required this.name});

  static const _color = Color(0xFF1B5E20);

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: _color,
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: _color.withValues(alpha: 0.4),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            name,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 2),
        const Icon(Icons.location_pin, color: _color, size: 36),
      ],
    );
  }
}

// ── Legend dot ───────────────────────────────────────────────────────────────
class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label,
            style:
                const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

// ── Info tile (bottom panel) ─────────────────────────────────────────────────
class _InfoTile extends StatelessWidget {
  final Color color;
  final String label;
  final String distance;
  final String durationText;
  final int? durationSeconds;
  final bool arrived;

  const _InfoTile({
    required this.color,
    required this.label,
    required this.distance,
    required this.durationText,
    required this.durationSeconds,
    required this.arrived,
  });

  String _arrivalTime() {
    final secs = durationSeconds;
    if (secs == null) return '--';
    final arrival = DateTime.now().add(Duration(seconds: secs));
    final h = arrival.hour;
    final m = arrival.minute.toString().padLeft(2, '0');
    final period = h >= 12 ? 'PM' : 'AM';
    final hour = h % 12 == 0 ? 12 : h % 12;
    return '$hour:$m $period';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Name row
          Row(
            children: [
              Icon(Icons.navigation_rounded, color: color, size: 14),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: color,
                      fontSize: 13),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          if (arrived)
            Container(
              width: double.infinity,
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.green.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text('Arrived! 🎉',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: Colors.green,
                      fontWeight: FontWeight.bold,
                      fontSize: 13)),
            )
          else ...[
            // Big duration
            Text(
              durationText,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            // Arrival clock time
            Row(
              children: [
                const Icon(Icons.access_time_rounded,
                    size: 12, color: Colors.grey),
                const SizedBox(width: 3),
                Text(
                  'Arrives ${_arrivalTime()}',
                  style: const TextStyle(
                      color: Colors.grey,
                      fontSize: 11,
                      fontWeight: FontWeight.w500),
                ),
              ],
            ),
            const SizedBox(height: 6),
            // Distance
            Row(
              children: [
                const Icon(Icons.straighten_rounded,
                    size: 12, color: Colors.grey),
                const SizedBox(width: 3),
                Text(
                  distance,
                  style: const TextStyle(
                      color: Colors.grey,
                      fontSize: 11,
                      fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
