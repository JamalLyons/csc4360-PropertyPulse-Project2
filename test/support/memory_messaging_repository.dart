import 'dart:async';

import 'package:property_pulse/models/conversation.dart';
import 'package:property_pulse/services/messaging_repository.dart';

class MemoryMessagingRepository implements MessagingRepository {
  final Map<String, Conversation> conversations = {};

  /// conversationId -> messages in send order.
  final Map<String, List<Message>> messages = {};

  /// uid -> uids they blocked.
  final Map<String, Set<String>> blocked = {};

  final _changes = StreamController<void>.broadcast();
  var _clock = 0;

  /// Stands in for the server timestamp: strictly increasing.
  DateTime _tick() => DateTime.utc(2026, 1, 1).add(Duration(seconds: _clock++));

  void _emit() {
    if (!_changes.isClosed) _changes.add(null);
  }

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    await for (final _ in _changes.stream) {
      yield read();
    }
  }

  @override
  Future<Conversation?> getConversation(String conversationId) async =>
      conversations[conversationId];

  @override
  Future<void> createIfMissing(Conversation conversation) async {
    conversations.putIfAbsent(conversation.id, () => conversation);
    _emit();
  }

  @override
  Stream<Conversation?> watchConversation(String conversationId) =>
      _watch(() => conversations[conversationId]);

  @override
  Stream<List<Conversation>> watchConversations(String uid) => _watch(() {
    final mine = [
      for (final conversation in conversations.values)
        if (conversation.participantIds.contains(uid)) conversation,
    ];
    // Same as Firestore descending: nulls last.
    mine.sort((a, b) {
      final at = a.lastMessageAt, bt = b.lastMessageAt;
      if (at == null || bt == null) return at == null ? 1 : -1;
      return bt.compareTo(at);
    });
    return mine;
  });

  @override
  Stream<List<Message>> watchMessages(String conversationId) =>
      _watch(() => [...?messages[conversationId]]);

  @override
  Future<void> sendMessage({
    required String conversationId,
    required String senderId,
    required String text,
  }) async {
    final conversation = conversations[conversationId]!;
    final now = _tick();
    final list = messages.putIfAbsent(conversationId, () => []);
    list.add(
      Message(
        id: 'm${list.length}',
        senderId: senderId,
        text: text,
        sentAt: now,
      ),
    );
    conversations[conversationId] = _copy(
      conversation,
      lastMessage: text,
      lastMessageAt: now,
      readBy: senderId,
      readAt: now,
    );
    _emit();
  }

  @override
  Future<void> markRead(String conversationId, String uid) async {
    final conversation = conversations[conversationId]!;
    conversations[conversationId] = _copy(
      conversation,
      readBy: uid,
      readAt: _tick(),
    );
    _emit();
  }

  @override
  Future<bool> isBlocked(String uid, String otherUid) async =>
      blocked[uid]?.contains(otherUid) ?? false;

  @override
  Stream<bool> watchBlocked(String uid, String otherUid) =>
      _watch(() => blocked[uid]?.contains(otherUid) ?? false);

  @override
  Future<void> setBlocked(
    String uid,
    String otherUid, {
    required bool blocked,
  }) async {
    final set = this.blocked.putIfAbsent(uid, () => {});
    blocked ? set.add(otherUid) : set.remove(otherUid);
    _emit();
  }

  Conversation _copy(
    Conversation c, {
    String? lastMessage,
    DateTime? lastMessageAt,
    required String readBy,
    required DateTime readAt,
  }) {
    return Conversation(
      id: c.id,
      participantIds: c.participantIds,
      listingId: c.listingId,
      listingTitle: c.listingTitle,
      lastMessage: lastMessage ?? c.lastMessage,
      lastMessageAt: lastMessageAt ?? c.lastMessageAt,
      lastReadAt: {...c.lastReadAt, readBy: readAt},
    );
  }
}
