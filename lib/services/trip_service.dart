import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/trip_model.dart';

class TripService {
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  String get _uid => _auth.currentUser!.uid;
  String get _name =>
      _auth.currentUser?.displayName ?? _auth.currentUser?.email ?? 'User';

  String _generateCode() {
    final code = (1000 + DateTime.now().millisecondsSinceEpoch % 9000).toString();
    return code;
  }

  Future<TripModel> createTrip({
    required String destinationName,
    required double destinationLat,
    required double destinationLng,
  }) async {
    final code = _generateCode();
    final ref = _db.collection('trips').doc();
    final trip = TripModel(
      id: ref.id,
      code: code,
      destinationName: destinationName,
      destinationLat: destinationLat,
      destinationLng: destinationLng,
      hostId: _uid,
      hostName: _name,
      status: 'waiting',
      createdAt: DateTime.now(),
    );
    await ref.set(trip.toMap());
    return trip;
  }

  Future<TripModel> joinTrip(String code) async {
    final query = await _db
        .collection('trips')
        .where('code', isEqualTo: code)
        .where('status', isEqualTo: 'waiting')
        .limit(1)
        .get();

    if (query.docs.isEmpty) {
      throw Exception('Trip not found or already started.');
    }

    final doc = query.docs.first;
    final trip = TripModel.fromDoc(doc);

    if (trip.isFull && trip.guestId != _uid) {
      throw Exception('This trip already has 2 participants.');
    }

    if (trip.hostId == _uid) {
      return trip;
    }

    await doc.reference.update({
      'guestId': _uid,
      'guestName': _name,
    });

    return TripModel.fromDoc(await doc.reference.get());
  }

  Stream<TripModel> tripStream(String tripId) {
    return _db
        .collection('trips')
        .doc(tripId)
        .snapshots()
        .map((doc) => TripModel.fromDoc(doc));
  }

  /// Emits the user's current active/waiting trip, or null if none.
  /// Watches both host and guest roles simultaneously.
  Stream<TripModel?> myActiveTripStream() {
    final ctrl = StreamController<TripModel?>();
    TripModel? hostTrip;
    TripModel? guestTrip;

    void emit() => ctrl.add(hostTrip ?? guestTrip);

    final statuses = ['waiting', 'start_requested', 'active'];

    final hostSub = _db
        .collection('trips')
        .where('hostId', isEqualTo: _uid)
        .where('status', whereIn: statuses)
        .limit(1)
        .snapshots()
        .listen((s) {
      hostTrip =
          s.docs.isNotEmpty ? TripModel.fromDoc(s.docs.first) : null;
      emit();
    });

    final guestSub = _db
        .collection('trips')
        .where('guestId', isEqualTo: _uid)
        .where('status', whereIn: statuses)
        .limit(1)
        .snapshots()
        .listen((s) {
      guestTrip =
          s.docs.isNotEmpty ? TripModel.fromDoc(s.docs.first) : null;
      emit();
    });

    ctrl.onCancel = () {
      hostSub.cancel();
      guestSub.cancel();
    };

    return ctrl.stream;
  }

  Future<void> updateLocation(
      String tripId, double lat, double lng, double heading) async {
    final trip = TripModel.fromDoc(
        await _db.collection('trips').doc(tripId).get());
    final isHost = trip.hostId == _uid;

    final distance = _distanceMeters(
        lat, lng, trip.destinationLat, trip.destinationLng);
    final arrived = distance <= 50;

    if (isHost) {
      await _db.collection('trips').doc(tripId).update({
        'hostLat': lat,
        'hostLng': lng,
        'hostHeading': heading,
        'hostArrived': arrived,
      });
    } else {
      await _db.collection('trips').doc(tripId).update({
        'guestLat': lat,
        'guestLng': lng,
        'guestHeading': heading,
        'guestArrived': arrived,
      });
    }
  }

  Future<void> requestStart(String tripId) async {
    await _db.collection('trips').doc(tripId).update({
      'status': 'start_requested',
      'startRequestedBy': _uid,
    });
  }

  Future<void> acceptStart(String tripId) async {
    await _db.collection('trips').doc(tripId).update({
      'status': 'active',
      'startRequestedBy': null,
    });
  }

  Future<void> rejectStart(String tripId) async {
    await _db.collection('trips').doc(tripId).update({
      'status': 'waiting',
      'startRequestedBy': null,
    });
  }

  Future<void> sendSOS(String tripId, double lat, double lng) async {
    await _db.collection('trips').doc(tripId).update({
      'sosAlert': {
        'fromUserId': _uid,
        'fromUserName': _name,
        'lat': lat,
        'lng': lng,
        'timestamp': FieldValue.serverTimestamp(),
      },
    });
  }

  Future<void> clearSOS(String tripId) async {
    await _db.collection('trips').doc(tripId).update({'sosAlert': null});
  }

  Future<void> endTrip(String tripId) async {
    await _db.collection('trips').doc(tripId).update({
      'status': 'ended',
      'sosAlert': null,
    });
  }

  Future<void> leaveTrip(String tripId) async {
    final trip = TripModel.fromDoc(
        await _db.collection('trips').doc(tripId).get());

    if (trip.hostId == _uid) {
      await endTrip(tripId);
    } else {
      await _db.collection('trips').doc(tripId).update({
        'guestId': null,
        'guestName': null,
        'guestLat': null,
        'guestLng': null,
        'guestArrived': false,
        'status': 'waiting',
        'startRequestedBy': null,
      });
    }
  }

  double _distanceMeters(
      double lat1, double lng1, double lat2, double lng2) {
    const r = 6371000.0;
    final dLat = _rad(lat2 - lat1);
    final dLng = _rad(lng2 - lng1);
    final a = _sin2(dLat / 2) +
        _cos(_rad(lat1)) * _cos(_rad(lat2)) * _sin2(dLng / 2);
    return r * 2 * _atan2(a);
  }

  double _rad(double d) => d * 3.14159265358979 / 180;
  double _sin2(double x) => _sin(x) * _sin(x);
  double _sin(double x) {
    // Simple sin approximation sufficient for small angle checks
    return x - (x * x * x) / 6 + (x * x * x * x * x) / 120;
  }

  double _cos(double x) {
    return 1 - (x * x) / 2 + (x * x * x * x) / 24;
  }

  double _atan2(double x) {
    return 2 * _atan(x / (1 + (1 - x) + 0.000001));
  }

  double _atan(double x) {
    return x / (1 + 0.28125 * x * x);
  }
}
