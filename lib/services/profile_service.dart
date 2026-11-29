import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/user_profile.dart';

/// Manages public/shared profiles (`users/{uid}`) and owner-only private
/// contact details (`users/{uid}/private/contact`) in Cloud Firestore.
class ProfileService {
  ProfileService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _profileDoc(String uid) =>
      _firestore.collection('users').doc(uid);

  DocumentReference<Map<String, dynamic>> _privateContactDoc(String uid) =>
      _profileDoc(uid).collection('private').doc('contact');

  Stream<UserProfile?> watchProfile(String uid) {
    return _profileDoc(uid).snapshots().map((snapshot) {
      final data = snapshot.data();
      if (!snapshot.exists || data == null) return null;
      return UserProfile.fromMap(data, fallbackUid: snapshot.id);
    });
  }

  Future<UserProfile?> getProfile(String uid) async {
    final snapshot = await _profileDoc(uid).get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    return UserProfile.fromMap(data, fallbackUid: snapshot.id);
  }

  Stream<PrivateContactInfo?> watchPrivateContact(String uid) {
    return _privateContactDoc(uid).snapshots().map((snapshot) {
      final data = snapshot.data();
      if (!snapshot.exists || data == null) return null;
      return PrivateContactInfo.fromMap(data);
    });
  }

  Future<void> createInitialProfile({
    required String uid,
    required String email,
    required String displayName,
    required UserRole role,
    String city = '',
    String? photoUrl,
  }) async {
    final batch = _firestore.batch();
    final now = FieldValue.serverTimestamp();

    batch.set(_profileDoc(uid), {
      'uid': uid,
      'displayName': displayName.trim(),
      'role': role.name,
      'bio': '',
      'city': city.trim(),
      'photoUrl': ?photoUrl,
      'createdAt': now,
      'updatedAt': now,
    });

    batch.set(_privateContactDoc(uid), {
      'email': email.trim(),
      'phone': '',
      'preferredContactMethod': PreferredContactMethod.inApp.name,
      'updatedAt': now,
    });

    await batch.commit();
  }

  Future<void> ensureProfileExists({
    required String uid,
    required String email,
    required String displayName,
    String? photoUrl,
    UserRole defaultRole = UserRole.buyer,
  }) async {
    final existing = await _profileDoc(uid).get();
    if (existing.exists) return;

    await createInitialProfile(
      uid: uid,
      email: email,
      displayName: displayName,
      role: defaultRole,
      photoUrl: photoUrl,
    );
  }

  Future<void> updateProfile(UserProfile profile) async {
    await _profileDoc(profile.uid).set(
      {
        ...profile.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  Future<void> updatePrivateContact(
    String uid,
    PrivateContactInfo contact,
  ) async {
    await _privateContactDoc(uid).set(
      {
        ...contact.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }
}
