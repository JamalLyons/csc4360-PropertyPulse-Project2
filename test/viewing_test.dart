import 'package:flutter_test/flutter_test.dart';
import 'package:property_pulse/models/listing.dart';
import 'package:property_pulse/models/user_profile.dart';
import 'package:property_pulse/models/viewing.dart';
import 'package:property_pulse/services/viewing_service.dart';

import 'support/memory_viewing_repository.dart';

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

  group('ViewingService', () {
    late MemoryViewingRepository repository;
    late ViewingService service;
    final now = DateTime.utc(2026, 6, 1, 12, 0);
    final start = DateTime.utc(2026, 6, 2, 15, 0);

    Listing published() {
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
        imageUrls: const ['https://example.test/a.jpg'],
      );
    }

    setUp(() {
      repository = MemoryViewingRepository();
      service = ViewingService(repository: repository, now: () => now);
    });

    Future<Viewing> requestAs(String buyerId, {DateTime? at}) {
      return service.request(
        currentUserUid: buyerId,
        listing: published(),
        start: at ?? start,
      );
    }

    Future<Object> capture(Future<Viewing> attempt) async {
      try {
        return await attempt;
      } on ViewingConflictException catch (error) {
        return error;
      }
    }

    test('a buyer requests a future slot and both parties are notified', () async {
      final viewing = await requestAs('buyer-1');

      expect(viewing.status, ViewingStatus.requested);
      expect(viewing.buyerId, 'buyer-1');
      expect(viewing.sellerId, 'seller-1');
      expect(viewing.durationMinutes, 30);
      expect(repository.slots, contains(viewing.slotId));

      final buyerNotes = await service.notificationsFor('buyer-1');
      final sellerNotes = await service.notificationsFor('seller-1');
      expect(buyerNotes, hasLength(1));
      expect(sellerNotes, hasLength(1));
      expect(buyerNotes.single.type, 'requested');
      expect(sellerNotes.single.type, 'requested');
      expect(buyerNotes.single.recipientId, 'buyer-1');
      expect(sellerNotes.single.recipientId, 'seller-1');
    });

    test('the seller confirms and both parties are notified again', () async {
      final viewing = await requestAs('buyer-1');
      final confirmed = await service.confirm(
        currentUserUid: 'seller-1',
        role: UserRole.seller,
        viewingId: viewing.id,
      );

      expect(confirmed.status, ViewingStatus.confirmed);
      expect(confirmed.sellerId, 'seller-1');
      expect(repository.slots, contains(viewing.slotId));
      expect(
        (await service.notificationsFor('buyer-1')).map((note) => note.type),
        containsAll(['requested', 'confirmed']),
      );
      expect(
        (await service.notificationsFor('seller-1')).map((note) => note.type),
        containsAll(['requested', 'confirmed']),
      );
    });

    test('a second buyer for the same listing and start is rejected', () async {
      await requestAs('buyer-1');

      expect(
        () => requestAs('buyer-2'),
        throwsA(
          isA<ViewingConflictException>().having(
            (error) => error.message,
            'message',
            'That time is already booked.',
          ),
        ),
      );
      expect(repository.viewings, hasLength(1));
      expect(repository.slots, hasLength(1));
    });

    test('two racing requests book the slot only once', () async {
      final outcomes = await Future.wait([
        capture(requestAs('buyer-1')),
        capture(requestAs('buyer-2')),
      ]);

      expect(outcomes.whereType<Viewing>(), hasLength(1));
      expect(outcomes.whereType<ViewingConflictException>(), hasLength(1));
      expect(
        outcomes.whereType<ViewingConflictException>().single.message,
        'That time is already booked.',
      );
      expect(repository.slots, hasLength(1));
    });

    test('a past or off-grid start is rejected before a slot is written', () async {
      expect(
        () => requestAs('buyer-1', at: DateTime.utc(2026, 6, 1, 11, 0)),
        throwsA(
          isA<ViewingValidationException>().having(
            (error) => error.message,
            'message',
            contains('Choose a start time in the future.'),
          ),
        ),
      );
      expect(
        () => requestAs('buyer-1', at: DateTime.utc(2026, 6, 2, 15, 10)),
        throwsA(
          isA<ViewingValidationException>().having(
            (error) => error.message,
            'message',
            contains('Choose a start time on a 30-minute mark.'),
          ),
        ),
      );
      expect(repository.viewings, isEmpty);
      expect(repository.slots, isEmpty);
    });

    test('a non-seller cannot confirm', () async {
      final viewing = await requestAs('buyer-1');

      expect(
        () => service.confirm(
          currentUserUid: 'buyer-1',
          role: UserRole.buyer,
          viewingId: viewing.id,
        ),
        throwsA(isA<ViewingPermissionException>()),
      );
      expect(
        () => service.confirm(
          currentUserUid: 'seller-2',
          role: UserRole.seller,
          viewingId: viewing.id,
        ),
        throwsA(isA<ViewingPermissionException>()),
      );
      expect((await repository.get(viewing.id))!.status, ViewingStatus.requested);
      expect(repository.slots, contains(viewing.slotId));
    });

    test('decline releases the slot so a new request can succeed', () async {
      final viewing = await requestAs('buyer-1');
      final declined = await service.decline(
        currentUserUid: 'seller-1',
        role: UserRole.seller,
        viewingId: viewing.id,
      );

      expect(declined.status, ViewingStatus.declined);
      expect(repository.slots, isEmpty);

      final next = await requestAs('buyer-2');
      expect(next.status, ViewingStatus.requested);
      expect(next.slotId, viewing.slotId);
      expect(repository.slots, contains(viewing.slotId));
      expect(
        (await service.notificationsFor('buyer-1')).map((note) => note.type),
        contains('declined'),
      );
      expect(
        (await service.notificationsFor('seller-1')).map((note) => note.type),
        contains('declined'),
      );
    });

    test('cancel releases the slot so a new request can succeed', () async {
      final viewing = await requestAs('buyer-1');
      final cancelled = await service.cancel(
        currentUserUid: 'buyer-1',
        viewingId: viewing.id,
      );

      expect(cancelled.status, ViewingStatus.cancelled);
      expect(repository.slots, isEmpty);

      final next = await requestAs('buyer-2');
      expect(next.buyerId, 'buyer-2');
      expect(repository.slots, hasLength(1));
    });

    test('the seller cannot cancel and a confirmed slot stays booked', () async {
      final viewing = await requestAs('buyer-1');
      await service.confirm(
        currentUserUid: 'seller-1',
        role: UserRole.seller,
        viewingId: viewing.id,
      );

      expect(
        () => service.cancel(
          currentUserUid: 'seller-1',
          viewingId: viewing.id,
        ),
        throwsA(isA<ViewingPermissionException>()),
      );
      expect(
        () => requestAs('buyer-2'),
        throwsA(isA<ViewingConflictException>()),
      );

      await service.cancel(
        currentUserUid: 'buyer-1',
        viewingId: viewing.id,
      );
      expect(repository.slots, isEmpty);
      final rebooked = await requestAs('buyer-2');
      expect(rebooked.status, ViewingStatus.requested);
    });
  });
}
