import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/trip_model.dart';
import '../services/trip_service.dart';
import 'active_trip_screen.dart';

class WaitingRoomScreen extends StatefulWidget {
  final String tripId;
  const WaitingRoomScreen({super.key, required this.tripId});

  @override
  State<WaitingRoomScreen> createState() => _WaitingRoomScreenState();
}

class _WaitingRoomScreenState extends State<WaitingRoomScreen> {
  final _tripService = TripService();
  final _uid = FirebaseAuth.instance.currentUser!.uid;
  bool _startRequestDialogShown = false;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<TripModel>(
      stream: _tripService.tripStream(widget.tripId),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final trip = snapshot.data!;

        if (trip.status == 'ended') {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              Navigator.of(context).popUntil((r) => r.isFirst);
            }
          });
        }

        if (trip.status == 'active') {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => ActiveTripScreen(tripId: widget.tripId),
                ),
              );
            }
          });
        }

        if (trip.isStartRequested &&
            trip.startRequestedBy != _uid &&
            !_startRequestDialogShown) {
          _startRequestDialogShown = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _showStartRequestDialog(trip);
          });
        }

        if (trip.isWaiting) _startRequestDialogShown = false;

        return Scaffold(
          backgroundColor: const Color(0xFFF5F6FA),
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            automaticallyImplyLeading: false,
            title: const Text('Waiting Room',
                style: TextStyle(fontWeight: FontWeight.bold)),
            actions: [
              TextButton.icon(
                onPressed: () => _confirmLeave(trip),
                icon: const Icon(Icons.exit_to_app_rounded,
                    color: Colors.red, size: 18),
                label: const Text('Leave',
                    style: TextStyle(color: Colors.red)),
              ),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                _DestinationCard(trip: trip),
                const SizedBox(height: 16),
                _TripCodeCard(code: trip.code),
                const SizedBox(height: 16),
                _ParticipantsCard(trip: trip, uid: _uid),
                const SizedBox(height: 24),
                _buildStartButton(trip),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStartButton(TripModel trip) {
    final iRequested = trip.startRequestedBy == _uid;
    final partnerRequested =
        trip.isStartRequested && trip.startRequestedBy != _uid;

    String label;
    bool enabled;
    if (!trip.isFull) {
      label = 'Waiting for partner to join...';
      enabled = false;
    } else if (iRequested) {
      label = 'Waiting for partner to accept...';
      enabled = false;
    } else if (partnerRequested) {
      label = 'Partner wants to start — Accept?';
      enabled = false; // handled by dialog
    } else {
      label = 'Start Trip';
      enabled = true;
    }

    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed:
                enabled ? () => _tripService.requestStart(widget.tripId) : null,
            icon: const Icon(Icons.play_arrow_rounded),
            label:
                Text(label, style: const TextStyle(fontSize: 15)),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF6C63FF),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
        if (iRequested) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => _tripService.rejectStart(widget.tripId),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: const BorderSide(color: Colors.red),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('Cancel Request'),
            ),
          ),
        ],
      ],
    );
  }

  void _showStartRequestDialog(TripModel trip) {
    final requesterName = trip.startRequestedBy == trip.hostId
        ? trip.hostName
        : (trip.guestName ?? 'Your partner');
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Start Trip?',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text('$requesterName wants to start the trip.',
            textAlign: TextAlign.center),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _tripService.rejectStart(widget.tripId);
                    setState(() => _startRequestDialogShown = false);
                  },
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Reject'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _tripService.acceptStart(widget.tripId);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF6C63FF),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Accept'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _confirmLeave(TripModel trip) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave Trip?'),
        content: Text(trip.hostId == _uid
            ? 'As the host, leaving will end the trip for both users.'
            : 'Are you sure you want to leave?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);
              await _tripService.leaveTrip(widget.tripId);
              if (mounted) {
                Navigator.of(context).popUntil((r) => r.isFirst);
              }
            },
            child: const Text('Leave'),
          ),
        ],
      ),
    );
  }
}

class _DestinationCard extends StatelessWidget {
  final TripModel trip;
  const _DestinationCard({required this.trip});

  @override
  Widget build(BuildContext context) {
    final dest = LatLng(trip.destinationLat, trip.destinationLng);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          SizedBox(
            height: 160,
            child: FlutterMap(
              options: MapOptions(
                initialCenter: dest,
                initialZoom: 13,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.none,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.my_app',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: dest,
                      child: const Icon(
                        Icons.location_pin,
                        color: Color(0xFF6C63FF),
                        size: 36,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            color: Colors.white,
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                const Icon(Icons.flag_rounded,
                    color: Color(0xFF6C63FF), size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Destination',
                          style: TextStyle(
                              fontSize: 11, color: Colors.grey)),
                      Text(trip.destinationName,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                          overflow: TextOverflow.ellipsis),
                    ],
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

class _TripCodeCard extends StatelessWidget {
  final String code;
  const _TripCodeCard({required this.code});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.05), blurRadius: 8),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Trip Code',
                  style: TextStyle(color: Colors.grey, fontSize: 12)),
              const SizedBox(height: 4),
              Text(
                code,
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 6,
                  color: Color(0xFF6C63FF),
                ),
              ),
            ],
          ),
          const Text('Share this\nwith your\npartner',
              style: TextStyle(color: Colors.grey, fontSize: 12),
              textAlign: TextAlign.right),
        ],
      ),
    );
  }
}

class _ParticipantsCard extends StatelessWidget {
  final TripModel trip;
  final String uid;
  const _ParticipantsCard({required this.trip, required this.uid});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.05), blurRadius: 8),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Participants',
              style:
                  TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 12),
          _ParticipantTile(
            name: trip.hostName,
            label: 'Host',
            isYou: trip.hostId == uid,
            color: const Color(0xFF6C63FF),
            isOnline: true,
          ),
          const SizedBox(height: 8),
          _ParticipantTile(
            name: trip.guestName ?? 'Waiting...',
            label: 'Partner',
            isYou: trip.guestId == uid,
            color: const Color(0xFFFF6584),
            isOnline: trip.guestId != null,
          ),
        ],
      ),
    );
  }
}

class _ParticipantTile extends StatelessWidget {
  final String name;
  final String label;
  final bool isYou;
  final Color color;
  final bool isOnline;

  const _ParticipantTile({
    required this.name,
    required this.label,
    required this.isYou,
    required this.color,
    required this.isOnline,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        CircleAvatar(
          radius: 20,
          backgroundColor: color.withValues(alpha: 0.15),
          child: Text(name[0].toUpperCase(),
              style: TextStyle(
                  color: color, fontWeight: FontWeight.bold)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(name,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600)),
                  if (isYou) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text('You',
                          style: TextStyle(
                              color: color,
                              fontSize: 10,
                              fontWeight: FontWeight.bold)),
                    ),
                  ],
                ],
              ),
              Text(label,
                  style: const TextStyle(
                      color: Colors.grey, fontSize: 12)),
            ],
          ),
        ),
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: isOnline ? Colors.green : Colors.grey.shade300,
            shape: BoxShape.circle,
          ),
        ),
      ],
    );
  }
}
