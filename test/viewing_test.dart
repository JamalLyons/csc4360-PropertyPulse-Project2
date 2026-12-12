import 'package:flutter_test/flutter_test.dart';
import 'package:property_pulse/models/listing.dart';
import 'package:property_pulse/models/viewing.dart';

Viewing _viewing({
  ViewingStatus status = ViewingStatus.requested,
  DateTime? start,
  String buyerId = 'buyer-1',
  String sellerId = 'seller-1',
  int durationMinutes = kViewingDurationMinutes,
}) {
  return Viewing(
    id: 'viewing-1',
    listingId: 'listing-1',
    listingTitle: 'Midtown condo',
    buyerId: buyerId,
    sellerId: sellerId,
    start: start ?? DateTime.utc(2026, 6, 2, 15, 0),
    durationMinutes: durationMinutes,
    status: status,
  );
}

void main() {
  final now = DateTime.utc(2026, 6, 1, 12, 0);

  group('ViewingValidators', () {
    test('accepts a future start aligned to 30 minutes', () {
      final start = DateTime.utc(2026, 6, 1, 15, 30);
      expect(viewingStartIsOnGrid(start), isTrue);
      expect(ViewingValidators.validateStart(start, now: now), isEmpty);
      expect(
        ViewingValidators.validateRequest(_viewing(start: start), now: now),
        isEmpty,
      );
    });

    test('rejects a past or off-grid start', () {
      final past = DateTime.utc(2026, 6, 1, 11, 0);
      final offGrid = DateTime.utc(2026, 6, 1, 15, 15);

      expect(viewingStartIsOnGrid(past), isTrue);
      expect(
        ViewingValidators.validateStart(past, now: now),
        contains('Choose a start time in the future.'),
      );
      expect(viewingStartIsOnGrid(offGrid), isFalse);
      expect(
        ViewingValidators.validateStart(offGrid, now: now),
        contains('Choose a start time on a 30-minute mark.'),
      );
      expect(
        ViewingValidators.validateStart(now, now: now),
        contains('Choose a start time in the future.'),
      );
    });

    test('rejects a duration other than 30 minutes and a self-request', () {
      expect(
        ViewingValidators.validateRequest(
          _viewing(durationMinutes: 45),
          now: now,
        ),
        contains('A viewing lasts 30 minutes.'),
      );
      expect(
        ViewingValidators.validateRequest(
          _viewing(buyerId: 'seller-1', sellerId: 'seller-1'),
          now: now,
        ),
        contains('You cannot request a viewing on your own listing.'),
      );
    });

    test('slot id is listing id plus the start epoch millis', () {
      final start = DateTime.utc(2026, 6, 2, 15, 0);
      expect(
        viewingSlotId('listing-1', start),
        'listing-1_${start.millisecondsSinceEpoch}',
      );
      expect(_viewing(start: start).slotId, viewingSlotId('listing-1', start));
    });

    test('upcoming starts are future, on-grid, and inside business hours', () {
      final starts = upcomingViewingStarts(now);
      expect(starts, isNotEmpty);
      for (final start in starts) {
        expect(start.isAfter(now), isTrue);
        expect(viewingStartIsOnGrid(start), isTrue);
        final local = start.toLocal();
        final minutes = local.hour * 60 + local.minute;
        expect(minutes, inInclusiveRange(9 * 60, 17 * 60));
      }
    });
  });

  group('ViewingStatusMachine', () {
    test('seller confirms or declines a request, buyer cancels', () {
      ViewingStatusMachine.assertTransition(
        current: ViewingStatus.requested,
        next: ViewingStatus.confirmed,
        actorUid: 'seller-1',
        buyerId: 'buyer-1',
        sellerId: 'seller-1',
      );
      ViewingStatusMachine.assertTransition(
        current: ViewingStatus.requested,
        next: ViewingStatus.declined,
        actorUid: 'seller-1',
        buyerId: 'buyer-1',
        sellerId: 'seller-1',
      );
      ViewingStatusMachine.assertTransition(
        current: ViewingStatus.requested,
        next: ViewingStatus.cancelled,
        actorUid: 'buyer-1',
        buyerId: 'buyer-1',
        sellerId: 'seller-1',
      );
      ViewingStatusMachine.assertTransition(
        current: ViewingStatus.confirmed,
        next: ViewingStatus.cancelled,
        actorUid: 'buyer-1',
        buyerId: 'buyer-1',
        sellerId: 'seller-1',
      );
    });

    test('a non-seller cannot confirm', () {
      expect(
        () => ViewingStatusMachine.assertTransition(
          current: ViewingStatus.requested,
          next: ViewingStatus.confirmed,
          actorUid: 'buyer-2',
          buyerId: 'buyer-1',
          sellerId: 'seller-1',
        ),
        throwsA(
          isA<ViewingPermissionException>().having(
            (error) => error.message,
            'message',
            'Only the seller of this listing can confirm a viewing.',
          ),
        ),
      );
    });

    test('a seller cannot cancel the buyer request', () {
      expect(
        () => ViewingStatusMachine.assertTransition(
          current: ViewingStatus.requested,
          next: ViewingStatus.cancelled,
          actorUid: 'seller-1',
          buyerId: 'buyer-1',
          sellerId: 'seller-1',
        ),
        throwsA(isA<ViewingPermissionException>()),
      );
    });
  });

  group('request permission', () {
    Listing listing({ListingStatus status = ListingStatus.published}) {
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
        status: status,
        imageUrls: const ['https://example.test/a.jpg'],
      );
    }

    test('a buyer may request a published listing they do not own', () {
      assertCanRequestViewing(currentUserUid: 'buyer-1', listing: listing());
    });

    test('the owner and a draft listing are rejected', () {
      expect(
        () => assertCanRequestViewing(
          currentUserUid: 'seller-1',
          listing: listing(),
        ),
        throwsA(isA<ViewingPermissionException>()),
      );
      expect(
        () => assertCanRequestViewing(
          currentUserUid: 'buyer-1',
          listing: listing(status: ListingStatus.draft),
        ),
        throwsA(isA<ViewingValidationException>()),
      );
    });
  });
}
