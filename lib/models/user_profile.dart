import 'package:cloud_firestore/cloud_firestore.dart';

/// Role a user holds on PropertyPulse.
enum UserRole {
  buyer,
  seller;

  String get label => switch (this) {
        UserRole.buyer => 'Buyer',
        UserRole.seller => 'Seller',
      };

  static UserRole fromString(String? value) {
    return switch (value) {
      'seller' => UserRole.seller,
      _ => UserRole.buyer,
    };
  }
}

/// Preferred way for other users (when permitted) or notifications to reach a user.
enum PreferredContactMethod {
  inApp,
  email,
  phone;

  String get label => switch (this) {
        PreferredContactMethod.inApp => 'In-App Messaging',
        PreferredContactMethod.email => 'Email',
        PreferredContactMethod.phone => 'Phone',
      };

  static PreferredContactMethod fromString(String? value) {
    return switch (value) {
      'email' => PreferredContactMethod.email,
      'phone' => PreferredContactMethod.phone,
      _ => PreferredContactMethod.inApp,
    };
  }
}

/// Public/shared user profile stored at `users/{uid}`.
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.displayName,
    required this.role,
    this.bio = '',
    this.city = '',
    this.photoUrl,
    this.createdAt,
    this.updatedAt,
  });

  final String uid;
  final String displayName;
  final UserRole role;
  final String bio;
  final String city;
  final String? photoUrl;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory UserProfile.fromMap(Map<String, dynamic> map, {String? fallbackUid}) {
    return UserProfile(
      uid: (map['uid'] as String?) ?? fallbackUid ?? '',
      displayName: (map['displayName'] as String?) ?? '',
      role: UserRole.fromString(map['role'] as String?),
      bio: (map['bio'] as String?) ?? '',
      city: (map['city'] as String?) ?? '',
      photoUrl: map['photoUrl'] as String?,
      createdAt: _parseTimestamp(map['createdAt']),
      updatedAt: _parseTimestamp(map['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'displayName': displayName.trim(),
      'role': role.name,
      'bio': bio.trim(),
      'city': city.trim(),
      if (photoUrl != null) 'photoUrl': photoUrl,
    };
  }

  UserProfile copyWith({
    String? displayName,
    UserRole? role,
    String? bio,
    String? city,
    String? photoUrl,
  }) {
    return UserProfile(
      uid: uid,
      displayName: displayName ?? this.displayName,
      role: role ?? this.role,
      bio: bio ?? this.bio,
      city: city ?? this.city,
      photoUrl: photoUrl ?? this.photoUrl,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  static DateTime? _parseTimestamp(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }
}

/// Owner-only private contact details stored at `users/{uid}/private/contact`.
class PrivateContactInfo {
  const PrivateContactInfo({
    required this.email,
    this.phone = '',
    this.preferredContactMethod = PreferredContactMethod.inApp,
  });

  final String email;
  final String phone;
  final PreferredContactMethod preferredContactMethod;

  factory PrivateContactInfo.fromMap(Map<String, dynamic> map) {
    return PrivateContactInfo(
      email: (map['email'] as String?) ?? '',
      phone: (map['phone'] as String?) ?? '',
      preferredContactMethod: PreferredContactMethod.fromString(
        map['preferredContactMethod'] as String?,
      ),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'email': email.trim(),
      'phone': phone.trim(),
      'preferredContactMethod': preferredContactMethod.name,
    };
  }

  PrivateContactInfo copyWith({
    String? email,
    String? phone,
    PreferredContactMethod? preferredContactMethod,
  }) {
    return PrivateContactInfo(
      email: email ?? this.email,
      phone: phone ?? this.phone,
      preferredContactMethod:
          preferredContactMethod ?? this.preferredContactMethod,
    );
  }
}

/// Shared form validation helpers for auth and profile forms.
class ProfileValidators {
  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final RegExp _phoneRegex = RegExp(r'^[+\d\s().-]{7,20}$');

  static String? validateDisplayName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Display name is required.';
    if (trimmed.length < 2) return 'Display name must be at least 2 characters.';
    if (trimmed.length > 60) return 'Display name must be 60 characters or less.';
    return null;
  }

  static String? validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Email is required.';
    if (!_emailRegex.hasMatch(trimmed)) return 'Enter a valid email address.';
    return null;
  }

  static String? validatePassword(String? value) {
    final raw = value ?? '';
    if (raw.isEmpty) return 'Password is required.';
    if (raw.length < 6) return 'Password must be at least 6 characters.';
    return null;
  }

  static String? validatePhone(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null; // Optional field.
    if (!_phoneRegex.hasMatch(trimmed)) {
      return 'Enter a valid phone number (7–20 digits/symbols).';
    }
    return null;
  }

  static String? validateBio(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.length > 300) return 'Bio must be 300 characters or less.';
    return null;
  }
}
