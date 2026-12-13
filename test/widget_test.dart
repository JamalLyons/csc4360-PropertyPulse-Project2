import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:property_pulse/models/user_profile.dart';
import 'package:property_pulse/screens/auth_screen.dart';
import 'package:property_pulse/screens/profile_screen.dart';
import 'package:property_pulse/services/auth_service.dart';
import 'package:property_pulse/services/profile_service.dart';

class _FakeAuthService implements AuthService {
  @override
  Stream<User?> authStateChanges() => const Stream.empty();

  @override
  User? get currentUser => null;

  @override
  Future<UserCredential> registerWithEmailAndPassword({
    required String email,
    required String password,
    required String displayName,
    required UserRole role,
    String city = '',
  }) =>
      throw UnimplementedError();

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) =>
      throw UnimplementedError();

  @override
  Future<UserCredential?> signInWithGoogle({
    UserRole defaultRole = UserRole.buyer,
  }) async =>
      null;

  @override
  Future<void> signOut() async {}
}

class _FakeProfileService implements ProfileService {
  _FakeProfileService({
    required this.profile,
    required this.contact,
  });

  UserProfile profile;
  PrivateContactInfo contact;

  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(profile);

  @override
  Future<UserProfile?> getProfile(String uid) async => profile;

  @override
  Stream<PrivateContactInfo?> watchPrivateContact(String uid) =>
      Stream.value(contact);

  @override
  Future<void> createInitialProfile({
    required String uid,
    required String email,
    required String displayName,
    required UserRole role,
    String city = '',
    String? photoUrl,
  }) async {}

  @override
  Future<void> ensureProfileExists({
    required String uid,
    required String email,
    required String displayName,
    String? photoUrl,
    UserRole defaultRole = UserRole.buyer,
  }) async {}

  @override
  Future<void> updateProfile(UserProfile updated) async {
    profile = updated;
  }

  @override
  Future<void> updatePrivateContact(
    String uid,
    PrivateContactInfo updated,
  ) async {
    contact = updated;
  }
}

void main() {
  group('ProfileValidators', () {
    test('accepts valid display name, email, password, and phone', () {
      expect(ProfileValidators.validateDisplayName('Alex Rivera'), isNull);
      expect(ProfileValidators.validateEmail('alex@example.com'), isNull);
      expect(ProfileValidators.validatePassword('secret123'), isNull);
      expect(ProfileValidators.validatePhone('+1 (404) 555-0199'), isNull);
      expect(ProfileValidators.validatePhone(''), isNull);
    });

    test('rejects invalid and boundary inputs', () {
      expect(ProfileValidators.validateDisplayName('A'), isNotNull);
      expect(
        ProfileValidators.validateDisplayName('A' * 61),
        isNotNull,
      );
      expect(ProfileValidators.validateEmail('not-an-email'), isNotNull);
      expect(ProfileValidators.validatePassword('12345'), isNotNull);
      expect(ProfileValidators.validatePhone('123'), isNotNull);
      expect(ProfileValidators.validateBio('B' * 301), isNotNull);
    });
  });

  group('AuthScreen', () {
    testWidgets('shows validation errors on empty sign-in submit',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AuthScreen(authService: _FakeAuthService()),
        ),
      );

      await tester.tap(find.text('Sign in'));
      await tester.pump();

      expect(find.text('Email is required.'), findsOneWidget);
      expect(find.text('Password is required.'), findsOneWidget);
    });

    testWidgets('toggles to register mode with Buyer/Seller selector',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AuthScreen(authService: _FakeAuthService()),
        ),
      );

      await tester.tap(find.text('New to PropertyPulse? Create an account'));
      await tester.pump();

      expect(find.text('Display name'), findsOneWidget);
      expect(find.text('Buyer'), findsOneWidget);
      expect(find.text('Seller'), findsOneWidget);
      expect(find.text('Create account'), findsOneWidget);
    });
  });

  group('ProfileScreen ownership & privacy', () {
    testWidgets('owner sees private contact details and edit button',
        (tester) async {
      final service = _FakeProfileService(
        profile: const UserProfile(
          uid: 'user-1',
          displayName: 'Jordan Seller',
          role: UserRole.seller,
          city: 'Atlanta',
          bio: 'Listing Midtown condos.',
        ),
        contact: const PrivateContactInfo(
          email: 'jordan@example.com',
          phone: '404-555-0100',
          preferredContactMethod: PreferredContactMethod.phone,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ProfileScreen(
            profileUid: 'user-1',
            currentUserUid: 'user-1',
            profileService: service,
            authService: _FakeAuthService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Jordan Seller'), findsOneWidget);
      expect(find.text('Seller'), findsOneWidget);
      expect(find.text('Private Contact Details'), findsOneWidget);
      expect(find.text('jordan@example.com'), findsOneWidget);
      expect(find.byTooltip('Edit profile'), findsOneWidget);
      // Tests run in debug mode, where the owner gets the Crashlytics button.
      expect(find.byKey(const Key('test-crash')), findsOneWidget);
    });

    testWidgets('non-owner cannot see private contact details or edit button',
        (tester) async {
      final service = _FakeProfileService(
        profile: const UserProfile(
          uid: 'user-1',
          displayName: 'Jordan Seller',
          role: UserRole.seller,
          city: 'Atlanta',
        ),
        contact: const PrivateContactInfo(
          email: 'jordan@example.com',
          phone: '404-555-0100',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ProfileScreen(
            profileUid: 'user-1',
            currentUserUid: 'other-user',
            profileService: service,
            authService: _FakeAuthService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Jordan Seller'), findsOneWidget);
      expect(find.text('jordan@example.com'), findsNothing);
      expect(find.byTooltip('Edit profile'), findsNothing);
      expect(find.byKey(const Key('test-crash')), findsNothing);
      expect(
        find.text('Private contact details are hidden for other users.'),
        findsOneWidget,
      );
    });
  });
}
