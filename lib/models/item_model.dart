import 'package:cloud_firestore/cloud_firestore.dart';

enum ItemStatus { lost, found }

class ItemModel {
  final String id;
  final String name;
  final String description;
  final String category;
  final String buildingId; // matches CampusPin.id
  final String locationDetail; // e.g. "Cafeteria Table near Exit"
  final ItemStatus status;
  final DateTime postedAt;
  final String ownerId;
  final bool hasPhoto;
  final String? claimedBy;

  /// True once an admin approved the pending claim and the item was handed
  /// back to its owner. Returned items are hidden from the public feed/map.
  final bool isReturned;

  /// True while a change to this item is saved on the phone but not yet
  /// confirmed by the server (e.g. it was made offline).
  final bool hasPendingWrites;

  const ItemModel({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.buildingId,
    required this.locationDetail,
    required this.status,
    required this.postedAt,
    required this.ownerId,
    this.hasPhoto = false,
    this.claimedBy,
    this.isReturned = false,
    this.hasPendingWrites = false,
  });

  bool get isClaimed => claimedBy != null;

  ItemModel copyWith({
    String? id,
    String? ownerId,
    DateTime? postedAt,
    String? claimedBy,
    bool clearClaim = false,
    bool? isReturned,
    bool? hasPendingWrites,
  }) =>
      ItemModel(
        id: id ?? this.id,
        name: name,
        description: description,
        category: category,
        buildingId: buildingId,
        locationDetail: locationDetail,
        status: status,
        postedAt: postedAt ?? this.postedAt,
        ownerId: ownerId ?? this.ownerId,
        hasPhoto: hasPhoto,
        claimedBy: clearClaim ? null : (claimedBy ?? this.claimedBy),
        isReturned: isReturned ?? this.isReturned,
        hasPendingWrites: hasPendingWrites ?? this.hasPendingWrites,
      );

  factory ItemModel.fromMap(
    String id,
    Map<String, dynamic> data, {
    bool hasPendingWrites = false,
  }) {
    final posted = data['postedAt'];
    return ItemModel(
      id: id,
      name: (data['name'] as String?) ?? '',
      description: (data['description'] as String?) ?? '',
      category: (data['category'] as String?) ?? 'Other',
      buildingId: (data['buildingId'] as String?) ?? '',
      locationDetail: (data['locationDetail'] as String?) ?? '',
      status: data['status'] == 'found' ? ItemStatus.found : ItemStatus.lost,
      postedAt: posted is Timestamp ? posted.toDate() : DateTime.now(),
      ownerId: (data['ownerId'] as String?) ?? '',
      hasPhoto: (data['hasPhoto'] as bool?) ?? false,
      claimedBy: data['claimedBy'] as String?,
      isReturned: (data['isReturned'] as bool?) ?? false,
      hasPendingWrites: hasPendingWrites,
    );
  }

  factory ItemModel.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) =>
      ItemModel.fromMap(
        doc.id,
        doc.data() ?? const <String, dynamic>{},
        hasPendingWrites: doc.metadata.hasPendingWrites,
      );

  /// postedAt uses the phone's clock rather than a server timestamp, so an
  /// item posted offline gets its real posting time and sorts correctly
  /// before it syncs.
  Map<String, dynamic> toFirestore() => {
        'name': name,
        'description': description,
        'category': category,
        'buildingId': buildingId,
        'locationDetail': locationDetail,
        'status': status.name,
        'postedAt': Timestamp.fromDate(postedAt),
        'ownerId': ownerId,
        'hasPhoto': hasPhoto,
        'claimedBy': claimedBy,
        'isReturned': isReturned,
      };

  String get timeAgo {
    final d = DateTime.now().difference(postedAt);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    if (d.inHours < 24) return '${d.inHours}h ago';
    return '${d.inDays}d ago';
  }

  String get preciseTime {
    final h = postedAt.hour % 12 == 0 ? 12 : postedAt.hour % 12;
    final m = postedAt.minute.toString().padLeft(2, '0');
    final ap = postedAt.hour >= 12 ? 'PM' : 'AM';
    return '${postedAt.year}-${postedAt.month.toString().padLeft(2, '0')}-'
        '${postedAt.day.toString().padLeft(2, '0')}  $h:$m $ap';
  }
}

class CampusPin {
  final String id;
  final String room;
  final double dx;
  final double dy;
  const CampusPin(this.id, this.room, this.dx, this.dy);
}
