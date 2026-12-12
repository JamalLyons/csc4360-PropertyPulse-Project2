import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'user_profile.dart';

/// Lifecycle of a seller listing.
enum ListingStatus {
  draft,
  published,
  archived;

  String get label => switch (this) {
    ListingStatus.draft => 'Draft',
    ListingStatus.published => 'Published',
    ListingStatus.archived => 'Archived',
  };

  static ListingStatus fromString(String? value) {
    return switch (value) {
      'published' => ListingStatus.published,
      'archived' => ListingStatus.archived,
      _ => ListingStatus.draft,
    };
  }
}

/// Home type stored on `listings.propertyType`.
enum PropertyType {
  house,
  condo,
  townhouse,
  apartment,
  land;

  String get label => switch (this) {
    PropertyType.house => 'House',
    PropertyType.condo => 'Condo',
    PropertyType.townhouse => 'Townhouse',
    PropertyType.apartment => 'Apartment',
    PropertyType.land => 'Land',
  };

  static PropertyType? fromString(String? value) {
    for (final type in PropertyType.values) {
      if (type.name == value) return type;
    }
    return null;
  }
}

/// Amenity ids stored in `listings.amenities`. Labels are for the UI.
const Map<String, String> kListingAmenities = {
  'parking': 'Parking',
  'pool': 'Pool',
  'gym': 'Gym',
  'petFriendly': 'Pet friendly',
  'laundry': 'Laundry',
  'balcony': 'Balcony',
  'hardwood': 'Hardwood floors',
  'centralAir': 'Central air',
};

/// Shared limits for listing writes, search, and Storage rules.
abstract final class ListingLimits {
  static const int maxPrice = 100000000;
  static const int maxImages = 6;
  static const int maxImageBytes = 5 * 1024 * 1024;
  static const int maxAmenities = 8;
  static const int maxBedrooms = 20;
  static const int maxBathrooms = 20;
  static const int maxLivingAreaSqft = 100000;
}

/// A byte payload waiting to be uploaded to Cloud Storage.
class ListingImageDraft {
  const ListingImageDraft({
    required this.bytes,
    required this.contentType,
    required this.fileName,
  });

  final Uint8List bytes;
  final String contentType;
  final String fileName;
}

/// Result of a successful Storage upload.
class UploadedListingImage {
  const UploadedListingImage({required this.url, required this.path});

  final String url;
  final String path;
}

class ListingPermissionException implements Exception {
  const ListingPermissionException(this.message);
  final String message;
}

class ListingValidationException implements Exception {
  const ListingValidationException(this.messages);
  final List<String> messages;

  String get message => messages.join('\n');
}

class ListingImageException implements Exception {
  const ListingImageException(this.message);
  final String message;
}

/// Checks image bytes before they are sent to Cloud Storage.
abstract final class ListingImageGuard {
  static void check({
    required int byteLength,
    required String contentType,
    required bool forceFailure,
  }) {
    if (forceFailure) {
      throw const ListingImageException(
        'Upload failed before the file was stored. Turn off "Force the next upload to fail" and try again.',
      );
    }
    if (byteLength <= 0) {
      throw const ListingImageException('The selected image is empty.');
    }
    if (byteLength > ListingLimits.maxImageBytes) {
      throw const ListingImageException('Each image must be 5 MB or smaller.');
    }
    if (!contentType.startsWith('image/')) {
      throw const ListingImageException('Only image files can be uploaded.');
    }
  }
}

String cityKeyOf(String city) =>
    city.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

