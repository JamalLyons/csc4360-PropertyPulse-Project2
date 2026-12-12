import 'listing.dart';

/// Buyer filters for published listings.
class ListingSearchFilters {
  const ListingSearchFilters({
    this.city = '',
    this.minPrice,
    this.maxPrice,
    this.propertyType,
    this.amenities = const [],
  });

  final String city;
  final int? minPrice;
  final int? maxPrice;
  final PropertyType? propertyType;
  final List<String> amenities;

  bool get isActive =>
      city.trim().isNotEmpty ||
      minPrice != null ||
      maxPrice != null ||
      propertyType != null ||
      amenities.isNotEmpty;

  ListingSearchFilters copyWith({
    String? city,
    int? minPrice,
    int? maxPrice,
    PropertyType? propertyType,
    List<String>? amenities,
    bool clearMinPrice = false,
    bool clearMaxPrice = false,
    bool clearPropertyType = false,
  }) {
    return ListingSearchFilters(
      city: city ?? this.city,
      minPrice: clearMinPrice ? null : minPrice ?? this.minPrice,
      maxPrice: clearMaxPrice ? null : maxPrice ?? this.maxPrice,
      propertyType:
          clearPropertyType ? null : propertyType ?? this.propertyType,
      amenities: amenities ?? this.amenities,
    );
  }
}

/// Splits a search into the Firestore query and the on-device remainder.
///
/// Firestore can equality-filter location and type, range-filter only price,
/// and `array-contains` only one amenity. Further amenities are [localAmenities].
class ListingQueryPlan {
  const ListingQueryPlan({
    required this.cityKey,
    required this.propertyType,
    required this.minPrice,
    required this.maxPrice,
    required this.indexedAmenity,
    required this.localAmenities,
    this.validationError,
  });

  static const inclusivePriceNote =
      'Indexed search filters location and type as equalities, one amenity with array-contains, and price as the only range. Minimum and maximum prices are inclusive, up to \$100,000,000.';

  static const extraAmenityNote =
      'Firestore allows only one array-contains amenity per query. Amenities after the first are checked on this device, which can remove every indexed result.';

  final String? cityKey;
  final PropertyType? propertyType;
  final int? minPrice;
  final int? maxPrice;
  final String? indexedAmenity;
  final List<String> localAmenities;
  final String? validationError;

  bool get usesLocalAmenityCheck => localAmenities.isNotEmpty;

  factory ListingQueryPlan.from(ListingSearchFilters filters) {
    String? error;
    final minPrice = filters.minPrice;
    final maxPrice = filters.maxPrice;
    if (minPrice != null &&
        (minPrice < 1 || minPrice > ListingLimits.maxPrice)) {
      error = 'Minimum price must be from \$1 to \$100,000,000.';
    } else if (maxPrice != null &&
        (maxPrice < 1 || maxPrice > ListingLimits.maxPrice)) {
      error = 'Maximum price must be from \$1 to \$100,000,000.';
    } else if (minPrice != null && maxPrice != null && minPrice > maxPrice) {
      error = 'Minimum price cannot be higher than maximum price.';
    }

    final amenities = List<String>.from(filters.amenities);
    return ListingQueryPlan(
      cityKey: filters.city.trim().isEmpty ? null : cityKeyOf(filters.city),
      propertyType: filters.propertyType,
      minPrice: minPrice,
      maxPrice: maxPrice,
      indexedAmenity: amenities.isEmpty ? null : amenities.first,
      localAmenities: amenities.length <= 1
          ? const []
          : List<String>.unmodifiable(amenities.sublist(1)),
      validationError: error,
    );
  }

  List<Listing> retainLocalMatches(List<Listing> listings) {
    if (localAmenities.isEmpty) return listings;
    return [
      for (final listing in listings)
        if (localAmenities.every(listing.amenities.contains)) listing,
    ];
  }
}

/// Full buyer-visible match, including amenities Firestore did not index.
bool listingMatchesSearch(Listing listing, ListingSearchFilters filters) {
  if (listing.status != ListingStatus.published) return false;
  final plan = ListingQueryPlan.from(filters);
  if (plan.validationError != null) return false;
  if (plan.cityKey != null && listing.cityKey != plan.cityKey) return false;
  if (plan.propertyType != null && listing.propertyType != plan.propertyType) {
    return false;
  }
  if (plan.minPrice != null && listing.price < plan.minPrice!) return false;
  if (plan.maxPrice != null && listing.price > plan.maxPrice!) return false;
  if (plan.indexedAmenity != null &&
      !listing.amenities.contains(plan.indexedAmenity)) {
    return false;
  }
  return plan.localAmenities.every(listing.amenities.contains);
}

int? parseDollarField(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty || digits != trimmed.replaceAll(',', '').replaceAll(r'$', '')) {
    return null;
  }
  return int.tryParse(digits);
}
