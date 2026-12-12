import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:property_pulse/models/listing.dart';
import 'package:property_pulse/models/listing_search.dart';
import 'package:property_pulse/models/user_profile.dart';
import 'package:property_pulse/screens/explore_screen.dart';
import 'package:property_pulse/screens/listing_detail_screen.dart';
import 'package:property_pulse/screens/listing_form_screen.dart';
import 'package:property_pulse/services/listing_service.dart';

import 'support/memory_listing_repository.dart';

Listing _published({
  String city = 'Atlanta',
  List<String> amenities = const ['pool'],
  int price = 400000,
}) {
  return Listing(
    id: 'listing-1',
    sellerId: 'seller-1',
    title: 'Midtown condo',
    description: 'Sunny two-bedroom condo near the park.',
    price: price,
    city: city,
    cityKey: cityKeyOf(city),
    propertyType: PropertyType.condo,
    amenities: amenities,
    status: ListingStatus.published,
    imageUrls: const [],
  );
}

Future<void> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(500, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: home));
  await tester.pump();
}

void main() {
  testWidgets('zero-result search explains the miss and the amenity index limit',
      (tester) async {
    final repository = MemoryListingRepository();
    await repository.upsert(_published());
    final service = ListingService(
      repository: repository,
      imageUploader: RecordingUploader(),
    );

    await _pump(
      tester,
      ExploreScreen(
        currentUserUid: 'buyer-1',
        role: UserRole.buyer,
        listingService: service,
      ),
    );

    expect(find.text('Midtown condo'), findsOneWidget);
    expect(find.byKey(const Key('new-listing')), findsNothing);

    await tester.enterText(find.byKey(const Key('filter-city')), 'Savannah');
    await tester.scrollUntilVisible(
      find.byKey(const Key('apply-filters')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('apply-filters')));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('No listings match these filters'), findsOneWidget);
    expect(find.text('Midtown condo'), findsNothing);

    await tester.tap(find.text('Pool'));
    await tester.tap(find.text('Gym'));
    await tester.tap(find.byKey(const Key('apply-filters')));
    await tester.pump();

    expect(find.text(ListingQueryPlan.extraAmenityNote), findsOneWidget);
  });

  testWidgets('a seller sees New listing and another seller cannot edit',
      (tester) async {
    final repository = MemoryListingRepository();
    await repository.upsert(_published());
    final service = ListingService(
      repository: repository,
      imageUploader: RecordingUploader(),
    );

    await _pump(
      tester,
      ExploreScreen(
        currentUserUid: 'seller-1',
        role: UserRole.seller,
        listingService: service,
      ),
    );
    expect(find.byKey(const Key('new-listing')), findsOneWidget);

    await _pump(
      tester,
      ListingDetailScreen(
        listingId: 'listing-1',
        currentUserUid: 'seller-2',
        role: UserRole.seller,
        listingService: service,
      ),
    );
    expect(find.text('Midtown condo'), findsOneWidget);
    expect(find.byKey(const Key('edit-listing')), findsNothing);
    expect(find.byKey(const Key('archive-listing')), findsNothing);
  });

  testWidgets('publish validates fields, and a forced upload does not save',
      (tester) async {
    final repository = MemoryListingRepository();
    final uploader = RecordingUploader();
    final service = ListingService(
      repository: repository,
      imageUploader: uploader,
    );

    await _pump(
      tester,
      ListingFormScreen(
        currentUserUid: 'seller-1',
        role: UserRole.seller,
        listingService: service,
        pickImage: () async => ListingImageDraft(
          bytes: Uint8List.fromList(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
            ),
          ),
          contentType: 'image/jpeg',
          fileName: 'kitchen.jpg',
        ),
      ),
    );

    final formScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('publish-listing')),
      300,
      scrollable: formScrollable,
    );
    await tester.tap(find.byKey(const Key('publish-listing')));
    await tester.pump();
    expect(find.text('Title must be at least 3 characters.'), findsOneWidget);
    expect(repository.items, isEmpty);

    await tester.scrollUntilVisible(
      find.byKey(const Key('listing-title')),
      -400,
      scrollable: formScrollable,
    );
    await tester.enterText(find.byKey(const Key('listing-title')), 'Midtown condo');
    await tester.enterText(
      find.byKey(const Key('listing-description')),
      'Sunny two-bedroom condo near the park.',
    );
    await tester.enterText(find.byKey(const Key('listing-price')), '450000');
    await tester.enterText(find.byKey(const Key('listing-city')), 'Atlanta');
    await tester.scrollUntilVisible(
      find.byKey(const Key('add-listing-photo')),
      300,
      scrollable: formScrollable,
    );
    await tester.tap(find.byKey(const Key('add-listing-photo')));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const Key('force-upload-failure')),
      300,
      scrollable: formScrollable,
    );
    await tester.tap(find.byKey(const Key('force-upload-failure')));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const Key('publish-listing')),
      300,
      scrollable: formScrollable,
    );
    await tester.tap(find.byKey(const Key('publish-listing')));
    await tester.pump();

    expect(find.textContaining('Upload failed before the file was stored'), findsOneWidget);
    expect(repository.items, isEmpty);
    expect(uploader.uploads, 0);
  });
}
