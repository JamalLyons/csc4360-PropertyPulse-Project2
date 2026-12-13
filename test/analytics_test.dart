import 'package:flutter_test/flutter_test.dart';
import 'package:property_pulse/models/listing.dart';
import 'package:property_pulse/models/user_profile.dart';
import 'package:property_pulse/services/analytics_service.dart';
import 'package:property_pulse/services/saved_service.dart';
import 'package:property_pulse/services/viewing_service.dart';

import 'support/memory_saved_repository.dart';
import 'support/memory_viewing_repository.dart';

class _RecordingAnalytics extends AnalyticsService {
  final events = <String, Map<String, Object>>{};

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    events[name] = parameters;
  }
}

void main() {
  late _RecordingAnalytics analytics;

  setUp(() => analytics = _RecordingAnalytics());

  test('saving a listing logs listing_saved, unsaving does not', () async {
    final service = SavedService(
      repository: MemorySavedRepository(),
      analytics: analytics,
    );

    await service.toggle('buyer-1', 'listing-1', currentlySaved: false);
    expect(analytics.events['listing_saved'], {'listing_id': 'listing-1'});

    analytics.events.clear();
    await service.toggle('buyer-1', 'listing-1', currentlySaved: true);
    expect(analytics.events, isEmpty);
  });

  test(
    'request then confirm logs viewing_requested and viewing_confirmed',
    () async {
      final service = ViewingService(
        repository: MemoryViewingRepository(),
        now: () => DateTime.utc(2026, 6, 1, 12),
        analytics: analytics,
      );
      final listing = Listing(
        id: 'listing-1',
        sellerId: 'seller-1',
        title: 'Midtown condo',
        description: 'Sunny two-bedroom condo near the park.',
        price: 400000,
        city: 'Atlanta',
        cityKey: cityKeyOf('Atlanta'),
        propertyType: PropertyType.condo,
        amenities: const [],
        status: ListingStatus.published,
        imageUrls: const ['https://example.test/a.jpg'],
      );

      final viewing = await service.request(
        currentUserUid: 'buyer-1',
        listing: listing,
        start: DateTime.utc(2026, 6, 2, 15),
      );
      expect(analytics.events.keys, ['viewing_requested']);

      await service.confirm(
        currentUserUid: 'seller-1',
        role: UserRole.seller,
        viewingId: viewing.id,
      );
      expect(analytics.events['viewing_confirmed'], {
        'listing_id': 'listing-1',
      });
    },
  );

  test('a rejected request logs nothing', () async {
    final service = ViewingService(
      repository: MemoryViewingRepository(),
      now: () => DateTime.utc(2026, 6, 1, 12),
      analytics: analytics,
    );
    final ownListing = Listing(
      id: 'listing-1',
      sellerId: 'buyer-1',
      title: 'Own home',
      description: 'The buyer owns this one.',
      price: 400000,
      city: 'Atlanta',
      cityKey: cityKeyOf('Atlanta'),
      propertyType: PropertyType.condo,
      amenities: const [],
      status: ListingStatus.published,
      imageUrls: const ['https://example.test/a.jpg'],
    );

    await expectLater(
      service.request(
        currentUserUid: 'buyer-1',
        listing: ownListing,
        start: DateTime.utc(2026, 6, 2, 15),
      ),
      throwsA(anything),
    );
    expect(analytics.events, isEmpty);
  });
}
