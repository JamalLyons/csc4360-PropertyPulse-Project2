import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:property_pulse/models/listing.dart';
import 'package:property_pulse/models/listing_search.dart';
import 'package:property_pulse/models/user_profile.dart';
import 'package:property_pulse/services/listing_service.dart';

import 'support/memory_listing_repository.dart';

Listing _listing({
  String id = 'listing-1',
  String sellerId = 'seller-1',
  int price = 400000,
  String city = 'Atlanta',
  PropertyType propertyType = PropertyType.condo,
  List<String> amenities = const ['pool'],
  ListingStatus status = ListingStatus.published,
  List<String> imageUrls = const ['https://example.test/a.jpg'],
  String title = 'Midtown condo',
}) {
  return Listing(
    id: id,
    sellerId: sellerId,
    title: title,
    description: 'Sunny two-bedroom condo near the park.',
    price: price,
    city: city,
    cityKey: cityKeyOf(city),
    propertyType: propertyType,
    amenities: amenities,
    status: status,
    imageUrls: imageUrls,
  );
}

void main() {
  group('ListingValidators and image guard', () {
    test('accepts a published listing at the maximum price with one image', () {
      final errors = ListingValidators.validate(
        _listing(price: ListingLimits.maxPrice),
        publishing: true,
      );
      expect(errors, isEmpty);
    });

    test('rejects an empty title, a price above the cap, and publish without an image', () {
      final errors = ListingValidators.validate(
        _listing(
          title: 'A',
          price: ListingLimits.maxPrice + 1,
          imageUrls: const [],
        ),
        publishing: true,
      );
      expect(errors, contains('Title must be at least 3 characters.'));
      expect(
        errors,
        contains('Price must be a whole dollar amount from \$1 to \$100,000,000.'),
      );
      expect(errors, contains('Publish requires at least one image.'));
    });

    test('forced, empty, oversized, and non-image uploads fail before storage', () {
      expect(
        () => ListingImageGuard.check(
          byteLength: 4,
          contentType: 'image/jpeg',
          forceFailure: true,
        ),
        throwsA(isA<ListingImageException>()),
      );
      expect(
        () => ListingImageGuard.check(
          byteLength: ListingLimits.maxImageBytes + 1,
          contentType: 'image/jpeg',
          forceFailure: false,
        ),
        throwsA(isA<ListingImageException>()),
      );
      expect(
        () => ListingImageGuard.check(
          byteLength: 4,
          contentType: 'application/pdf',
          forceFailure: false,
        ),
        throwsA(isA<ListingImageException>()),
      );
      ListingImageGuard.check(
        byteLength: ListingLimits.maxImageBytes,
        contentType: 'image/png',
        forceFailure: false,
      );
    });
  });

  group('Listing search', () {
    test('price bounds are inclusive and a second amenity is local', () {
      final atCap = _listing(price: ListingLimits.maxPrice, amenities: ['pool', 'gym']);
      final filters = ListingSearchFilters(
        minPrice: ListingLimits.maxPrice,
        maxPrice: ListingLimits.maxPrice,
        amenities: const ['pool', 'gym'],
      );
      final plan = ListingQueryPlan.from(filters);

      expect(plan.indexedAmenity, 'pool');
      expect(plan.localAmenities, ['gym']);
      expect(plan.validationError, isNull);
      expect(listingMatchesSearch(atCap, filters), isTrue);
      expect(
        listingMatchesSearch(
          atCap,
          ListingSearchFilters(maxPrice: ListingLimits.maxPrice - 1),
        ),
        isFalse,
      );
      expect(
        plan.retainLocalMatches([_listing(amenities: const ['pool'])]),
        isEmpty,
      );
    });

    test('rejects a minimum price above the maximum', () {
      final plan = ListingQueryPlan.from(
        const ListingSearchFilters(minPrice: 500000, maxPrice: 200000),
      );
      expect(plan.validationError, isNotNull);
      expect(
        listingMatchesSearch(_listing(), const ListingSearchFilters(minPrice: 500000, maxPrice: 200000)),
        isFalse,
      );
    });

    test('city matching ignores case and extra spaces', () {
      expect(
        listingMatchesSearch(
          _listing(city: 'Atlanta'),
          const ListingSearchFilters(city: '  atlanta  '),
        ),
        isTrue,
      );
      expect(
        listingMatchesSearch(
          _listing(),
          const ListingSearchFilters(city: 'Savannah'),
        ),
        isFalse,
      );
    });
  });

  group('ListingService ownership', () {
    late MemoryListingRepository repository;
    late RecordingUploader uploader;
    late ListingService service;

    setUp(() {
      repository = MemoryListingRepository();
      uploader = RecordingUploader();
      service = ListingService(repository: repository, imageUploader: uploader);
    });

    test('a seller can save a draft and another seller cannot change it', () async {
      final saved = await service.save(
        currentUserUid: 'seller-1',
        role: UserRole.seller,
        draft: _listing(id: '', status: ListingStatus.draft, imageUrls: const []),
      );

      expect(saved.sellerId, 'seller-1');
      expect(repository.items, hasLength(1));

      expect(
        () => service.save(
          currentUserUid: 'seller-2',
          role: UserRole.seller,
          draft: saved.copyWith(title: 'Stolen listing'),
        ),
        throwsA(isA<ListingPermissionException>()),
      );
      expect((await repository.get(saved.id))!.title, 'Midtown condo');
    });

    test('a buyer cannot create a listing', () {
      expect(
        () => service.save(
          currentUserUid: 'buyer-1',
          role: UserRole.buyer,
          draft: _listing(id: '', status: ListingStatus.draft, imageUrls: const []),
        ),
        throwsA(isA<ListingPermissionException>()),
      );
      expect(repository.items, isEmpty);
    });

    test('publishing without an image leaves the draft unchanged', () async {
      final saved = await service.save(
        currentUserUid: 'seller-1',
        role: UserRole.seller,
        draft: _listing(id: '', status: ListingStatus.draft, imageUrls: const []),
      );

      expect(
        () => service.setStatus(
          currentUserUid: 'seller-1',
          role: UserRole.seller,
          listingId: saved.id,
          status: ListingStatus.published,
        ),
        throwsA(isA<ListingValidationException>()),
      );
      expect((await repository.get(saved.id))!.status, ListingStatus.draft);
    });

    test('a forced upload failure does not write the listing', () async {
      expect(
        () => service.save(
          currentUserUid: 'seller-1',
          role: UserRole.seller,
          draft: _listing(id: '', imageUrls: const []),
          newImages: [
            ListingImageDraft(
              bytes: Uint8List.fromList([1, 2, 3, 4]),
              contentType: 'image/jpeg',
              fileName: 'kitchen.jpg',
            ),
          ],
          forceUploadFailure: true,
        ),
        throwsA(isA<ListingImageException>()),
      );
      expect(repository.items, isEmpty);
      expect(uploader.uploads, 0);
    });
  });
}
