import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../models/listing.dart';
import '../models/listing_search.dart';
import '../models/user_profile.dart';
import 'listing_image_uploader.dart';
import 'listing_repository.dart';

/// Creates, edits, publishes, and archives listings, then searches them.
class ListingService {
  ListingService({
    ListingRepository? repository,
    ListingImageUploader? imageUploader,
    FirebaseFirestore? firestore,
    FirebaseStorage? storage,
  })  : _repository = repository ?? FirestoreListingRepository(firestore),
        _images = imageUploader ?? FirebaseListingImageUploader(storage);

  final ListingRepository _repository;
  final ListingImageUploader _images;

  Stream<List<Listing>> watchPublished(ListingSearchFilters filters) {
    final plan = ListingQueryPlan.from(filters);
    if (plan.validationError != null) {
      return Stream.error(ListingValidationException([plan.validationError!]));
    }
    return _repository.watchPublished(filters);
  }

  Stream<List<Listing>> watchOwned(String sellerId) {
    return _repository.watchOwned(sellerId);
  }

  Future<Listing?> getListing(String id) => _repository.get(id);

  Stream<Listing?> watchListing(String id) => _repository.watchById(id);

  /// Writes a new listing or replaces one the signed-in seller owns.
  ///
  /// New images upload only after validation. A forced failure leaves the
  /// stored listing unchanged.
  Future<Listing> save({
    required String currentUserUid,
    required UserRole role,
    required Listing draft,
    List<ListingImageDraft> newImages = const [],
    bool forceUploadFailure = false,
    void Function(int index, int total, double progress)? onProgress,
  }) async {
    final existing = draft.id.isEmpty ? null : await _repository.get(draft.id);
    if (existing == null) {
      ListingAccess.assertCanCreate(role);
    } else {
      ListingAccess.assertCanEdit(
        currentUserUid: currentUserUid,
        role: role,
        sellerId: existing.sellerId,
      );
    }

    final publishing = draft.status == ListingStatus.published;
    final errors = ListingValidators.validate(
      draft,
      publishing: publishing,
      pendingImageCount: newImages.length,
    );
    if (errors.isNotEmpty) throw ListingValidationException(errors);

    final sellerId = existing?.sellerId ?? currentUserUid;
    final id = existing?.id ?? _repository.newId();
    final uploaded = <UploadedListingImage>[];
    for (var i = 0; i < newImages.length; i++) {
      uploaded.add(
        await _images.upload(
          sellerId: sellerId,
          listingId: id,
          image: newImages[i],
          forceFailure: forceUploadFailure,
          onProgress: (progress) => onProgress?.call(
            i,
            newImages.length,
            progress,
          ),
        ),
      );
    }

    final saved = draft.copyWith(
      id: id,
      sellerId: sellerId,
      imageUrls: [
        ...draft.imageUrls,
        for (final image in uploaded) image.url,
      ],
      createdAt: existing?.createdAt,
    );
    await _repository.upsert(saved);
    return saved;
  }

  Future<Listing> setStatus({
    required String currentUserUid,
    required UserRole role,
    required String listingId,
    required ListingStatus status,
  }) async {
    final existing = await _repository.get(listingId);
    if (existing == null) {
      throw const ListingValidationException(['Listing was not found.']);
    }
    return save(
      currentUserUid: currentUserUid,
      role: role,
      draft: existing.copyWith(status: status),
    );
  }
}
