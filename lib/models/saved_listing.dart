import 'package:cloud_firestore/cloud_firestore.dart';

/// Most saved listings that can be compared at once. Three columns still fit
/// a phone screen without the table turning into a horizontal scroll puzzle.
const int kMaxCompareListings = 3;

/// A bookmark stored at `users/{uid}/saved/{listingId}`.
class SavedListing {
  const SavedListing({required this.listingId, this.savedAt});

  final String listingId;
  final DateTime? savedAt;

  factory SavedListing.fromMap(Map<String, dynamic> map, {required String id}) {
    final savedAt = map['savedAt'];
    return SavedListing(
      listingId: (map['listingId'] as String?) ?? id,
      savedAt: savedAt is Timestamp
          ? savedAt.toDate()
          : savedAt is DateTime
          ? savedAt
          : null,
    );
  }
}
