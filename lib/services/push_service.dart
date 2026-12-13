import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

/// Topic every signed-in user joins; new published listings are sent to it.
const String kNewListingsTopic = 'new_listings';

/// Screen a tapped push opens.
enum PushDestination { listing, viewings, messages, none }

/// The parts of a push the app uses.
class PushMessage {
  const PushMessage({this.title = '', this.body = '', this.data = const {}});

  final String title;
  final String body;
  final Map<String, dynamic> data;

  String? get listingId => _id('listingId');
  String? get viewingId => _id('viewingId');
  String? get conversationId => _id('conversationId');

  /// A viewing push also carries its listing id, so the viewing wins.
  PushDestination get destination {
    if (viewingId != null) return PushDestination.viewings;
    if (conversationId != null) return PushDestination.messages;
    if (listingId != null) return PushDestination.listing;
    return PushDestination.none;
  }

  String? _id(String key) {
    final value = data[key];
    return value is String && value.isNotEmpty ? value : null;
  }

  factory PushMessage.fromRemote(RemoteMessage message) => PushMessage(
    title: message.notification?.title ?? '',
    body: message.notification?.body ?? '',
    data: message.data,
  );
}

/// Push notifications. The base class does nothing, so tests need no Firebase.
/// `main.dart` sets [instance] to a [FirebasePushService].
class PushService {
  PushService();

  static PushService instance = PushService();

  /// Called after sign-in: asks for permission and saves this device's token.
  Future<void> start(String uid) async {}

  /// Called before sign-out, while [uid] can still write its own documents:
  /// removes this device's token so the next user does not get [uid]'s pushes.
  Future<void> stop(String uid) async {}

  /// Pushes that arrive while the app is open (no system notification shows).
  Stream<PushMessage> get onForeground => const Stream.empty();

  /// Notifications tapped while the app was in the background.
  Stream<PushMessage> get onOpened => const Stream.empty();

  /// The notification tapped to launch the app from terminated, if any.
  Future<PushMessage?> initialMessage() async => null;
}

/// Saves the FCM token to `users/{uid}/private/fcm` and keeps it current.
class FirebasePushService extends PushService {
  FirebasePushService({FirebaseMessaging? messaging, FirebaseFirestore? db})
    : _messaging = messaging ?? FirebaseMessaging.instance,
      _db = db ?? FirebaseFirestore.instance;

  final FirebaseMessaging _messaging;
  final FirebaseFirestore _db;
  StreamSubscription<String>? _tokenRefresh;

  @override
  Future<void> start(String uid) async {
    try {
      await _messaging.requestPermission();
      // Registration tokens work with `admin.messaging().send({token})`.
      // The newer FID APIs are not used here.
      // ignore: deprecated_member_use
      final token = await _messaging.getToken();
      if (token != null) await _saveToken(uid, token);
      await _messaging.subscribeToTopic(kNewListingsTopic);
      await _tokenRefresh?.cancel();
      // ignore: deprecated_member_use
      _tokenRefresh = _messaging.onTokenRefresh.listen(
        (token) => _saveToken(uid, token),
      );
    } catch (_) {
      // Push is best effort; the app works without it.
    }
  }

  @override
  Future<void> stop(String uid) async {
    await _tokenRefresh?.cancel();
    _tokenRefresh = null;
    // Each step runs on its own so one failure does not skip the rest.
    // The token document goes first: the owner-only rule blocks it after
    // sign-out, and it is what the Cloud Functions read.
    await _quietly(() => _tokenDoc(uid).delete());
    await _quietly(() => _messaging.unsubscribeFromTopic(kNewListingsTopic));
    // ignore: deprecated_member_use
    await _quietly(_messaging.deleteToken);
  }

  @override
  Stream<PushMessage> get onForeground =>
      FirebaseMessaging.onMessage.map(PushMessage.fromRemote);

  @override
  Stream<PushMessage> get onOpened =>
      FirebaseMessaging.onMessageOpenedApp.map(PushMessage.fromRemote);

  @override
  Future<PushMessage?> initialMessage() async {
    final message = await _messaging.getInitialMessage();
    return message == null ? null : PushMessage.fromRemote(message);
  }

  DocumentReference<Map<String, dynamic>> _tokenDoc(String uid) =>
      _db.collection('users').doc(uid).collection('private').doc('fcm');

  Future<void> _saveToken(String uid, String token) => _tokenDoc(
    uid,
  ).set({'token': token, 'updatedAt': FieldValue.serverTimestamp()});

  Future<void> _quietly(Future<void> Function() step) async {
    try {
      await step();
    } catch (_) {
      // Best effort, like start().
    }
  }
}
