import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/viewing.dart';

/// Persistence for viewings, their slot locks, and in-app notifications.
///
/// [createRequest] writes the viewing and `viewingSlots/{listingId}_{start}`
/// in one transaction. A second active booking for that pair fails.
abstract class ViewingRepository {
  String newId();

  Future<Viewing?> get(String id);

  Stream<List<Viewing>> watchForUser(String uid);

  Future<List<InAppNotification>> notificationsFor(String recipientId);

  Future<Viewing> createRequest({
    required Viewing viewing,
    required List<InAppNotification> notifications,
  });

  Future<Viewing> transition({
    required String viewingId,
    required ViewingStatus nextStatus,
    required String actorUid,
    required List<InAppNotification> notifications,
  });
}

class FirestoreViewingRepository implements ViewingRepository {
  FirestoreViewingRepository([FirebaseFirestore? firestore])
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _viewings =>
      _firestore.collection('viewings');

  CollectionReference<Map<String, dynamic>> get _slots =>
      _firestore.collection('viewingSlots');

  DocumentReference<Map<String, dynamic>> _noticeRef(InAppNotification notice) {
    return _firestore
        .collection('users')
        .doc(notice.recipientId)
        .collection('notifications')
        .doc(notice.id);
  }

  @override
  String newId() => _viewings.doc().id;

  @override
  Future<Viewing?> get(String id) async {
    final snapshot = await _viewings.doc(id).get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    return Viewing.fromMap(data, id: snapshot.id);
  }

  @override
  Stream<List<Viewing>> watchForUser(String uid) {
    return Stream.multi((controller) {
      List<Viewing>? asBuyer;
      List<Viewing>? asSeller;

      void publish() {
        if (asBuyer == null || asSeller == null || controller.isClosed) return;
        final byId = <String, Viewing>{
          for (final viewing in [...asBuyer!, ...asSeller!]) viewing.id: viewing,
        };
        final viewings = byId.values.toList()
          ..sort((a, b) => a.start.compareTo(b.start));
        controller.add(viewings);
      }

      List<Viewing> read(QuerySnapshot<Map<String, dynamic>> snapshot) {
        return [
          for (final doc in snapshot.docs)
            Viewing.fromMap(doc.data(), id: doc.id),
        ];
      }

      final buyerSub = _viewings
          .where('buyerId', isEqualTo: uid)
          .snapshots()
          .listen(
            (snapshot) {
              asBuyer = read(snapshot);
              publish();
            },
            onError: controller.addError,
          );
      final sellerSub = _viewings
          .where('sellerId', isEqualTo: uid)
          .snapshots()
          .listen(
            (snapshot) {
              asSeller = read(snapshot);
              publish();
            },
            onError: controller.addError,
          );
      controller.onCancel = () async {
        await buyerSub.cancel();
        await sellerSub.cancel();
      };
    });
  }

  @override
  Future<List<InAppNotification>> notificationsFor(String recipientId) async {
    final snapshot = await _firestore
        .collection('users')
        .doc(recipientId)
        .collection('notifications')
        .get();
    final notices = [
      for (final doc in snapshot.docs)
        InAppNotification.fromMap(doc.data(), id: doc.id),
    ];
    notices.sort((a, b) => a.id.compareTo(b.id));
    return notices;
  }

  @override
  Future<Viewing> createRequest({
    required Viewing viewing,
    required List<InAppNotification> notifications,
  }) {
    final slot = ViewingSlot.forViewing(viewing);
    final viewingRef = _viewings.doc(viewing.id);
    final slotRef = _slots.doc(slot.id);
    return _firestore.runTransaction((txn) async {
      final DocumentSnapshot<Map<String, dynamic>> existingSlot;
      try {
        existingSlot = await txn.get(slotRef);
      } on FirebaseException catch (e) {
        // Rules hide a slot booked by someone else, so a denied read means
        // the time is taken.
        if (e.code == 'permission-denied') {
          throw const ViewingConflictException();
        }
        rethrow;
      }
      if (existingSlot.exists) {
        throw const ViewingConflictException();
      }
      txn.set(viewingRef, {
        ...viewing.toMap(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      txn.set(slotRef, slot.toMap());
      for (final notice in notifications) {
        txn.set(_noticeRef(notice), {
          ...notice.toMap(),
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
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
    final viewingRef = _viewings.doc(viewingId);
    return _firestore.runTransaction((txn) async {
      final snapshot = await txn.get(viewingRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw const ViewingValidationException(['Viewing was not found.']);
      }
      final current = Viewing.fromMap(data, id: snapshot.id);
      final slotRef = _slots.doc(current.slotId);
      final slotSnapshot = await txn.get(slotRef);
      ViewingStatusMachine.assertTransition(
        current: current.status,
        next: nextStatus,
        actorUid: actorUid,
        buyerId: current.buyerId,
        sellerId: current.sellerId,
      );
      if (!slotSnapshot.exists) {
        throw const ViewingValidationException([
          'This viewing no longer holds its time slot.',
        ]);
      }
      final updated = current.copyWith(status: nextStatus);
      txn.update(viewingRef, {
        'status': nextStatus.name,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (!nextStatus.holdsSlot) {
        txn.delete(slotRef);
      }
      for (final notice in notifications) {
        txn.set(_noticeRef(notice), {
          ...notice.toMap(),
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      return updated;
    });
  }
}
