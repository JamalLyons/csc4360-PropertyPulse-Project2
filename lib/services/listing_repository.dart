import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/listing.dart';
import '../models/listing_search.dart';

/// Persistence for `listings/{listingId}`. Widget tests supply an in-memory one.
abstract class ListingRepository {
  String newId();

  Future<Listing?> get(String id);

  Stream<Listing?> watchById(String id);

  Future<void> upsert(Listing listing);

  Stream<List<Listing>> watchPublished(ListingSearchFilters filters);

  Stream<List<Listing>> watchOwned(String sellerId);
}

class FirestoreListingRepository implements ListingRepository {
  FirestoreListingRepository([FirebaseFirestore? firestore])
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _listings =>
      _firestore.collection('listings');

  @override
  String newId() => _listings.doc().id;

  @override
  Future<Listing?> get(String id) async {
    final snapshot = await _listings.doc(id).get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    return Listing.fromMap(data, id: snapshot.id);
  }

  @override
  Stream<Listing?> watchById(String id) {
    return _listings.doc(id).snapshots().map((snapshot) {
      final data = snapshot.data();
      if (!snapshot.exists || data == null) return null;
      return Listing.fromMap(data, id: snapshot.id);
    });
  }

  @override
  Future<void> upsert(Listing listing) async {
    await _listings.doc(listing.id).set({
      ...listing.toMap(),
      'createdAt': listing.createdAt == null
          ? FieldValue.serverTimestamp()
          : Timestamp.fromDate(listing.createdAt!),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Stream<List<Listing>> watchPublished(ListingSearchFilters filters) {
    final plan = ListingQueryPlan.from(filters);
    Query<Map<String, dynamic>> query = _listings.where(
      'status',
      isEqualTo: ListingStatus.published.name,
    );
    if (plan.cityKey != null) {
      query = query.where('cityKey', isEqualTo: plan.cityKey);
    }
    if (plan.propertyType != null) {
      query = query.where('propertyType', isEqualTo: plan.propertyType!.name);
    }
    if (plan.indexedAmenity != null) {
      query = query.where('amenities', arrayContains: plan.indexedAmenity);
    }
    if (plan.minPrice != null) {
      query = query.where('price', isGreaterThanOrEqualTo: plan.minPrice);
    }
    if (plan.maxPrice != null) {
      query = query.where('price', isLessThanOrEqualTo: plan.maxPrice);
    }
    query = query.orderBy('price');

    return query.snapshots().map((snapshot) {
      final listings = [
        for (final doc in snapshot.docs)
          Listing.fromMap(doc.data(), id: doc.id),
      ];
      return plan.retainLocalMatches(listings);
    });
  }

  @override
  Stream<List<Listing>> watchOwned(String sellerId) {
    return _listings.where('sellerId', isEqualTo: sellerId).snapshots().map(
      (snapshot) {
        final listings = [
          for (final doc in snapshot.docs)
            Listing.fromMap(doc.data(), id: doc.id),
        ];
        listings.sort((a, b) {
          final aTime = a.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          final bTime = b.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          return bTime.compareTo(aTime);
        });
        return listings;
      },
    );
  }
}
