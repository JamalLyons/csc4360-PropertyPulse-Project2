import 'listing.dart';

/// Shown in a comparison cell when a listing has no value for that row.
const String kMissingValue = '—';

/// One row of the comparison table: a label and one cell per listing.
class ComparisonRow {
  const ComparisonRow(this.label, this.values);

  final String label;
  final List<String> values;
}

/// Builds the rows in a fixed order with the same units for every column.
List<ComparisonRow> buildComparisonRows(List<Listing> listings) {
  String orMissing(String? value) =>
      value == null || value.trim().isEmpty ? kMissingValue : value;

  String bedsBaths(Listing listing) {
    if (listing.bedrooms == null && listing.bathrooms == null) {
      return kMissingValue;
    }
    final beds = listing.bedrooms == null
        ? kMissingValue
        : '${listing.bedrooms} bd';
    final baths = listing.bathrooms == null
        ? kMissingValue
        : '${listing.bathrooms} ba';
    return '$beds / $baths';
  }

  return [
    ComparisonRow('Price', [
      for (final l in listings)
        l.price > 0 ? formatListingPrice(l.price) : kMissingValue,
    ]),
    ComparisonRow('Type', [for (final l in listings) l.propertyType.label]),
    ComparisonRow('Location', [for (final l in listings) orMissing(l.city)]),
    ComparisonRow('Bedrooms / bathrooms', [
      for (final l in listings) bedsBaths(l),
    ]),
    ComparisonRow('Size', [
      for (final l in listings)
        l.livingAreaSqft == null ? kMissingValue : '${l.livingAreaSqft} sqft',
    ]),
    ComparisonRow('Amenities', [
      for (final l in listings)
        l.amenities.isEmpty
            ? kMissingValue
            : [for (final a in l.amenities) kListingAmenities[a] ?? a]
                  .join(', '),
    ]),
  ];
}
