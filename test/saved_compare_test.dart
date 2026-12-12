import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:property_pulse/models/listing.dart';
import 'package:property_pulse/models/listing_comparison.dart';
import 'package:property_pulse/models/user_profile.dart';
import 'package:property_pulse/screens/compare_screen.dart';
import 'package:property_pulse/screens/listing_detail_screen.dart';
import 'package:property_pulse/screens/saved_screen.dart';
import 'package:property_pulse/services/listing_service.dart';
import 'package:property_pulse/services/saved_service.dart';

import 'support/memory_listing_repository.dart';
import 'support/memory_saved_repository.dart';

const _buyer = 'buyer-1';

Listing _listing(
  String id, {
  ListingStatus status = ListingStatus.published,
  int? bedrooms = 3,
  int? bathrooms = 2,
  int? livingAreaSqft = 1500,
  List<String> amenities = const ['pool'],
}) {
  return Listing(
    id: id,
    sellerId: 'seller-1',
    title: 'Home $id',
    description: 'A saved home used in tests.',
    price: 300000,
    city: 'Atlanta',
    cityKey: 'atlanta',
    propertyType: PropertyType.house,
    amenities: amenities,
    status: status,
    imageUrls: const [],
    bedrooms: bedrooms,
    bathrooms: bathrooms,
    livingAreaSqft: livingAreaSqft,
  );
}

Future<void> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: home));
  await tester.pump();
  await tester.pump();
}

void main() {
  late MemoryListingRepository listings;
  late MemorySavedRepository savedRepo;
  late ListingService listingService;
  late SavedService savedService;

  setUp(() {
    listings = MemoryListingRepository();
    savedRepo = MemorySavedRepository();
    listingService = ListingService(
      repository: listings,
      imageUploader: RecordingUploader(),
    );
    savedService = SavedService(repository: savedRepo);
  });

  Widget savedScreen() => SavedScreen(
    currentUserUid: _buyer,
    role: UserRole.buyer,
    savedService: savedService,
    listingService: listingService,
  );

  test('save and unsave write users/{uid}/saved/{listingId}', () async {
    await savedService.save(_buyer, 'a');
    expect(savedRepo.items[_buyer]!.keys, ['a']);
    expect(await savedService.watchIsSaved(_buyer, 'a').first, isTrue);

    await savedService.unsave(_buyer, 'a');
    expect(savedRepo.items[_buyer], isEmpty);
    expect(await savedService.watchIsSaved(_buyer, 'a').first, isFalse);
  });

  testWidgets('bookmark on listing detail saves and unsaves', (tester) async {
    await listings.upsert(_listing('a'));
    await _pump(
      tester,
      ListingDetailScreen(
        listingId: 'a',
        currentUserUid: _buyer,
        role: UserRole.buyer,
        listingService: listingService,
        savedService: savedService,
      ),
    );

    final button = find.byKey(const Key('save-listing'));
    expect(find.byIcon(Icons.bookmark_outline), findsOneWidget);
    await tester.tap(button);
    await tester.pump();
    await tester.pump();
    expect(savedRepo.items[_buyer]!.containsKey('a'), isTrue);
    expect(find.byIcon(Icons.bookmark), findsOneWidget);

    await tester.tap(button);
    await tester.pump();
    await tester.pump();
    expect(savedRepo.items[_buyer]!.containsKey('a'), isFalse);
  });

  testWidgets('empty saved tab shows the empty state', (tester) async {
    await _pump(tester, savedScreen());
    expect(find.byKey(const Key('saved-empty')), findsOneWidget);
  });

  testWidgets('archived saved listing shows No longer available', (
    tester,
  ) async {
    await listings.upsert(_listing('a'));
    await listings.upsert(_listing('b', status: ListingStatus.archived));
    await savedService.save(_buyer, 'a');
    await savedService.save(_buyer, 'b');
    await savedService.save(_buyer, 'deleted');
    await _pump(tester, savedScreen());

    expect(find.text('Home a'), findsOneWidget);
    expect(find.text('No longer available'), findsNWidgets(2));
    expect(find.byKey(const Key('saved-unavailable-b')), findsOneWidget);
    expect(find.byKey(const Key('select-saved-b')), findsNothing);

    await tester.tap(find.byKey(const Key('remove-saved-b')));
    await tester.pump();
    await tester.pump();
    expect(savedRepo.items[_buyer]!.containsKey('b'), isFalse);
    expect(find.byKey(const Key('saved-unavailable-b')), findsNothing);
  });

  testWidgets('compare is capped at 3 listings', (tester) async {
    for (final id in ['a', 'b', 'c', 'd']) {
      await listings.upsert(_listing(id));
      await savedService.save(_buyer, id);
    }
    await _pump(tester, savedScreen());

    Checkbox box(String id) =>
        tester.widget<Checkbox>(find.byKey(Key('select-saved-$id')));
    for (final id in ['a', 'b', 'c', 'd']) {
      await tester.tap(find.byKey(Key('select-saved-$id')));
      await tester.pump();
    }
    expect(box('a').value, isTrue);
    expect(box('b').value, isTrue);
    expect(box('c').value, isTrue);
    expect(box('d').value, isFalse);
    expect(find.textContaining('up to 3 listings'), findsOneWidget);
    expect(find.text('Compare (3)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('compare-saved')));
    await tester.pumpAndSettle();
    expect(find.byType(CompareScreen), findsOneWidget);
    expect(find.text('Home a'), findsOneWidget);
    expect(find.text('Home d'), findsNothing);
  });

  test('missing attributes become a dash with matching units', () {
    final rows = buildComparisonRows([
      _listing('a'),
      _listing(
        'b',
        bedrooms: null,
        bathrooms: null,
        livingAreaSqft: null,
        amenities: const [],
      ),
    ]);
    final byLabel = {for (final row in rows) row.label: row.values};
    expect(byLabel.keys, [
      'Price',
      'Type',
      'Location',
      'Bedrooms / bathrooms',
      'Size',
      'Amenities',
    ]);
    expect(byLabel['Price'], [r'$300,000', r'$300,000']);
    expect(byLabel['Bedrooms / bathrooms'], ['3 bd / 2 ba', kMissingValue]);
    expect(byLabel['Size'], ['1500 sqft', kMissingValue]);
    expect(byLabel['Amenities'], ['Pool', kMissingValue]);
  });

  testWidgets('compare table renders a dash for a missing size', (
    tester,
  ) async {
    await _pump(
      tester,
      CompareScreen(
        listings: [_listing('a'), _listing('b', livingAreaSqft: null)],
      ),
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('compare-Size-a'))).data,
      '1500 sqft',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('compare-Size-b'))).data,
      '—',
    );
  });
}
