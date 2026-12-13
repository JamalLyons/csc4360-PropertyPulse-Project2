import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/listing.dart';
import '../models/user_profile.dart';
import '../models/viewing.dart';
import 'analytics_service.dart';
import 'viewing_repository.dart';

/// Requests, confirms, declines, and cancels 30-minute viewing slots.
class ViewingService {
  ViewingService({
    ViewingRepository? repository,
    FirebaseFirestore? firestore,
    DateTime Function()? now,
    AnalyticsService? analytics,
  })  : _repository = repository ?? FirestoreViewingRepository(firestore),
        _now = now ?? DateTime.now,
        _analytics = analytics ?? AnalyticsService.instance;

  final ViewingRepository _repository;
  final DateTime Function() _now;
  final AnalyticsService _analytics;

  Stream<List<Viewing>> watchForUser(String uid) =>
      _repository.watchForUser(uid);

  Future<List<InAppNotification>> notificationsFor(String recipientId) =>
      _repository.notificationsFor(recipientId);

  /// Books [start] for [currentUserUid] when the listing is published and
  /// owned by someone else. A taken slot throws [ViewingConflictException].
  Future<Viewing> request({
    required String currentUserUid,
    required Listing listing,
    required DateTime start,
  }) async {
    assertCanRequestViewing(currentUserUid: currentUserUid, listing: listing);
    final viewing = Viewing(
      id: _repository.newId(),
      listingId: listing.id,
      listingTitle: listing.title,
      buyerId: currentUserUid,
      sellerId: listing.sellerId,
      start: start.toUtc(),
      status: ViewingStatus.requested,
    );
    final errors = ViewingValidators.validateRequest(viewing, now: _now());
    if (errors.isNotEmpty) throw ViewingValidationException(errors);
    final created = await _repository.createRequest(
      viewing: viewing,
      notifications: viewingNotificationsFor(viewing),
    );
    _analytics.viewingRequested(created.listingId);
    return created;
  }

  Future<Viewing> confirm({
    required String currentUserUid,
    required UserRole role,
    required String viewingId,
  }) async {
    final confirmed = await _change(
      currentUserUid: currentUserUid,
      role: role,
      viewingId: viewingId,
      next: ViewingStatus.confirmed,
      sellerAction: true,
    );
    _analytics.viewingConfirmed(confirmed.listingId);
    return confirmed;
  }

  Future<Viewing> decline({
    required String currentUserUid,
    required UserRole role,
    required String viewingId,
  }) {
    return _change(
      currentUserUid: currentUserUid,
      role: role,
      viewingId: viewingId,
      next: ViewingStatus.declined,
      sellerAction: true,
    );
  }

  Future<Viewing> cancel({
    required String currentUserUid,
    required String viewingId,
  }) {
    return _change(
      currentUserUid: currentUserUid,
      role: UserRole.buyer,
      viewingId: viewingId,
      next: ViewingStatus.cancelled,
      sellerAction: false,
    );
  }

  Future<Viewing> _change({
    required String currentUserUid,
    required UserRole role,
    required String viewingId,
    required ViewingStatus next,
    required bool sellerAction,
  }) async {
    final existing = await _repository.get(viewingId);
    if (existing == null) {
      throw const ViewingValidationException(['Viewing was not found.']);
    }
    if (sellerAction && role != UserRole.seller) {
      throw ViewingPermissionException(
        next == ViewingStatus.confirmed
            ? 'Only the seller of this listing can confirm a viewing.'
            : 'Only the seller of this listing can decline a viewing.',
      );
    }
    ViewingStatusMachine.assertTransition(
      current: existing.status,
      next: next,
      actorUid: currentUserUid,
      buyerId: existing.buyerId,
      sellerId: existing.sellerId,
    );
    final updated = existing.copyWith(status: next);
    return _repository.transition(
      viewingId: viewingId,
      nextStatus: next,
      actorUid: currentUserUid,
      notifications: viewingNotificationsFor(updated),
    );
  }
}
