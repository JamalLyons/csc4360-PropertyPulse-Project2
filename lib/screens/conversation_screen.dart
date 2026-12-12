import 'package:material_ui/material_ui.dart';

import '../models/conversation.dart';
import '../services/messaging_service.dart';

/// One live thread. Opening it marks it read for the current user.
class ConversationScreen extends StatefulWidget {
  const ConversationScreen({
    super.key,
    required this.conversationId,
    required this.currentUserUid,
    required this.messagingService,
  });

  final String conversationId;
  final String currentUserUid;
  final MessagingService messagingService;

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  late final Stream<Conversation?> _conversation = widget.messagingService
      .watchConversation(widget.conversationId);
  late final Stream<List<Message>> _messages = widget.messagingService
      .watchMessages(widget.conversationId);
  final _input = TextEditingController();

  String? _otherUid;
  Stream<bool>? _iBlocked;
  Stream<bool>? _theyBlocked;
  int _seenCount = -1;
  bool _sending = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _markRead() {
    widget.messagingService
        .markRead(widget.conversationId, widget.currentUserUid)
        .catchError((_) {});
  }

  /// Marks the thread read on open and whenever a new message shows up while
  /// it is open, so the inbox dot does not return for messages already seen.
  void _onMessages(int count) {
    if (count == _seenCount) return;
    _seenCount = count;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _markRead();
    });
  }

  void _bindBlockStreams(String otherUid) {
    if (_otherUid == otherUid) return;
    _otherUid = otherUid;
    _iBlocked = widget.messagingService.watchBlocked(
      widget.currentUserUid,
      otherUid,
    );
    _theyBlocked = widget.messagingService.watchBlocked(
      otherUid,
      widget.currentUserUid,
    );
  }

  Future<void> _send() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      await widget.messagingService.send(
        conversationId: widget.conversationId,
        currentUserUid: widget.currentUserUid,
        text: _input.text,
      );
      _input.clear();
    } on MessageValidationException catch (error) {
      _snack(error.message);
    } on MessagingPermissionException catch (error) {
      _snack(error.message);
    } catch (_) {
      _snack('Could not send that message. Try again.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _setBlocked(bool block) async {
    final other = _otherUid;
    if (other == null) return;
    try {
      if (block) {
        await widget.messagingService.block(widget.currentUserUid, other);
      } else {
        await widget.messagingService.unblock(widget.currentUserUid, other);
      }
      _snack(block ? 'User blocked.' : 'User unblocked.');
    } catch (_) {
      _snack('Could not update the block. Try again.');
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Conversation?>(
      stream: _conversation,
      builder: (context, snapshot) {
        final conversation = snapshot.data;
        if (conversation != null) {
          _bindBlockStreams(
            conversation.otherParticipant(widget.currentUserUid),
          );
        }
        return StreamBuilder<bool>(
          stream: _iBlocked,
          builder: (context, iBlockedSnap) {
            return StreamBuilder<bool>(
              stream: _theyBlocked,
              builder: (context, theyBlockedSnap) {
                final iBlocked = iBlockedSnap.data ?? false;
                final blocked = iBlocked || (theyBlockedSnap.data ?? false);
                return Scaffold(
                  appBar: AppBar(
                    title: Text(conversation?.listingTitle ?? 'Conversation'),
                    actions: [
                      if (conversation != null)
                        PopupMenuButton<bool>(
                          key: const Key('thread-menu'),
                          onSelected: _setBlocked,
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              key: const Key('toggle-block'),
                              value: !iBlocked,
                              child: Text(
                                iBlocked ? 'Unblock user' : 'Block user',
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  body: Column(
                    children: [
                      Expanded(child: _messageList()),
                      _sendBox(blocked: blocked || conversation == null),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _messageList() {
    return StreamBuilder<List<Message>>(
      stream: _messages,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Could not load messages.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final messages = snapshot.data!;
        _onMessages(messages.length);
        if (messages.isEmpty) {
          return const Center(
            child: Text(
              'No messages yet. Say hello.',
              key: Key('thread-empty'),
            ),
          );
        }
        // Reversed so the newest message sits at the bottom of the screen.
        return ListView.builder(
          reverse: true,
          padding: const EdgeInsets.all(12),
          itemCount: messages.length,
          itemBuilder: (context, index) {
            final message = messages[messages.length - 1 - index];
            return _Bubble(
              key: Key('message-${message.id}'),
              text: message.text,
              mine: message.senderId == widget.currentUserUid,
            );
          },
        );
      },
    );
  }

  Widget _sendBox({required bool blocked}) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                key: const Key('message-input'),
                controller: _input,
                enabled: !blocked,
                minLines: 1,
                maxLines: 4,
                maxLength: kMaxMessageLength,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: blocked ? kBlockedMessage : 'Message',
                  counterText: '',
                ),
              ),
            ),
            IconButton(
              key: const Key('send-message'),
              tooltip: 'Send',
              color: theme.colorScheme.primary,
              onPressed: blocked || _sending ? null : _send,
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({super.key, required this.text, required this.mine});

  final String text;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        constraints: const BoxConstraints(maxWidth: 320),
        decoration: BoxDecoration(
          color: mine
              ? scheme.primaryContainer
              : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(text),
      ),
    );
  }
}
