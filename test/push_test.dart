import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:property_pulse/models/user_profile.dart';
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

  @override
  Future<void> start(String uid) async => started.add(uid);

  @override
  Stream<PushMessage> get onForeground => foreground.stream;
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
            repository: MemoryListingRepository(),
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
}