String formatListingPrice(int price) {
  final digits = price.toString();
  final buffer = StringBuffer(r'$');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

/// Property listing stored at `listings/{listingId}`.
class Listing {
  const Listing({
    required this.id,
    required this.sellerId,
    required this.title,
    required this.description,
    required this.price,
    required this.city,
    required this.cityKey,
    required this.propertyType,
    required this.amenities,
    required this.status,
    required this.imageUrls,
    this.bedrooms,
    this.bathrooms,
    this.livingAreaSqft,
    this.latitude,
    this.longitude,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String sellerId;
  final String title;
  final String description;
  final int price;
  final String city;
  final String cityKey;
  final PropertyType propertyType;
  final List<String> amenities;
  final ListingStatus status;
  final List<String> imageUrls;
  final int? bedrooms;
  final int? bathrooms;
  final int? livingAreaSqft;
  final double? latitude;
  final double? longitude;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory Listing.fromMap(Map<String, dynamic> map, {required String id}) {
    final city = (map['city'] as String?) ?? '';
    final storedKey = map['cityKey'] as String?;
    final type = PropertyType.fromString(map['propertyType'] as String?);
    return Listing(
      id: id,
      sellerId: (map['sellerId'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      description: (map['description'] as String?) ?? '',
      price: (map['price'] as num?)?.toInt() ?? 0,
      city: city,
      cityKey: (storedKey == null || storedKey.trim().isEmpty)
          ? cityKeyOf(city)
          : storedKey,
      propertyType: type ?? PropertyType.house,
      amenities: [
        for (final amenity in (map['amenities'] as List?) ?? const [])
          if (amenity is String) amenity,
      ],
      status: ListingStatus.fromString(map['status'] as String?),
      imageUrls: [
        for (final url in (map['imageUrls'] as List?) ?? const [])
          if (url is String) url,
      ],
      bedrooms: _optionalInt(map['bedrooms']),
      bathrooms: _optionalInt(map['bathrooms']),
      livingAreaSqft: _optionalInt(map['livingAreaSqft']),
      latitude: _optionalDouble(map['latitude']),
      longitude: _optionalDouble(map['longitude']),
      createdAt: _parseTimestamp(map['createdAt']),
      updatedAt: _parseTimestamp(map['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'sellerId': sellerId,
      'title': title.trim(),
      'description': description.trim(),
      'price': price,
      'city': city.trim(),
      'cityKey': cityKeyOf(city),
      'propertyType': propertyType.name,
      'amenities': amenities,
      'status': status.name,
      'imageUrls': imageUrls,
      if (bedrooms != null) 'bedrooms': bedrooms,
      if (bathrooms != null) 'bathrooms': bathrooms,
      if (livingAreaSqft != null) 'livingAreaSqft': livingAreaSqft,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
    };
  }

  Listing copyWith({
    String? id,
    String? sellerId,
    String? title,
    String? description,
    int? price,
    String? city,
    PropertyType? propertyType,
    List<String>? amenities,
    ListingStatus? status,
    List<String>? imageUrls,
    int? bedrooms,
    int? bathrooms,
    int? livingAreaSqft,
    double? latitude,
    double? longitude,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    final nextCity = city ?? this.city;
    return Listing(
      id: id ?? this.id,
      sellerId: sellerId ?? this.sellerId,
      title: title ?? this.title,
      description: description ?? this.description,
      price: price ?? this.price,
      city: nextCity,
      cityKey: cityKeyOf(nextCity),
      propertyType: propertyType ?? this.propertyType,
      amenities: amenities ?? this.amenities,
      status: status ?? this.status,
      imageUrls: imageUrls ?? this.imageUrls,
      bedrooms: bedrooms ?? this.bedrooms,
      bathrooms: bathrooms ?? this.bathrooms,
      livingAreaSqft: livingAreaSqft ?? this.livingAreaSqft,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  static DateTime? _parseTimestamp(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }

  static int? _optionalInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return null;
  }

  static double? _optionalDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return null;
  }
}

/// Who may create or change a listing.
abstract final class ListingAccess {
  static void assertCanCreate(UserRole role) {
    if (role != UserRole.seller) {
      throw const ListingPermissionException(
        'Only seller accounts can create listings.',
      );
    }
  }

  static void assertCanEdit({
    required String currentUserUid,
    required UserRole role,
    required String sellerId,
  }) {
    if (role != UserRole.seller) {
      throw const ListingPermissionException(
        'Only seller accounts can change listings.',
      );
    }
    if (currentUserUid != sellerId) {
      throw const ListingPermissionException(
        'Only the seller who owns this listing can change it.',
      );
    }
  }
}

/// Field checks shared by the form and [ListingService].
abstract final class ListingValidators {
  static List<String> validate(
    Listing listing, {
    required bool publishing,
    int pendingImageCount = 0,
  }) {
    final errors = <String>[];
    final title = listing.title.trim();
    if (title.length < 3) {
      errors.add('Title must be at least 3 characters.');
    } else if (title.length > 80) {
      errors.add('Title must be 80 characters or less.');
    }

    final description = listing.description.trim();
    if (description.length < 10) {
      errors.add('Description must be at least 10 characters.');
    } else if (description.length > 2000) {
      errors.add('Description must be 2000 characters or less.');
    }

    if (listing.price < 1 || listing.price > ListingLimits.maxPrice) {
      errors.add(
        'Price must be a whole dollar amount from \$1 to \$100,000,000.',
      );
    }

    final city = listing.city.trim();
    if (city.length < 2 || city.length > 60) {
      errors.add('City must be 2 to 60 characters.');
    }

    if (listing.amenities.length > ListingLimits.maxAmenities) {
      errors.add('Choose at most ${ListingLimits.maxAmenities} amenities.');
    }
    for (final amenity in listing.amenities) {
      if (!kListingAmenities.containsKey(amenity)) {
        errors.add('Unknown amenity: $amenity.');
      }
    }
    if (listing.amenities.toSet().length != listing.amenities.length) {
      errors.add('Each amenity can be selected only once.');
    }

    if (listing.bedrooms != null &&
        (listing.bedrooms! < 0 ||
            listing.bedrooms! > ListingLimits.maxBedrooms)) {
      errors.add(
        'Bedrooms must be a whole number from 0 to ${ListingLimits.maxBedrooms}.',
      );
    }
    if (listing.bathrooms != null &&
        (listing.bathrooms! < 0 ||
            listing.bathrooms! > ListingLimits.maxBathrooms)) {
      errors.add(
        'Bathrooms must be a whole number from 0 to ${ListingLimits.maxBathrooms}.',
      );
    }
    if (listing.livingAreaSqft != null &&
        (listing.livingAreaSqft! < 1 ||
            listing.livingAreaSqft! > ListingLimits.maxLivingAreaSqft)) {
      errors.add(
        'Living area must be from 1 to ${ListingLimits.maxLivingAreaSqft} square feet.',
      );
    }
    if (listing.latitude != null &&
        (listing.latitude! < -90 || listing.latitude! > 90)) {
      errors.add('Latitude must be from -90 to 90.');
    }
    if (listing.longitude != null &&
        (listing.longitude! < -180 || listing.longitude! > 180)) {
      errors.add('Longitude must be from -180 to 180.');
    }
    if ((listing.latitude == null) != (listing.longitude == null)) {
      errors.add('Enter both latitude and longitude, or leave both blank.');
    }

    final imageCount = listing.imageUrls.length + pendingImageCount;
    if (imageCount > ListingLimits.maxImages) {
      errors.add(
        'A listing can have at most ${ListingLimits.maxImages} images.',
      );
    }
    if (publishing && imageCount < 1) {
      errors.add('Publish requires at least one image.');
    }
    return errors;
  }
}
