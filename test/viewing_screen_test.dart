import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:property_pulse/models/listing.dart';
import 'package:property_pulse/models/user_profile.dart';
import 'package:property_pulse/models/viewing.dart';
import 'package:property_pulse/screens/listing_detail_screen.dart';
import 'package:property_pulse/screens/viewings_screen.dart';
import 'package:property_pulse/services/listing_service.dart';
import 'package:property_pulse/services/viewing_service.dart';

import 'support/memory_listing_repository.dart';
import 'support/memory_viewing_repository.dart';

final _now = DateTime.utc(2026, 6, 1, 8);

Listing _published() {
  return Listing(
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
  testWidgets('a taken slot shows that the time is already booked', (tester) async {
    final listings = MemoryListingRepository();
    await listings.upsert(_published());
    final listingService = ListingService(
      repository: listings,
      imageUploader: RecordingUploader(),
    );
    final viewings = MemoryViewingRepository();
    final viewingService = ViewingService(
      repository: viewings,
      now: () => _now,
    );
    final start = upcomingViewingStarts(_now).first;
    await viewingService.request(
      currentUserUid: 'buyer-2',
      listing: _published(),
      start: start,
    );

    await _pump(
      tester,
      ListingDetailScreen(
        listingId: 'listing-1',
        currentUserUid: 'buyer-1',
        role: UserRole.buyer,
        listingService: listingService,
        viewingService: viewingService,
        now: () => _now,
      ),
    );

    expect(find.text('Request a viewing'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('request-viewing')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('request-viewing')));
    await tester.pump();
    await tester.pump();

    expect(find.text('That time is already booked.'), findsWidgets);
    expect(find.byKey(const Key('viewing-error')), findsOneWidget);
    expect(viewings.viewings, hasLength(1));
    expect(viewings.viewings.values.single.buyerId, 'buyer-2');
  });

  testWidgets('the listing owner does not see the request form', (tester) async {
    final listings = MemoryListingRepository();
    await listings.upsert(_published());
    final listingService = ListingService(
      repository: listings,
      imageUploader: RecordingUploader(),
    );

    await _pump(
      tester,
      ListingDetailScreen(
        listingId: 'listing-1',
        currentUserUid: 'seller-1',
        role: UserRole.seller,
        listingService: listingService,
        viewingService: ViewingService(
          repository: MemoryViewingRepository(),
          now: () => _now,
        ),
        now: () => _now,
      ),
    );

    expect(find.text('Midtown condo'), findsOneWidget);
    expect(find.byKey(const Key('request-viewing')), findsNothing);
    expect(find.byKey(const Key('archive-listing')), findsOneWidget);
  });

  testWidgets('a booking failure leaves the request button usable', (tester) async {
    final listings = MemoryListingRepository();
    await listings.upsert(_published());
    final listingService = ListingService(
      repository: listings,
      imageUploader: RecordingUploader(),
    );
    final viewings = MemoryViewingRepository()
      ..failNextCreate = Exception('network down');

    await _pump(
      tester,
      ListingDetailScreen(
        listingId: 'listing-1',
        currentUserUid: 'buyer-1',
        role: UserRole.buyer,
        listingService: listingService,
        viewingService: ViewingService(
          repository: viewings,
          now: () => _now,
        ),
        now: () => _now,
      ),
    );

    await tester.scrollUntilVisible(
      find.byKey(const Key('request-viewing')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('request-viewing')));
    await tester.pump();
    await tester.pump();

    expect(
      find.text('Could not book that viewing. Try again.'),
      findsWidgets,
    );
    expect(find.text('Request viewing'), findsOneWidget);
    expect(viewings.viewings, isEmpty);
    expect(viewings.slots, isEmpty);
  });

  testWidgets('a seller confirms from the inbox and a buyer can cancel', (tester) async {
    final viewings = MemoryViewingRepository();
    final viewingService = ViewingService(
      repository: viewings,
      now: () => _now,
    );
    final requested = await viewingService.request(
      currentUserUid: 'buyer-1',
      listing: _published(),
      start: upcomingViewingStarts(_now).first,
    );

    await _pump(
      tester,
      ViewingsScreen(
        currentUserUid: 'seller-1',
        role: UserRole.seller,
        viewingService: viewingService,
      ),
    );

    expect(find.text('Midtown condo'), findsOneWidget);
    expect(find.text('Requested'), findsOneWidget);
    await tester.tap(find.byKey(Key('confirm-viewing-${requested.id}')));
    await tester.pump();
    await tester.pump();

    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.byKey(Key('confirm-viewing-${requested.id}')), findsNothing);
    expect((await viewings.get(requested.id))!.status, ViewingStatus.confirmed);

    await _pump(
      tester,
      ViewingsScreen(
        currentUserUid: 'buyer-1',
        role: UserRole.buyer,
        viewingService: viewingService,
      ),
    );
    expect(find.text('Confirmed'), findsOneWidget);
    await tester.tap(find.byKey(Key('cancel-viewing-${requested.id}')));
    await tester.pump();
    await tester.pump();

    expect(find.text('Cancelled'), findsOneWidget);
    expect(viewings.slots, isEmpty);
  });
}
