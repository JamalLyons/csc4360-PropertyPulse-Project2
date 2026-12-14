import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:property_pulse/models/listing.dart';
import 'package:property_pulse/models/listing_search.dart';
import 'package:property_pulse/models/user_profile.dart';
import 'package:property_pulse/screens/explore_screen.dart';
import 'package:property_pulse/services/listing_service.dart';

import 'support/memory_listing_repository.dart';

/// Fails the first [failures] published-listing queries, then behaves normally.
class _FlakyRepository extends MemoryListingRepository {
  _FlakyRepository(this.failures);

  int failures;

  @override
  Stream<List<Listing>> watchPublished(ListingSearchFilters filters) {
    if (failures > 0) {
      failures--;
      return Stream.error(FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      ));
    }
    return super.watchPublished(filters);
  }
}

void main() {
  testWidgets('a failed search keeps the filters visible and can be retried',
      (tester) async {
    tester.view.physicalSize = const Size(500, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = _FlakyRepository(1);
    await repository.upsert(Listing(
      id: 'listing-1',
      sellerId: 'seller-1',
      title: 'Midtown condo',
      description: 'Sunny two-bedroom condo near the park.',
      price: 400000,
      city: 'Atlanta',
      cityKey: cityKeyOf('Atlanta'),
      propertyType: PropertyType.condo,
      amenities: const ['pool'],
      status: ListingStatus.published,
      imageUrls: const [],
    ));
    final service = ListingService(
      repository: repository,
      imageUploader: RecordingUploader(),
    );

    await tester.pumpWidget(MaterialApp(
      home: ExploreScreen(
        currentUserUid: 'seller-1',
        role: UserRole.seller,
        listingService: service,
      ),
    ));
    await tester.pump();

    expect(find.byKey(const Key('listing-error-message')), findsOneWidget);
    expect(find.textContaining('permission-denied'), findsOneWidget);
    expect(find.byKey(const Key('filter-city')), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('retry-search')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('retry-search')));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('listing-error-message')), findsNothing);
    expect(find.text('Midtown condo'), findsOneWidget);
  });
}
