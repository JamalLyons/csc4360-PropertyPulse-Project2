import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

/// Topic every signed-in user joins; new published listings are sent to it.
const String kNewListingsTopic = 'new_listings';

/// The parts of a push the app uses.
class PushMessage {
  const PushMessage({this.title = '', this.body = '', this.data = const {}});

  final String title;
  final String body;
  final Map<String, dynamic> data;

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

  /// Pushes that arrive while the app is open (no system notification shows).
  Stream<PushMessage> get onForeground => const Stream.empty();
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
  Stream<PushMessage> get onForeground =>
      FirebaseMessaging.onMessage.map(PushMessage.fromRemote);

  Future<void> _saveToken(String uid, String token) {
    return _db
        .collection('users')
        .doc(uid)
        .collection('private')
        .doc('fcm')
        .set({'token': token, 'updatedAt': FieldValue.serverTimestamp()});
  }
}
