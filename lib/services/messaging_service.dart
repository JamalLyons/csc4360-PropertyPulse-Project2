import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/conversation.dart';
import '../models/listing.dart';
import 'messaging_repository.dart';

/// Buyer-to-seller messaging on a listing.
class MessagingService {
  MessagingService({
    MessagingRepository? repository,
    FirebaseFirestore? firestore,
  }) : _repository = repository ?? FirestoreMessagingRepository(firestore);

  final MessagingRepository _repository;

  /// Opens the buyer's thread on [listing], creating it the first time, and
  /// returns its id. A seller cannot message their own listing.
  Future<String> openForListing({
    required String currentUserUid,
    required Listing listing,
  }) async {
    if (listing.sellerId == currentUserUid) {
      throw const MessagingPermissionException(
        'You cannot message yourself about your own listing.',
      );
    }
    final id = conversationIdFor(listing.id, currentUserUid);
    await _repository.createIfMissing(
      Conversation(
        id: id,
        participantIds: [currentUserUid, listing.sellerId],
        listingId: listing.id,
        listingTitle: listing.title,
      ),
    );
    return id;
  }

  Stream<List<Conversation>> watchInbox(String uid) =>
      _repository.watchConversations(uid);

  Stream<Conversation?> watchConversation(String conversationId) =>
      _repository.watchConversation(conversationId);

  Stream<List<Message>> watchMessages(String conversationId) =>
      _repository.watchMessages(conversationId);

  /// Trims and sends [text]. Throws [MessageValidationException] for an empty
  /// or too-long message and [MessagingPermissionException] when the sender is
  /// not in the thread or either side has blocked the other.
  Future<void> send({
    required String conversationId,
    required String currentUserUid,
    required String text,
  }) async {
    final error = MessageValidators.validateText(text);
    if (error != null) throw MessageValidationException(error);

    final conversation = await _repository.getConversation(conversationId);
    if (conversation == null ||
        !conversation.participantIds.contains(currentUserUid)) {
      throw const MessagingPermissionException(
        'You are not part of this conversation.',
      );
    }
    final other = conversation.otherParticipant(currentUserUid);
    if (await isBlockedEitherWay(currentUserUid, other)) {
      throw const MessagingPermissionException(kBlockedMessage);
    }
    await _repository.sendMessage(
      conversationId: conversationId,
      senderId: currentUserUid,
      text: text.trim(),
    );
  }

  Future<void> markRead(String conversationId, String uid) =>
      _repository.markRead(conversationId, uid);

  Future<bool> isBlockedEitherWay(String uid, String otherUid) async =>
      await _repository.isBlocked(uid, otherUid) ||
      await _repository.isBlocked(otherUid, uid);

  /// Whether [uid] has blocked [otherUid].
  Stream<bool> watchBlocked(String uid, String otherUid) =>
      _repository.watchBlocked(uid, otherUid);

  Future<void> block(String uid, String otherUid) =>
      _repository.setBlocked(uid, otherUid, blocked: true);

  Future<void> unblock(String uid, String otherUid) =>
      _repository.setBlocked(uid, otherUid, blocked: false);
}
