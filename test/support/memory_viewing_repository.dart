import 'dart:async';

import 'package:property_pulse/models/viewing.dart';
import 'package:property_pulse/services/viewing_repository.dart';

/// In-memory viewings whose slot write is serialized like a transaction.
class MemoryViewingRepository implements ViewingRepository {
  final Map<String, Viewing> viewings = {};
  final Map<String, ViewingSlot> slots = {};
  final Map<String, InAppNotification> notifications = {};
  final _changes = StreamController<void>.broadcast();
  var _next = 0;
  Future<void> _queue = Future<void>.value();

  /// When set, the next [createRequest] throws this and writes nothing.
  Exception? failNextCreate;

  void _emit() {
    if (!_changes.isClosed) _changes.add(null);
  }

  Future<T> _exclusive<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  @override
  String newId() => 'viewing-${_next++}';

  @override
  Future<Viewing?> get(String id) async => viewings[id];

  @override
  Stream<List<Viewing>> watchForUser(String uid) async* {
    yield _forUser(uid);
    await for (final _ in _changes.stream) {
      yield _forUser(uid);
    }
  }

  List<Viewing> _forUser(String uid) {
    final list = [
      for (final viewing in viewings.values)
        if (viewing.buyerId == uid || viewing.sellerId == uid) viewing,
    ]..sort((a, b) => a.start.compareTo(b.start));
    return list;
  }

  @override
  Future<List<InAppNotification>> notificationsFor(String recipientId) async {
    final notices = [
      for (final notice in notifications.values)
        if (notice.recipientId == recipientId) notice,
    ]..sort((a, b) => a.id.compareTo(b.id));
    return notices;
  }

  @override
  Future<Viewing> createRequest({
    required Viewing viewing,
    required List<InAppNotification> notifications,
  }) {
    return _exclusive(() async {
      final failure = failNextCreate;
      if (failure != null) {
        failNextCreate = null;
        throw failure;
      }
      final slot = ViewingSlot.forViewing(viewing);
      if (slots.containsKey(slot.id)) {
        throw const ViewingConflictException();
      }
      viewings[viewing.id] = viewing;
      slots[slot.id] = slot;
      for (final notice in notifications) {
        this.notifications[notice.id] = notice;
      }
      _emit();
      return viewing;
    });
  }

  @override
  Future<Viewing> transition({
    required String viewingId,
    required ViewingStatus nextStatus,
    required String actorUid,
    required List<InAppNotification> notifications,
  }) {
    return _exclusive(() async {
      final current = viewings[viewingId];
      if (current == null) {
        throw const ViewingValidationException(['Viewing was not found.']);
      }
      ViewingStatusMachine.assertTransition(
        current: current.status,
        next: nextStatus,
        actorUid: actorUid,
        buyerId: current.buyerId,
        sellerId: current.sellerId,
      );
      if (!slots.containsKey(current.slotId)) {
        throw const ViewingValidationException([
          'This viewing no longer holds its time slot.',
        ]);
      }
      final updated = current.copyWith(status: nextStatus);
      viewings[viewingId] = updated;
      if (!nextStatus.holdsSlot) {
        slots.remove(current.slotId);
      }
      for (final notice in notifications) {
        this.notifications[notice.id] = notice;
      }
      _emit();
      return updated;
    });
  }
}
