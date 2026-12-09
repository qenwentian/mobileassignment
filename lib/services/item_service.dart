import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

import '../models/item_model.dart';

/// One delivery of the items list.
class ItemsSnapshot {
  const ItemsSnapshot(this.items, {this.fromCache = false});
  final List<ItemModel> items;

  /// True when the data came from the phone's copy because the server could
  /// not be reached, which is how the app knows it is offline.
  final bool fromCache;
}

/// Lost & found items stored in the Firestore `items` collection.
///
/// Firestore's offline mode (turned on in main.dart) does the offline work:
/// every write below is applied to the phone's copy at once, survives the
/// app being closed, and is sent to the server when the connection returns.
/// The returned futures complete only once the server has accepted the
/// change, so callers must not wait on them before updating the screen.
class ItemService {
  ItemService({FirebaseFirestore? firestore}) : _dbOverride = firestore;

  final FirebaseFirestore? _dbOverride;

  bool get _available => _dbOverride != null || Firebase.apps.isNotEmpty;
  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _items =>
      _db.collection('items');

  Stream<ItemsSnapshot> watchItems() {
    if (!_available) return const Stream<ItemsSnapshot>.empty();
    return _items
        .orderBy('postedAt', descending: true)
        // Metadata changes tell us when items stop being "not synced" and
        // when the connection drops or returns.
        .snapshots(includeMetadataChanges: true)
        .map(
          (snap) => ItemsSnapshot(
            snap.docs.map(ItemModel.fromFirestore).toList(),
            fromCache: snap.metadata.isFromCache,
          ),
        );
  }

  /// A new document id, generated on the phone so it works offline.
  String newId() => _available
      ? _items.doc().id
      : 'i${DateTime.now().microsecondsSinceEpoch}';

  Future<void> create(ItemModel item) =>
      _items.doc(item.id).set(item.toFirestore());

  /// Security rules only accept this if nobody else's claim reached the
  /// server first (transactions do not work offline, so the rules do the
  /// check).
  Future<void> claim(String itemId, String uid) =>
      _items.doc(itemId).update({'claimedBy': uid});

  Future<void> clearClaim(String itemId) =>
      _items.doc(itemId).update({'claimedBy': null});

  Future<void> markReturned(String itemId) =>
      _items.doc(itemId).update({'isReturned': true});

  Future<void> delete(String itemId) => _items.doc(itemId).delete();

  static const pins = <CampusPin>[
    CampusPin('Library', 'Main Library, 2nd Fl', .25, .25),
    CampusPin('Cafeteria', 'Student Center', .72, .28),
    CampusPin('Geology Bldg', 'Lab 302', .28, .62),
    CampusPin('Science Bldg', '2nd Floor Hallway', .76, .62),
    CampusPin('Security Office', 'Campus Security Office Rm 104', .5, .45),
  ];
  /// Sample items for demos and tests. In the app they are only added to
  /// Firestore from the debug-only "Add demo items" button on the Admin tab.
  List<ItemModel> seed() {
    final n = DateTime.now();
    return [
      ItemModel(
        id: 'i1',
        name: 'MacBook Pro',
        description: 'Blue protective case; found in Lab 302.',
        category: 'Electronics',
        buildingId: 'Geology Bldg',
        locationDetail: 'Geology Building, Lab 302',
        status: ItemStatus.found,
        postedAt: n.subtract(const Duration(minutes: 10)),
        ownerId: 'u2',
      ),
      ItemModel(
        id: 'i2',
        name: 'Sony WH-1000XM4 Headphones',
        description: 'Black over-ear headphones left in a carrying case.',
        category: 'Electronics',
        buildingId: 'Library',
        locationDetail: 'Main Library, reading area',
        status: ItemStatus.lost,
        postedAt: n.subtract(const Duration(hours: 2)),
        ownerId: 'u2',
      ),
      ItemModel(
        id: 'i3',
        name: 'Brown Leather Wallet',
        description: 'Contains a student ID and blue transit card.',
        category: 'Wallets',
        buildingId: 'Cafeteria',
        locationDetail: 'Near the cafeteria exit',
        status: ItemStatus.lost,
        postedAt: n.subtract(const Duration(hours: 4)),
        ownerId: 'u3',
      ),
      ItemModel(
        id: 'i4',
        name: 'Car Key with Blue Lanyard',
        description: 'Toyota key fob with a small silver whistle.',
        category: 'Keys',
        buildingId: 'Library',
        locationDetail: 'Library, third floor study area',
        status: ItemStatus.lost,
        postedAt: n.subtract(const Duration(hours: 6)),
        ownerId: 'u1',
      ),
      ItemModel(
        id: 'i5',
        name: 'Student ID Card',
        description: 'ID card found near the main entrance.',
        category: 'ID Cards',
        buildingId: 'Science Bldg',
        locationDetail: 'Science Building entrance',
        status: ItemStatus.found,
        postedAt: n.subtract(const Duration(hours: 8)),
        ownerId: 'u2',
      ),
      ItemModel(
        id: 'i6',
        name: 'Black Umbrella',
        description: 'Compact black umbrella with a curved handle.',
        category: 'Accessories',
        buildingId: 'Cafeteria',
        locationDetail: 'Student Center lobby',
        status: ItemStatus.lost,
        postedAt: n.subtract(const Duration(hours: 10)),
        ownerId: 'u3',
      ),
      ItemModel(
        id: 'i7',
        name: 'Stainless Steel Water Bottle',
        description: 'Silver bottle with a small mountain sticker.',
        category: 'Other',
        buildingId: 'Geology Bldg',
        locationDetail: 'Geology Building, classroom 204',
        status: ItemStatus.found,
        postedAt: n.subtract(const Duration(hours: 12)),
        ownerId: 'u2',
      ),
      ItemModel(
        id: 'i8',
        name: 'Wireless Earbuds',
        description: 'White earbuds in a charging case.',
        category: 'Electronics',
        buildingId: 'Library',
        locationDetail: 'Library study area',
        status: ItemStatus.lost,
        postedAt: n.subtract(const Duration(hours: 14)),
        ownerId: 'u3',
      ),
      ItemModel(
        id: 'i9',
        name: 'Blue Notebook',
        description: 'Blue spiral notebook with lecture notes.',
        category: 'Other',
        buildingId: 'Science Bldg',
        locationDetail: 'Campus computer laboratory',
        status: ItemStatus.found,
        postedAt: n.subtract(const Duration(days: 1)),
        ownerId: 'u2',
      ),
    ];
  }
}
