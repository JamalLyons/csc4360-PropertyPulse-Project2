import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../models/user_profile.dart';
import 'profile_service.dart';
import 'push_service.dart';

/// Handles Firebase Authentication (email/password, password reset, Google Sign-In)
/// and initializes the corresponding Firestore profile on first sign-in.
class AuthService {
  AuthService({
    FirebaseAuth? auth,
    ProfileService? profileService,
    this._pushService,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _profileService = profileService ?? ProfileService();

  final FirebaseAuth _auth;
  final ProfileService _profileService;
  final PushService? _pushService;
  bool _googleInitialized = false;

  Stream<User?> authStateChanges() => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    return _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<UserCredential> registerWithEmailAndPassword({
    required String email,
    required String password,
    required String displayName,
    required UserRole role,
    String city = '',
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    final user = credential.user;
    if (user != null) {
      await user.updateDisplayName(displayName.trim());
      await _profileService.createInitialProfile(
        uid: user.uid,
        email: email.trim(),
        displayName: displayName.trim(),
        role: role,
        city: city.trim(),
      );
    }

    return credential;
  }

  Future<void> sendPasswordResetEmail(String email) {
    return _auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<UserCredential?> signInWithGoogle({
    UserRole defaultRole = UserRole.buyer,
  }) async {
    if (!_googleInitialized) {
      await GoogleSignIn.instance.initialize();
      _googleInitialized = true;
    }

    final googleUser = await GoogleSignIn.instance.authenticate();
    final googleAuth = googleUser.authentication;
    if (googleAuth.idToken == null) {
      throw FirebaseAuthException(
        code: 'missing-google-id-token',
        message: 'Google Sign-In did not return an ID token.',
      );
    }

    final credential = GoogleAuthProvider.credential(
      idToken: googleAuth.idToken,
    );
    final userCredential = await _auth.signInWithCredential(credential);

    final user = userCredential.user;
    if (user != null) {
      await _profileService.ensureProfileExists(
        uid: user.uid,
        email: user.email ?? '',
        displayName: user.displayName ?? 'PropertyPulse User',
        photoUrl: user.photoURL,
        defaultRole: defaultRole,
      );
    }

    return userCredential;
  }

  Future<void> signOut() async {
    final uid = _auth.currentUser?.uid;
    if (uid != null) {
      // Before signing out: deleting the token needs the user's own access.
      await (_pushService ?? PushService.instance).stop(uid);
    }
    if (_googleInitialized) {
      await GoogleSignIn.instance.signOut();
    }
    await _auth.signOut();
  }
}
