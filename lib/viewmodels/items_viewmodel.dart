import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/item_model.dart';
import '../models/user_model.dart';
import '../services/item_service.dart';

/// Items for the signed-in user, backed by Firestore with offline support.
///
/// Every action updates the list on screen at once and hands the write to
/// Firestore, which keeps it on the phone and sends it when there is a
/// connection. Actions still return an error message or null right away, so
/// screens do not have to wait for the network.
class ItemsViewModel extends ChangeNotifier {
  ItemsViewModel(this._service, {Stream<String?>? authUid}) {
    _authSub = authUid?.listen(bindUser);
  }

  final ItemService _service;
  StreamSubscription<String?>? _authSub;
  StreamSubscription<ItemsSnapshot>? _itemsSub;
  String? _uid;

  /// Increases on every sign-in/out so results of writes from an earlier
  /// session are ignored.
  int _session = 0;

  List<ItemModel> _items = const [];
  bool _offline = false;
  int _inFlight = 0;

  final _syncErrors = StreamController<String>.broadcast();

  String _query = '';
  String _category = 'All';

  static const filterCategories = ['All', 'Electronics', 'Wallets', 'Keys'];
  static const reportCategories = [
    'Electronics', 'Wallets', 'Keys', 'Books', 'IDs', 'Other'
  ];

  List<CampusPin> get pins => ItemService.pins;
  String get query => _query;
  String get category => _category;
  List<ItemModel> get all => List.unmodifiable(_items);

  // ---- Sync status ----

  /// True when the last item update came from the phone's copy because the
  /// server could not be reached.
  bool get isOffline => _offline;

  /// Changes saved on the phone that the server has not confirmed yet.
  /// Changes made in this session are counted directly; items edited in an
  /// earlier session (before the app was closed) still carry Firestore's
  /// pending flag, so the larger of the two is shown.
  int get pendingChanges {
    final flagged = _items.where((i) => i.hasPendingWrites).length;
    return _inFlight > flagged ? _inFlight : flagged;
  }

  /// Messages for changes the server refused, such as a claim that lost
  /// to someone else's claim made at the same time.
  Stream<String> get syncErrors => _syncErrors.stream;

  /// Starts showing items for [uid], or clears them when signed out. The
  /// security rules only let signed-in users read items.
  void bindUser(String? uid) {
    if (uid == _uid && (uid == null || _itemsSub != null)) return;
    _uid = uid;
    _session++;
    _itemsSub?.cancel();
    _itemsSub = null;
    _items = const [];
    _offline = false;
    _inFlight = 0;
    if (uid != null) {
      final session = _session;
      _itemsSub = _service.watchItems().listen(
        (snap) {
          _items = snap.items;
          _offline = snap.fromCache;
          notifyListeners();
        },
        onError: (Object error) {
          // Signing out can briefly race the listener; ignore that.
          if (session != _session) return;
          _report('Could not load items: ${_describe(error)}');
        },
      );
    }
    notifyListeners();
  }

  List<ItemModel> get filtered {
    final q = _query.trim().toLowerCase();
    final list = _items.where((i) {
      final catOk = _category == 'All' || i.category == _category;
      final qOk = q.isEmpty ||
          i.name.toLowerCase().contains(q) ||
          i.description.toLowerCase().contains(q) ||
          i.locationDetail.toLowerCase().contains(q);
      return !i.isReturned && catOk && qOk;
    }).toList()
      ..sort((a, b) => b.postedAt.compareTo(a.postedAt));
    return list;
  }

  ItemModel? byId(String id) {
    for (final i in _items) {
      if (i.id == id) return i;
    }
    return null;
  }

  CampusPin? pinById(String? id) {
    for (final p in pins) {
      if (p.id == id) return p;
    }
    return null;
  }

  List<ItemModel> itemsAt(String buildingId) => _items
      .where((i) => i.buildingId == buildingId && !i.isReturned)
      .toList();

  List<ItemModel> activePostsOf(UserModel? u) =>
      u == null
          ? []
          : _items.where((i) => i.ownerId == u.id && !i.isReturned).toList();

  List<ItemModel> claimHistoryOf(UserModel? u) =>
      u == null ? [] : _items.where((i) => i.claimedBy == u.id).toList();

  void setQuery(String v) {
    _query = v;
    notifyListeners();
  }

  void setCategory(String c) {
    _category = c;
    notifyListeners();
  }

  // ---- Report validation ----
  String? validateRequired(String? v, String label) =>
      (v == null || v.trim().isEmpty) ? 'Enter $label' : null;

  void publish({
    required UserModel owner,
    required ItemStatus status,
    required String name,
    required String category,
    required String buildingId,
    required String locationDetail,
    required String description,
    required bool hasPhoto,
  }) {
    final item = ItemModel(
      id: _service.newId(),
      name: name.trim(),
      description: description.trim(),
      category: category,
      buildingId: buildingId,
      locationDetail: locationDetail.trim(),
      status: status,
      postedAt: DateTime.now(),
      ownerId: owner.id,
      hasPhoto: hasPhoto,
      hasPendingWrites: true,
    );
    _items = [item, ..._items];
    _write(
      () => _service.create(item),
      onFail: (e) => 'Your report "${item.name}" could not be saved: '
          '${_describe(e)}',
    );
  }

