import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/conversation.dart';

/// Persistence for `conversations/{id}`, its `messages`, and
/// `users/{uid}/blocked/{otherUid}`. Widget tests supply an in-memory one.
abstract class MessagingRepository {
  Future<Conversation?> getConversation(String conversationId);

  /// Creates the conversation when it does not exist yet. Never overwrites
  /// an existing thread.
  Future<void> createIfMissing(Conversation conversation);

  Stream<Conversation?> watchConversation(String conversationId);

  /// Conversations [uid] is in, newest message first.
  Stream<List<Conversation>> watchConversations(String uid);

  /// Oldest first.
  Stream<List<Message>> watchMessages(String conversationId);

  /// Adds the message and updates the thread summary. The sender's
  /// `lastReadAt` moves too, so their own message never shows as unread.
  Future<void> sendMessage({
    required String conversationId,
    required String senderId,
    required String text,
  });

  Future<void> markRead(String conversationId, String uid);

  /// Whether [uid] has blocked [otherUid].
  Future<bool> isBlocked(String uid, String otherUid);

  Stream<bool> watchBlocked(String uid, String otherUid);

  Future<void> setBlocked(String uid, String otherUid, {required bool blocked});
}

class FirestoreMessagingRepository implements MessagingRepository {
  FirestoreMessagingRepository([FirebaseFirestore? firestore])
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _conversations =>
      _firestore.collection('conversations');

  CollectionReference<Map<String, dynamic>> _messages(String conversationId) =>
      _conversations.doc(conversationId).collection('messages');

  DocumentReference<Map<String, dynamic>> _block(String uid, String otherUid) =>
      _firestore
          .collection('users')
          .doc(uid)
          .collection('blocked')
          .doc(otherUid);

  @override
  Future<Conversation?> getConversation(String conversationId) async {
    final doc = await _conversations.doc(conversationId).get();
    final data = doc.data();
    if (!doc.exists || data == null) return null;
    return Conversation.fromMap(data, id: doc.id);
  }

  @override
  Future<void> createIfMissing(Conversation conversation) {
    final ref = _conversations.doc(conversation.id);
    return _firestore.runTransaction((transaction) async {
      final existing = await transaction.get(ref);
      if (existing.exists) return;
      transaction.set(ref, {
        'participantIds': conversation.participantIds,
        'listingId': conversation.listingId,
        'listingTitle': conversation.listingTitle,
        'lastMessage': '',
        // Null, not missing, so the inbox orderBy still returns the thread.
        'lastMessageAt': null,
        'lastReadAt': <String, Object>{},
      });
    });
  }

  @override
  Stream<Conversation?> watchConversation(String conversationId) {
    return _conversations.doc(conversationId).snapshots().map((doc) {
      final data = doc.data();
      if (!doc.exists || data == null) return null;
      return Conversation.fromMap(data, id: doc.id);
    });
  }

  @override
  Stream<List<Conversation>> watchConversations(String uid) {
    return _conversations
        .where('participantIds', arrayContains: uid)
        .orderBy('lastMessageAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => [
            for (final doc in snapshot.docs)
              Conversation.fromMap(doc.data(), id: doc.id),
          ],
        );
  }

  @override
  Stream<List<Message>> watchMessages(String conversationId) {
    return _messages(conversationId)
        .orderBy('sentAt')
        .snapshots()
        .map(
          (snapshot) => [
            for (final doc in snapshot.docs)
              Message.fromMap(doc.data(), id: doc.id),
          ],
        );
  }

  @override
  Future<void> sendMessage({
    required String conversationId,
    required String senderId,
    required String text,
  }) {
    final now = FieldValue.serverTimestamp();
    final batch = _firestore.batch();
    batch.set(_messages(conversationId).doc(), {
      'senderId': senderId,
      'text': text,
      'sentAt': now,
    });
    batch.update(_conversations.doc(conversationId), {
      'lastMessage': text,
      'lastMessageAt': now,
      FieldPath(['lastReadAt', senderId]): now,
    });
    return batch.commit();
  }

  @override
  Future<void> markRead(String conversationId, String uid) {
    return _conversations.doc(conversationId).update({
      FieldPath(['lastReadAt', uid]): FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<bool> isBlocked(String uid, String otherUid) async {
    return (await _block(uid, otherUid).get()).exists;
  }

  @override
  Stream<bool> watchBlocked(String uid, String otherUid) {
    return _block(uid, otherUid).snapshots().map((doc) => doc.exists);
  }

  @override
  Future<void> setBlocked(
    String uid,
    String otherUid, {
    required bool blocked,
  }) {
    final ref = _block(uid, otherUid);
    if (!blocked) return ref.delete();
    return ref.set({'blockedAt': FieldValue.serverTimestamp()});
  }
}
