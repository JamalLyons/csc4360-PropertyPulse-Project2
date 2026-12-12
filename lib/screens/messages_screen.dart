import 'package:material_ui/material_ui.dart';

import '../models/conversation.dart';
import '../services/messaging_service.dart';
import 'conversation_screen.dart';

/// Live list of the user's conversations, newest message first.
class MessagesScreen extends StatefulWidget {
  const MessagesScreen({
    super.key,
    required this.currentUserUid,
    required this.messagingService,
  });

  final String currentUserUid;
  final MessagingService messagingService;

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  late final Stream<List<Conversation>> _inbox = widget.messagingService
      .watchInbox(widget.currentUserUid);

  void _open(Conversation conversation) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ConversationScreen(
          conversationId: conversation.id,
          currentUserUid: widget.currentUserUid,
          messagingService: widget.messagingService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Messages')),
      body: StreamBuilder<List<Conversation>>(
        stream: _inbox,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load messages.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final conversations = snapshot.data!;
          if (conversations.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No conversations yet. Open a listing and tap Message seller.',
                  key: Key('messages-empty'),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView(
            children: [
              for (final conversation in conversations)
                ListTile(
                  key: Key('conversation-${conversation.id}'),
                  leading: const Icon(Icons.home_outlined),
                  title: Text(conversation.listingTitle),
                  subtitle: Text(
                    conversation.lastMessage.isEmpty
                        ? 'No messages yet'
                        : conversation.lastMessage,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: conversation.isUnreadFor(widget.currentUserUid)
                      ? Container(
                          key: Key('unread-${conversation.id}'),
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            shape: BoxShape.circle,
                          ),
                        )
                      : null,
                  onTap: () => _open(conversation),
                ),
            ],
          );
        },
      ),
    );
  }
}
