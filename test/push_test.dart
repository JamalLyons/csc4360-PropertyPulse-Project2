import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:property_pulse/models/listing.dart';
import 'package:property_pulse/models/user_profile.dart';
import 'package:property_pulse/screens/listing_detail_screen.dart';
import 'package:property_pulse/screens/main_shell.dart';
import 'package:property_pulse/services/auth_service.dart';
import 'package:property_pulse/services/listing_service.dart';
import 'package:property_pulse/services/messaging_service.dart';
import 'package:property_pulse/services/profile_service.dart';
import 'package:property_pulse/services/push_service.dart';
import 'package:property_pulse/services/saved_service.dart';
import 'package:property_pulse/services/viewing_service.dart';

import 'support/memory_listing_repository.dart';
import 'support/memory_messaging_repository.dart';
import 'support/memory_saved_repository.dart';
import 'support/memory_viewing_repository.dart';

const _uid = 'buyer-1';

class _FakePush extends PushService {
  final started = <String>[];
  final foreground = StreamController<PushMessage>.broadcast();
  final opened = StreamController<PushMessage>.broadcast();
  PushMessage? launch;

  @override
  Future<void> start(String uid) async => started.add(uid);

  @override
  Stream<PushMessage> get onForeground => foreground.stream;

  @override
  Stream<PushMessage> get onOpened => opened.stream;

  @override
  Future<PushMessage?> initialMessage() async => launch;
}

class _Auth implements AuthService {
  @override
  User? get currentUser => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Profiles implements ProfileService {
  static const profile = UserProfile(
    uid: _uid,
    displayName: 'Sam Buyer',
    role: UserRole.buyer,
  );

  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(profile);

  @override
  Stream<PrivateContactInfo?> watchPrivateContact(String uid) =>
      Stream.value(const PrivateContactInfo(email: 'sam@example.com'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakePush push;

  setUp(() {
    push = _FakePush();
    PushService.instance = push;
  });

  tearDown(() => PushService.instance = PushService());

  Future<void> pumpShell(WidgetTester tester) async {
    final listings = MemoryListingRepository();
    await listings.upsert(
      const Listing(
        id: 'home',
        sellerId: 'seller-1',
        title: 'Lake house',
        description: 'A listing used in push tests.',
        price: 300000,
        city: 'Atlanta',
        cityKey: 'atlanta',
        propertyType: PropertyType.house,
        amenities: [],
        status: ListingStatus.published,
        imageUrls: [],
      ),
    );
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: MainShell(
          currentUserUid: _uid,
          authService: _Auth(),
          profileService: _Profiles(),
          listingService: ListingService(
            repository: listings,
            imageUploader: RecordingUploader(),
          ),
          viewingService: ViewingService(repository: MemoryViewingRepository()),
          savedService: SavedService(repository: MemorySavedRepository()),
          messagingService: MessagingService(
            repository: MemoryMessagingRepository(),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('starts push for the signed-in user', (tester) async {
    await pumpShell(tester);
    expect(push.started, [_uid]);
  });

  testWidgets('a foreground push shows a snackbar', (tester) async {
    await pumpShell(tester);
    push.foreground.add(
      const PushMessage(title: 'Viewing confirmed', body: 'Lake house'),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Viewing confirmed: Lake house'), findsOneWidget);
  });

  test('a push picks its screen from the data payload', () {
    PushDestination to(Map<String, dynamic> data) =>
        PushMessage(data: data).destination;
    expect(to({'listingId': 'home'}), PushDestination.listing);
    expect(
      to({'viewingId': 'v1', 'listingId': 'home'}),
      PushDestination.viewings,
    );
    expect(to({'conversationId': 'c1'}), PushDestination.messages);
    expect(to({'listingId': ''}), PushDestination.none);
    expect(to({}), PushDestination.none);
  });

  testWidgets('tapping a listing push opens the listing', (tester) async {
    await pumpShell(tester);
    push.opened.add(const PushMessage(data: {'listingId': 'home'}));
    await tester.pumpAndSettle();
    expect(find.byType(ListingDetailScreen), findsOneWidget);
    expect(find.text('Lake house'), findsWidgets);
  });

  testWidgets('a viewing push that launched the app opens the Inbox', (
    tester,
  ) async {
    push.launch = const PushMessage(data: {'viewingId': 'v1'});
    await pumpShell(tester);
    await tester.pump();
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.selectedIndex, 2);
  });
}
