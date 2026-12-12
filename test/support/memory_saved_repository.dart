import 'dart:async';

import 'package:property_pulse/models/saved_listing.dart';
import 'package:property_pulse/services/saved_repository.dart';

class MemorySavedRepository implements SavedRepository {
  /// uid -> listingId -> bookmark.
  final Map<String, Map<String, SavedListing>> items = {};
  final _changes = StreamController<void>.broadcast();
  var _clock = 0;

  void _emit() {
    if (!_changes.isClosed) _changes.add(null);
  }

  List<SavedListing> _list(String uid) {
    final saved = [...?items[uid]?.values];
    saved.sort((a, b) => b.savedAt!.compareTo(a.savedAt!));
    return saved;
  }

  @override
  Stream<List<SavedListing>> watchSaved(String uid) async* {
    yield _list(uid);
    await for (final _ in _changes.stream) {
      yield _list(uid);
    }
  }

  @override
  Stream<bool> watchIsSaved(String uid, String listingId) async* {
    yield items[uid]?.containsKey(listingId) ?? false;
    await for (final _ in _changes.stream) {
      yield items[uid]?.containsKey(listingId) ?? false;
    }
  }

  @override
  Future<void> save(String uid, String listingId) async {
    items.putIfAbsent(uid, () => {})[listingId] = SavedListing(
      listingId: listingId,
      savedAt: DateTime.utc(2026, 1, 1).add(Duration(seconds: _clock++)),
    );
    _emit();
  }

  @override
  Future<void> remove(String uid, String listingId) async {
    items[uid]?.remove(listingId);
    _emit();
  }
}
