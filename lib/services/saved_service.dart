import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/saved_listing.dart';
import 'analytics_service.dart';
import 'saved_repository.dart';

/// Saves and unsaves listings on the signed-in user's shortlist.
class SavedService {
  SavedService({
    SavedRepository? repository,
    FirebaseFirestore? firestore,
    AnalyticsService? analytics,
  })  : _repository = repository ?? FirestoreSavedRepository(firestore),
        _analytics = analytics ?? AnalyticsService.instance;

  final SavedRepository _repository;
  final AnalyticsService _analytics;

  Stream<List<SavedListing>> watchSaved(String uid) =>
      _repository.watchSaved(uid);

  Stream<bool> watchIsSaved(String uid, String listingId) =>
      _repository.watchIsSaved(uid, listingId);

  Future<void> save(String uid, String listingId) async {
    await _repository.save(uid, listingId);
    _analytics.listingSaved(listingId);
  }

  Future<void> unsave(String uid, String listingId) =>
      _repository.remove(uid, listingId);

  /// Flips the bookmark and returns whether the listing is now saved.
  Future<bool> toggle(
    String uid,
    String listingId, {
    required bool currentlySaved,
  }) async {
    if (currentlySaved) {
      await unsave(uid, listingId);
      return false;
    }
    await save(uid, listingId);
    return true;
  }
}
