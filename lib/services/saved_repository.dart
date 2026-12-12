import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/saved_listing.dart';

/// Persistence for `users/{uid}/saved/{listingId}`. Widget tests supply an
/// in-memory one.
abstract class SavedRepository {
  /// Newest first.
  Stream<List<SavedListing>> watchSaved(String uid);

  Stream<bool> watchIsSaved(String uid, String listingId);

  Future<void> save(String uid, String listingId);

  Future<void> remove(String uid, String listingId);
}

class FirestoreSavedRepository implements SavedRepository {
  FirestoreSavedRepository([FirebaseFirestore? firestore])
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _saved(String uid) =>
      _firestore.collection('users').doc(uid).collection('saved');

  @override
  Stream<List<SavedListing>> watchSaved(String uid) {
    return _saved(uid).orderBy('savedAt', descending: true).snapshots().map(
      (snapshot) => [
        for (final doc in snapshot.docs)
          SavedListing.fromMap(doc.data(), id: doc.id),
      ],
    );
  }

  @override
  Stream<bool> watchIsSaved(String uid, String listingId) {
    return _saved(uid).doc(listingId).snapshots().map((doc) => doc.exists);
  }

  @override
  Future<void> save(String uid, String listingId) {
    return _saved(uid).doc(listingId).set({
      'listingId': listingId,
      'savedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> remove(String uid, String listingId) {
    return _saved(uid).doc(listingId).delete();
  }
}
