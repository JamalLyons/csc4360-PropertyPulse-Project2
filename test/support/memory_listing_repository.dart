import 'dart:async';

import 'package:property_pulse/models/listing.dart';
import 'package:property_pulse/models/listing_search.dart';
import 'package:property_pulse/services/listing_image_uploader.dart';
import 'package:property_pulse/services/listing_repository.dart';

class MemoryListingRepository implements ListingRepository {
  final Map<String, Listing> items = {};
  final _changes = StreamController<void>.broadcast();
  var _next = 0;

  void _emit() {
    if (!_changes.isClosed) _changes.add(null);
  }

  @override
  String newId() => 'listing-${_next++}';

  @override
  Future<Listing?> get(String id) async => items[id];

  @override
  Future<void> upsert(Listing listing) async {
    items[listing.id] = listing;
    _emit();
  }

  @override
  Stream<Listing?> watchById(String id) async* {
    yield items[id];
    await for (final _ in _changes.stream) {
      yield items[id];
    }
  }

  @override
  Stream<List<Listing>> watchPublished(ListingSearchFilters filters) async* {
    yield _published(filters);
    await for (final _ in _changes.stream) {
      yield _published(filters);
    }
  }

  @override
  Stream<List<Listing>> watchOwned(String sellerId) async* {
    yield _owned(sellerId);
    await for (final _ in _changes.stream) {
      yield _owned(sellerId);
    }
  }

  List<Listing> _published(ListingSearchFilters filters) => [
        for (final listing in items.values)
          if (listingMatchesSearch(listing, filters)) listing,
      ];

  List<Listing> _owned(String sellerId) => [
        for (final listing in items.values)
          if (listing.sellerId == sellerId) listing,
      ];
}

class RecordingUploader implements ListingImageUploader {
  int uploads = 0;

  @override
  Future<UploadedListingImage> upload({
    required String sellerId,
    required String listingId,
    required ListingImageDraft image,
    required bool forceFailure,
    required void Function(double progress) onProgress,
  }) async {
    if (forceFailure) onProgress(0.4);
    ListingImageGuard.check(
      byteLength: image.bytes.length,
      contentType: image.contentType,
      forceFailure: forceFailure,
    );
    uploads += 1;
    onProgress(1);
    return UploadedListingImage(
      url: 'https://example.test/${image.fileName}',
      path: 'listings/$sellerId/$listingId/${image.fileName}',
    );
  }
}
