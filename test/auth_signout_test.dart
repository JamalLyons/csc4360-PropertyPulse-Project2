import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:property_pulse/services/auth_service.dart';
import 'package:property_pulse/services/profile_service.dart';
import 'package:property_pulse/services/push_service.dart';

/// Shared log so the tests can check the order of calls.
final _calls = <String>[];

class _User implements User {
  _User(this.uid);

  @override
  final String uid;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth implements FirebaseAuth {
  User? user;

  @override
  User? get currentUser => user;

  @override
  Future<void> signOut() async {
    _calls.add('auth.signOut');
    user = null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Profiles implements ProfileService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Push extends PushService {
  @override
  Future<void> stop(String uid) async => _calls.add('push.stop:$uid');
}

void main() {
  setUp(_calls.clear);

  AuthService service(_Auth auth) => AuthService(
    auth: auth,
    profileService: _Profiles(),
    pushService: _Push(),
  );

  test(
    'sign-out stops push for the signed-in uid before signing out',
    () async {
      final auth = _Auth()..user = _User('seller-1');

      await service(auth).signOut();

      expect(_calls, ['push.stop:seller-1', 'auth.signOut']);
    },
  );

  test('sign-out with no user skips push', () async {
    await service(_Auth()).signOut();

    expect(_calls, ['auth.signOut']);
  });

  test('falls back to PushService.instance', () async {
    final previous = PushService.instance;
    PushService.instance = _Push();
    addTearDown(() => PushService.instance = previous);
    final auth = _Auth()..user = _User('buyer-1');

    await AuthService(auth: auth, profileService: _Profiles()).signOut();

    expect(_calls, ['push.stop:buyer-1', 'auth.signOut']);
  });
}
