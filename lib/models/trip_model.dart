import 'package:cloud_firestore/cloud_firestore.dart';

class TripModel {
  final String id;
  final String code;
  final String destinationName;
  final double destinationLat;
  final double destinationLng;
  final String hostId;
  final String hostName;
  final String? guestId;
  final String? guestName;
  final String status; // waiting | start_requested | active | ended
  final String? startRequestedBy;
  final double? hostLat;
  final double? hostLng;
  final double hostHeading;
  final bool hostArrived;
  final double? guestLat;
  final double? guestLng;
  final double guestHeading;
  final bool guestArrived;
  final Map<String, dynamic>? sosAlert;
  final DateTime createdAt;

  const TripModel({
    required this.id,
    required this.code,
    required this.destinationName,
    required this.destinationLat,
    required this.destinationLng,
    required this.hostId,
    required this.hostName,
    this.guestId,
    this.guestName,
    required this.status,
    this.startRequestedBy,
    this.hostLat,
    this.hostLng,
    this.hostHeading = 0,
    this.hostArrived = false,
    this.guestLat,
    this.guestLng,
    this.guestHeading = 0,
    this.guestArrived = false,
    this.sosAlert,
    required this.createdAt,
  });

  bool get isFull => guestId != null;
  bool get isActive => status == 'active';
  bool get isWaiting => status == 'waiting';
  bool get isStartRequested => status == 'start_requested';

  factory TripModel.fromDoc(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>;
    return TripModel(
      id: doc.id,
      code: d['code'] ?? '',
      destinationName: d['destinationName'] ?? '',
      destinationLat: (d['destinationLat'] ?? 0.0).toDouble(),
      destinationLng: (d['destinationLng'] ?? 0.0).toDouble(),
      hostId: d['hostId'] ?? '',
      hostName: d['hostName'] ?? '',
      guestId: d['guestId'],
      guestName: d['guestName'],
      status: d['status'] ?? 'waiting',
      startRequestedBy: d['startRequestedBy'],
      hostLat: d['hostLat']?.toDouble(),
      hostLng: d['hostLng']?.toDouble(),
      hostHeading: (d['hostHeading'] ?? 0.0).toDouble(),
      hostArrived: d['hostArrived'] ?? false,
      guestLat: d['guestLat']?.toDouble(),
      guestLng: d['guestLng']?.toDouble(),
      guestHeading: (d['guestHeading'] ?? 0.0).toDouble(),
      guestArrived: d['guestArrived'] ?? false,
      sosAlert: d['sosAlert'],
      createdAt: (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'code': code,
        'destinationName': destinationName,
        'destinationLat': destinationLat,
        'destinationLng': destinationLng,
        'hostId': hostId,
        'hostName': hostName,
        'guestId': guestId,
        'guestName': guestName,
        'status': status,
        'startRequestedBy': startRequestedBy,
        'hostLat': hostLat,
        'hostLng': hostLng,
        'hostHeading': hostHeading,
        'hostArrived': hostArrived,
        'guestLat': guestLat,
        'guestLng': guestLng,
        'guestHeading': guestHeading,
        'guestArrived': guestArrived,
        'sosAlert': sosAlert,
        'createdAt': FieldValue.serverTimestamp(),
      };
}
