import 'package:cloud_firestore/cloud_firestore.dart';

/// Longest message text, after trimming. Firestore rules use the same cap.
const int kMaxMessageLength = 1000;

/// Shown in the send box when either side has blocked the other.
const String kBlockedMessage = "You can't message this user";

/// One conversation per (listing, buyer). The seller is fixed by the listing,
/// so the id never needs the seller's uid.
String conversationIdFor(String listingId, String buyerId) =>
    '${listingId}_$buyerId';

/// A thread at `conversations/{id}` between a buyer and a listing's seller.
class Conversation {
  const Conversation({
    required this.id,
    required this.participantIds,
    required this.listingId,
    required this.listingTitle,
    this.lastMessage = '',
    this.lastMessageAt,
    this.lastReadAt = const {},
  });

  final String id;

  /// `[buyerId, sellerId]`.
  final List<String> participantIds;
  final String listingId;
  final String listingTitle;
  final String lastMessage;
  final DateTime? lastMessageAt;

  /// uid -> when that participant last opened the thread.
  final Map<String, DateTime> lastReadAt;

  String get buyerId => participantIds.first;
  String get sellerId => participantIds.last;

  /// The participant who is not [uid].
  String otherParticipant(String uid) =>
      participantIds.firstWhere((id) => id != uid, orElse: () => '');

  /// True when a message arrived after [uid] last opened the thread.
  bool isUnreadFor(String uid) {
    final last = lastMessageAt;
    if (last == null) return false;
    final read = lastReadAt[uid];
    return read == null || last.isAfter(read);
  }

  factory Conversation.fromMap(Map<String, dynamic> map, {required String id}) {
    final rawRead = map['lastReadAt'];
    final read = <String, DateTime>{};
    if (rawRead is Map) {
      rawRead.forEach((key, value) {
        final time = _parseTime(value);
        if (key is String && time != null) read[key] = time;
      });
    }
    return Conversation(
      id: id,
      participantIds: [
        for (final uid in (map['participantIds'] as List?) ?? const [])
          uid as String,
      ],
      listingId: (map['listingId'] as String?) ?? '',
      listingTitle: (map['listingTitle'] as String?) ?? '',
      lastMessage: (map['lastMessage'] as String?) ?? '',
      lastMessageAt: _parseTime(map['lastMessageAt']),
      lastReadAt: read,
    );
  }
}

/// A message at `conversations/{id}/messages/{msgId}`.
class Message {
  const Message({
    required this.id,
    required this.senderId,
    required this.text,
    this.sentAt,
  });

  final String id;
  final String senderId;
  final String text;

  /// Null while the server timestamp is still pending.
  final DateTime? sentAt;

  factory Message.fromMap(Map<String, dynamic> map, {required String id}) {
    return Message(
      id: id,
      senderId: (map['senderId'] as String?) ?? '',
      text: (map['text'] as String?) ?? '',
      sentAt: _parseTime(map['sentAt']),
    );
  }
}

class MessageValidators {
  /// Returns an error for [text] after trimming, or null when it can be sent.
  static String? validateText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return 'Message cannot be empty.';
    if (trimmed.length > kMaxMessageLength) {
      return 'Message must be $kMaxMessageLength characters or less.';
    }
    return null;
  }
}

class MessageValidationException implements Exception {
  const MessageValidationException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Thrown when the user may not start or write to a conversation.
class MessagingPermissionException implements Exception {
  const MessagingPermissionException(this.message);

  final String message;

  @override
  String toString() => message;
}

DateTime? _parseTime(dynamic value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return null;
}