  /// Debug helper for a new, empty project: posts the sample items as the
  /// given admin. The rules only allow posting items as yourself.
  String? addDemoItems(UserModel? actor) {
    final denied = _requireAdmin(actor);
    if (denied != null) return denied;
    final now = DateTime.now();
    final base = _service.seed();
    final created = [
      for (final s in base)
        s.copyWith(
          id: _service.newId(),
          ownerId: actor!.id,
          // Keep the sample's relative age.
          postedAt: now.subtract(
            base.first.postedAt.difference(s.postedAt).abs() +
                const Duration(minutes: 10),
          ),
          hasPendingWrites: true,
        ),
    ];
    _items = [...created, ..._items];
    for (final item in created) {
      _write(
        () => _service.create(item),
        onFail: (e) => 'Could not add demo items: ${_describe(e)}',
      );
    }
    return null;
  }

  // ---- Admin moderation ----
  // Every method re-checks the actor's role so a non-admin can never trigger
  // these, even if a screen is wired up incorrectly. The security rules
  // enforce the same thing on the server.

  /// Claims waiting for an admin decision.
  int get pendingClaimCount =>
      _items.where((i) => i.isClaimed && !i.isReturned).length;

  String? _requireAdmin(UserModel? actor) =>
      (actor?.isAdmin ?? false) ? null : 'Admin access required.';

  /// Permanently removes a post. Returns an error message, or null on success.
  String? deleteItem(String itemId, UserModel? actor) {
    final denied = _requireAdmin(actor);
    if (denied != null) return denied;
    final item = byId(itemId);
    if (item == null) return 'Item not found.';
    _items = _items.where((i) => i.id != itemId).toList();
    _write(
      () => _service.delete(itemId),
      onFail: (e) => 'Could not delete "${item.name}": ${_describe(e)}',
    );
    return null;
  }

  /// Clears a pending claim so someone else can claim the item again.
  String? rejectClaim(String itemId, UserModel? actor) {
    final denied = _requireAdmin(actor);
    if (denied != null) return denied;
    final item = byId(itemId);
    if (item == null) return 'Item not found.';
    if (!item.isClaimed || item.isReturned) return 'There is no pending claim.';
    _replace(itemId, (i) => i.copyWith(clearClaim: true, hasPendingWrites: true));
    _write(
      () => _service.clearClaim(itemId),
      onFail: (e) => 'Could not reject the claim on "${item.name}": '
          '${_describe(e)}',
    );
    return null;
  }

  /// Verifies the claim: marks the item as returned to the claimant.
  String? approveClaim(String itemId, UserModel? actor) {
    final denied = _requireAdmin(actor);
    if (denied != null) return denied;
    final item = byId(itemId);
    if (item == null) return 'Item not found.';
    if (!item.isClaimed || item.isReturned) return 'There is no pending claim.';
    _replace(itemId, (i) => i.copyWith(isReturned: true, hasPendingWrites: true));
    _write(
      () => _service.markReturned(itemId),
      onFail: (e) => 'Could not approve the claim on "${item.name}": '
          '${_describe(e)}',
    );
    return null;
  }

  /// Returns an error message, or null on success.
  String? claim(String itemId, UserModel user) {
    final item = byId(itemId);
    if (item == null) return 'Item not found.';
    if (item.isClaimed) return 'A claim is already pending.';
    if (item.ownerId == user.id) return 'You posted this item.';
    _replace(
      itemId,
      (i) => i.copyWith(claimedBy: user.id, hasPendingWrites: true),
    );
    _write(
      () => _service.claim(itemId, user.id),
      onFail: (e) => _isDenied(e)
          ? 'Someone may have claimed "${item.name}" first. '
              'Your claim was undone.'
          : 'Your claim on "${item.name}" could not be sent: ${_describe(e)}',
    );
    return null;
  }

  // ---- Helpers ----

  void _replace(String id, ItemModel Function(ItemModel) change) {
    _items = [for (final i in _items) if (i.id == id) change(i) else i];
  }

  /// Starts a write without waiting for the server. Firestore applies it to
  /// the phone's copy straight away; the future only finishes once the
  /// server accepts or refuses it, which may be much later when offline.
  void _write(
    Future<void> Function() action, {
    required String Function(Object error) onFail,
  }) {
    final session = _session;
    _inFlight++;
    notifyListeners();
    Future<void> future;
    try {
      future = action();
    } catch (e) {
      future = Future.error(e);
    }
    future.then((_) {
      if (session != _session) return;
      _inFlight--;
      notifyListeners();
    }, onError: (Object e) {
      if (session != _session) return;
      _inFlight--;
      notifyListeners();
      _report(onFail(e));
    });
  }

  void _report(String message) {
    if (!_syncErrors.isClosed) _syncErrors.add(message);
  }

  bool _isDenied(Object e) =>
      e is FirebaseException && e.code == 'permission-denied';

  String _describe(Object e) {
    if (e is FirebaseException) {
      return switch (e.code) {
        'permission-denied' => 'the server refused the change.',
        'not-found' => 'the item no longer exists.',
        _ => e.message ?? e.code,
      };
    }
    return e.toString().replaceFirst('Exception: ', '');
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _itemsSub?.cancel();
    _syncErrors.close();
    super.dispose();
  }
}
