import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:property_pulse/models/conversation.dart';
import 'package:property_pulse/models/listing.dart';
import 'package:property_pulse/models/user_profile.dart';
import 'package:property_pulse/screens/conversation_screen.dart';
import 'package:property_pulse/screens/listing_detail_screen.dart';
import 'package:property_pulse/screens/messages_screen.dart';
import 'package:property_pulse/services/listing_service.dart';
import 'package:property_pulse/services/messaging_service.dart';

import 'support/memory_listing_repository.dart';
import 'support/memory_messaging_repository.dart';

const _buyer = 'buyer-1';
const _seller = 'seller-1';

Listing _listing() {
  return const Listing(
    id: 'home',
    sellerId: _seller,
    title: 'Lake house',
    description: 'A listing used in messaging tests.',
    price: 300000,
    city: 'Atlanta',
    cityKey: 'atlanta',
    propertyType: PropertyType.house,
    amenities: [],
    status: ListingStatus.published,
    imageUrls: [],
  );
}

Future<void> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: home));
  await tester.pump();
  await tester.pump();
}

void main() {
  late MemoryMessagingRepository repo;
  late MessagingService messaging;

  setUp(() {
    repo = MemoryMessagingRepository();
    messaging = MessagingService(repository: repo);
  });

  Future<String> open() =>
      messaging.openForListing(currentUserUid: _buyer, listing: _listing());

  test(
    'opening twice reuses one conversation with a deterministic id',
    () async {
      final first = await open();
      await messaging.send(
        conversationId: first,
        currentUserUid: _buyer,
        text: 'Hi',
      );
      final second = await open();

      expect(first, 'home_$_buyer');
      expect(second, first);
      expect(repo.conversations, hasLength(1));
      final conversation = repo.conversations[first]!;
      expect(conversation.participantIds, [_buyer, _seller]);
      expect(conversation.listingTitle, 'Lake house');
      expect(conversation.lastMessage, 'Hi');
    },
  );

  test('messages arrive in send order for both sides', () async {
    final id = await open();
    await messaging.send(
      conversationId: id,
      currentUserUid: _buyer,
      text: ' Is it available? ',
    );
    await messaging.send(
      conversationId: id,
      currentUserUid: _seller,
      text: 'Yes',
    );
    await messaging.send(
      conversationId: id,
      currentUserUid: _buyer,
      text: 'Great',
    );

    final thread = await messaging.watchMessages(id).first;
    expect(
      [for (final m in thread) m.text],
      ['Is it available?', 'Yes', 'Great'],
    );
    expect([for (final m in thread) m.senderId], [_buyer, _seller, _buyer]);
    expect(thread[0].sentAt!.isBefore(thread[1].sentAt!), isTrue);
    expect(repo.conversations[id]!.lastMessage, 'Great');
  });

  test('empty and too-long messages are rejected', () async {
    final id = await open();
    for (final text in ['', '   \n ', 'x' * (kMaxMessageLength + 1)]) {
      await expectLater(
        messaging.send(conversationId: id, currentUserUid: _buyer, text: text),
        throwsA(isA<MessageValidationException>()),
      );
    }
    // Exactly the cap is fine, and trimming happens before the length check.
    await messaging.send(
      conversationId: id,
      currentUserUid: _buyer,
      text: '  ${'x' * kMaxMessageLength}  ',
    );
    expect(repo.messages[id], hasLength(1));
  });

  test('either side blocking stops both from sending', () async {
    final id = await open();
    await messaging.block(_seller, _buyer);
    await expectLater(
      messaging.send(
        conversationId: id,
        currentUserUid: _buyer,
        text: 'Hello?',
      ),
      throwsA(
        isA<MessagingPermissionException>().having(
          (e) => e.message,
          'message',
          kBlockedMessage,
        ),
      ),
    );
    await expectLater(
      messaging.send(conversationId: id, currentUserUid: _seller, text: 'Hi'),
      throwsA(isA<MessagingPermissionException>()),
    );
    expect(repo.messages[id], isNull);

    await messaging.unblock(_seller, _buyer);
    await messaging.send(
      conversationId: id,
      currentUserUid: _buyer,
      text: 'Hi',
    );
    expect(repo.messages[id], hasLength(1));
  });

  test('a seller cannot start a chat on their own listing', () async {
    await expectLater(
      messaging.openForListing(currentUserUid: _seller, listing: _listing()),
      throwsA(isA<MessagingPermissionException>()),
    );
    expect(repo.conversations, isEmpty);
  });

  test(
    'unread flips on for the recipient only and off after reading',
    () async {
      final id = await open();
      expect(repo.conversations[id]!.isUnreadFor(_seller), isFalse);

      await messaging.send(
        conversationId: id,
        currentUserUid: _buyer,
        text: 'Hi',
      );
      expect(repo.conversations[id]!.isUnreadFor(_seller), isTrue);
      expect(repo.conversations[id]!.isUnreadFor(_buyer), isFalse);

      await messaging.markRead(id, _seller);
      expect(repo.conversations[id]!.isUnreadFor(_seller), isFalse);
    },
  );

  testWidgets('inbox dot clears after the seller opens the thread', (
    tester,
  ) async {
    final id = await open();
    await messaging.send(
      conversationId: id,
      currentUserUid: _buyer,
      text: 'Hi',
    );
    await _pump(
      tester,
      MessagesScreen(currentUserUid: _seller, messagingService: messaging),
    );
    expect(find.text('Lake house'), findsOneWidget);
    expect(find.byKey(Key('unread-$id')), findsOneWidget);

    await tester.tap(find.byKey(Key('conversation-$id')));
    await tester.pumpAndSettle();
    expect(find.byType(ConversationScreen), findsOneWidget);
    expect(find.text('Hi'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(Key('unread-$id')), findsNothing);
  });

  testWidgets('inbox lists newest conversation first', (tester) async {
    final older = await open();
    final newer = await messaging.openForListing(
      currentUserUid: 'buyer-2',
      listing: _listing(),
    );
    await messaging.send(
      conversationId: older,
      currentUserUid: _buyer,
      text: 'First',
    );
    await messaging.send(
      conversationId: newer,
      currentUserUid: 'buyer-2',
      text: 'Second',
    );
    await _pump(
      tester,
      MessagesScreen(currentUserUid: _seller, messagingService: messaging),
    );
    final newerTop = tester
        .getTopLeft(find.byKey(Key('conversation-$newer')))
        .dy;
    final olderTop = tester
        .getTopLeft(find.byKey(Key('conversation-$older')))
        .dy;
    expect(newerTop, lessThan(olderTop));
  });

  testWidgets('thread sends live and blocking disables the send box', (
    tester,
  ) async {
    final id = await open();
    await _pump(
      tester,
      ConversationScreen(
        conversationId: id,
        currentUserUid: _buyer,
        messagingService: messaging,
      ),
    );
    await tester.enterText(find.byKey(const Key('message-input')), 'Hello');
    await tester.tap(find.byKey(const Key('send-message')));
    await tester.pump();
    await tester.pump();
    expect(find.text('Hello'), findsOneWidget);

    // The seller replies from elsewhere and it shows up live.
    await messaging.send(
      conversationId: id,
      currentUserUid: _seller,
      text: 'Hi back',
    );
    await tester.pump();
    expect(find.text('Hi back'), findsOneWidget);

    await messaging.block(_seller, _buyer);
    await tester.pump();
    await tester.pump();
    final input = tester.widget<TextField>(
      find.byKey(const Key('message-input')),
    );
    expect(input.enabled, isFalse);
    expect(find.text(kBlockedMessage), findsOneWidget);
    final send = tester.widget<IconButton>(
      find.byKey(const Key('send-message')),
    );
    expect(send.onPressed, isNull);
  });

  testWidgets('block from the thread menu writes users/{uid}/blocked', (
    tester,
  ) async {
    final id = await open();
    await _pump(
      tester,
      ConversationScreen(
        conversationId: id,
        currentUserUid: _seller,
        messagingService: messaging,
      ),
    );
    await tester.tap(find.byKey(const Key('thread-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Block user'));
    await tester.pumpAndSettle();
    expect(repo.blocked[_seller], {_buyer});
    expect(find.text(kBlockedMessage), findsOneWidget);
  });

  testWidgets('Message seller is shown to buyers and hidden on own listing', (
    tester,
  ) async {
    final listings = MemoryListingRepository();
    await listings.upsert(_listing());
    final listingService = ListingService(
      repository: listings,
      imageUploader: RecordingUploader(),
    );

    Widget detail(String uid, UserRole role) => ListingDetailScreen(
      key: ValueKey(uid),
      listingId: 'home',
      currentUserUid: uid,
      role: role,
      listingService: listingService,
      messagingService: messaging,
    );

    await _pump(tester, detail(_seller, UserRole.seller));
    expect(find.byKey(const Key('message-seller')), findsNothing);

    await _pump(tester, detail(_buyer, UserRole.buyer));
    await tester.tap(find.byKey(const Key('message-seller')));
    await tester.pumpAndSettle();
    expect(find.byType(ConversationScreen), findsOneWidget);
    expect(repo.conversations.keys, ['home_$_buyer']);
  });
}
