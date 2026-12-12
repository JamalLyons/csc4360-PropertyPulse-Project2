import 'dart:math';

import '../models/listing.dart';

/// Relative weights for the attribute score. Zero drops that attribute.
class RankingWeights {
  const RankingWeights({
    this.price = 30,
    this.distance = 20,
    this.propertyType = 15,
    this.amenities = 15,
    this.bedrooms = 8,
    this.bathrooms = 5,
    this.livingArea = 7,
  });

  final int price;
  final int distance;
  final int propertyType;
  final int amenities;
  final int bedrooms;
  final int bathrooms;
  final int livingArea;

  int get total =>
      price +
      distance +
      propertyType +
      amenities +
      bedrooms +
      bathrooms +
      livingArea;

  RankingWeights copyWith({
    int? price,
    int? distance,
    int? propertyType,
    int? amenities,
    int? bedrooms,
    int? bathrooms,
    int? livingArea,
  }) {
    return RankingWeights(
      price: price ?? this.price,
      distance: distance ?? this.distance,
      propertyType: propertyType ?? this.propertyType,
      amenities: amenities ?? this.amenities,
      bedrooms: bedrooms ?? this.bedrooms,
      bathrooms: bathrooms ?? this.bathrooms,
      livingArea: livingArea ?? this.livingArea,
    );
  }
}

/// Cutoffs the comparison screen can change while the buyer is looking.
class RankingSettings {
  const RankingSettings({
    this.weights = const RankingWeights(),
    this.outlierPriceRatio = 2,
    this.maxDistanceKm = 25,
    this.baselinePriceBand = 0.20,
    this.baselineMaxDistanceKm = 10,
    this.minTrustedScore = 0.45,
    this.minRanked = 2,
  });

  final RankingWeights weights;

  /// A candidate is a price outlier past this multiple of the subject, either way.
  final double outlierPriceRatio;

  /// Distance similarity reaches 0 at this many kilometers. Farther is an outlier.
  final double maxDistanceKm;

  /// Baseline keeps a relative price gap at or inside this fraction.
  final double baselinePriceBand;

  /// Baseline distance cutoff. Shorter than [maxDistanceKm] on purpose.
  final double baselineMaxDistanceKm;

  /// Top score below this means the ranking is not trusted.
  final double minTrustedScore;

  /// Fewer survivors than this, after outlier removal, is not trusted.
  final int minRanked;

  RankingSettings copyWith({
    RankingWeights? weights,
    double? outlierPriceRatio,
    double? maxDistanceKm,
    double? baselinePriceBand,
    double? baselineMaxDistanceKm,
    double? minTrustedScore,
    int? minRanked,
  }) {
    return RankingSettings(
      weights: weights ?? this.weights,
      outlierPriceRatio: outlierPriceRatio ?? this.outlierPriceRatio,
      maxDistanceKm: maxDistanceKm ?? this.maxDistanceKm,
      baselinePriceBand: baselinePriceBand ?? this.baselinePriceBand,
      baselineMaxDistanceKm:
          baselineMaxDistanceKm ?? this.baselineMaxDistanceKm,
      minTrustedScore: minTrustedScore ?? this.minTrustedScore,
      minRanked: minRanked ?? this.minRanked,
    );
  }
}

/// One other listing after scoring.
class ScoredListing {
  const ScoredListing({
    required this.listing,
    required this.score,
    required this.coverage,
    required this.reasons,
    required this.missingAttributes,
    required this.outlierReasons,
  });

  final Listing listing;

  /// Weighted similarity of the attributes that were present. 0 to 1.
  final double score;

  /// Share of the active weight those present attributes accounted for.
  final double coverage;
  final List<String> reasons;
  final List<String> missingAttributes;
  final List<String> outlierReasons;

  bool get isOutlier => outlierReasons.isNotEmpty;
}

/// Attribute ranking beside the price/distance baseline.
class ComparableRanking {
  const ComparableRanking({
    required this.subject,
    required this.ranked,
    required this.outliers,
    required this.baseline,
    required this.baselineMissingCoordinates,
    required this.baselineUsedPriceOnly,
    required this.fallbackReason,
  });

  static const unpublishedFallback =
      'Only a published listing can be ranked. Showing the price and distance filter instead.';
  static const noWeightFallback =
      'Set at least one attribute weight above zero. Showing the price and distance filter instead.';

  final Listing subject;
  final List<ScoredListing> ranked;
  final List<ScoredListing> outliers;
  final List<Listing> baseline;
  final int baselineMissingCoordinates;
  final bool baselineUsedPriceOnly;
  final String? fallbackReason;

  bool get usedFallback => fallbackReason != null;

  /// Average attribute coverage of the top ranked rows.
  double get confidence {
    if (ranked.isEmpty) return 0;
    final top = ranked.take(5);
    final total = top.fold<double>(0, (sum, item) => sum + item.coverage);
    return total / top.length;
  }
}

const rankingOrdersMatch = 'Both methods put these listings in the same order.';
const rankingOrdersDiffer =
    'These orders differ. The price and distance filter ignores property type, size, and amenities, and it uses a shorter distance cutoff.';

String compareRankingToBaseline(ComparableRanking ranking) {
  final ranked = [for (final item in ranking.ranked) item.listing.id];
  final baseline = [for (final item in ranking.baseline) item.id];
  if (ranked.isEmpty && baseline.isEmpty) {
    return 'Neither list has a listing to show.';
  }
  if (ranked.length == baseline.length) {
    var same = true;
    for (var i = 0; i < ranked.length; i++) {
      if (ranked[i] != baseline[i]) {
        same = false;
        break;
      }
    }
    if (same) return rankingOrdersMatch;
  }
  return rankingOrdersDiffer;
}

String baselineExplanation(ComparableRanking ranking) {
  if (ranking.baselineUsedPriceOnly) {
    return 'This listing has no coordinates, so the baseline used price only and could not apply a distance cutoff.';
  }
  final missing = ranking.baselineMissingCoordinates;
  if (missing == 1) {
    return '1 listing in the price band was left out because it has no coordinates.';
  }
  if (missing > 1) {
    return '$missing listings in the price band were left out because they have no coordinates.';
  }
  return 'Keeps published listings within the price band and the distance cutoff, then sorts by distance.';
}

double? distanceKm(Listing a, Listing b) {
  final lat1 = a.latitude;
  final lon1 = a.longitude;
  final lat2 = b.latitude;
  final lon2 = b.longitude;
  if (lat1 == null || lon1 == null || lat2 == null || lon2 == null) {
    return null;
  }
  return haversineKm(lat1, lon1, lat2, lon2);
}

double haversineKm(double lat1, double lon1, double lat2, double lon2) {
  const earthKm = 6371.0;
  double rad(double degrees) => degrees * pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLon = rad(lon2 - lon1);
  final h =
      sin(dLat / 2) * sin(dLat / 2) +
      cos(rad(lat1)) * cos(rad(lat2)) * sin(dLon / 2) * sin(dLon / 2);
  return earthKm * 2 * atan2(sqrt(h), sqrt(1 - h));
}

/// Rank [candidates] against [subject]. Drafts and the subject itself are skipped.
ComparableRanking rankComparables(
  Listing subject,
  List<Listing> candidates, [
  RankingSettings settings = const RankingSettings(),
]) {
  final subjectHasCoordinates =
      subject.latitude != null && subject.longitude != null;
  if (subject.status != ListingStatus.published) {
    return ComparableRanking(
      subject: subject,
      ranked: const [],
      outliers: const [],
      baseline: const [],
      baselineMissingCoordinates: 0,
      baselineUsedPriceOnly: !subjectHasCoordinates,
      fallbackReason: ComparableRanking.unpublishedFallback,
    );
  }

  final others = [
    for (final candidate in candidates)
      if (candidate.id != subject.id &&
          candidate.status == ListingStatus.published)
        candidate,
  ];

  final scored = [
    for (final candidate in others) _score(subject, candidate, settings),
  ];
  final ranked =
      [
        for (final item in scored)
          if (!item.isOutlier) item,
      ]..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        if (byScore != 0) return byScore;
        return a.listing.id.compareTo(b.listing.id);
      });
  final outliers = [
    for (final item in scored)
      if (item.isOutlier) item,
  ]..sort((a, b) => a.listing.id.compareTo(b.listing.id));

  final baseline = _baseline(subject, others, settings);

  return ComparableRanking(
    subject: subject,
    ranked: List.unmodifiable(ranked),
    outliers: List.unmodifiable(outliers),
    baseline: baseline.listings,
    baselineMissingCoordinates: baseline.missingCoordinates,
    baselineUsedPriceOnly: !subjectHasCoordinates,
    fallbackReason: _fallbackReason(settings, ranked),
  );
}

String? _fallbackReason(RankingSettings settings, List<ScoredListing> ranked) {
  if (settings.weights.total <= 0) return ComparableRanking.noWeightFallback;
  if (ranked.length < settings.minRanked) {
    return 'Fewer than ${settings.minRanked} listings remain after outlier removal. Showing the price and distance filter instead.';
  }
  final top = ranked.first.score;
  if (top < settings.minTrustedScore) {
    return 'Top score ${top.toStringAsFixed(2)} is below ${settings.minTrustedScore.toStringAsFixed(2)}. Showing the price and distance filter instead.';
  }
  return null;
}

class _Baseline {
  const _Baseline(this.listings, this.missingCoordinates);
  final List<Listing> listings;
  final int missingCoordinates;
}

_Baseline _baseline(
  Listing subject,
  List<Listing> others,
  RankingSettings settings,
) {
  final subjectHasCoordinates =
      subject.latitude != null && subject.longitude != null;
  final kept = <Listing>[];
  var missingCoordinates = 0;
  for (final candidate in others) {
    if (subject.price <= 0) continue;
    final relative = (candidate.price - subject.price).abs() / subject.price;
    if (relative > settings.baselinePriceBand) continue;
    if (!subjectHasCoordinates) {
      kept.add(candidate);
      continue;
    }
    final kilometers = distanceKm(subject, candidate);
    if (kilometers == null) {
      missingCoordinates++;
      continue;
    }
    if (kilometers > settings.baselineMaxDistanceKm) continue;
    kept.add(candidate);
  }
  kept.sort((a, b) {
    final aKm = distanceKm(subject, a);
    final bKm = distanceKm(subject, b);
    if (aKm != null && bKm != null) {
      final byDistance = aKm.compareTo(bKm);
      if (byDistance != 0) return byDistance;
    }
    final byPrice = a.price.compareTo(b.price);
    if (byPrice != 0) return byPrice;
    return a.id.compareTo(b.id);
  });
  return _Baseline(List.unmodifiable(kept), missingCoordinates);
}

ScoredListing _score(
  Listing subject,
  Listing candidate,
  RankingSettings settings,
) {
  final weights = settings.weights;
  final outlierReasons = <String>[];
  if (settings.outlierPriceRatio > 1 &&
      _isPriceOutlier(
        subject.price,
        candidate.price,
        settings.outlierPriceRatio,
      )) {
    outlierReasons.add(
      'Price is ${_priceMultiple(subject.price, candidate.price)} the subject, past the ${settings.outlierPriceRatio.toStringAsFixed(1)}× cutoff.',
    );
  }
  final kilometers = distanceKm(subject, candidate);
  if (kilometers != null && kilometers > settings.maxDistanceKm) {
    outlierReasons.add(
      '${_formatKm(kilometers)} km is beyond the ${settings.maxDistanceKm.toStringAsFixed(0)} km cutoff.',
    );
  }

  final features = <_Feature>[
    _priceFeature(subject, candidate, weights.price),
    _distanceFeature(kilometers, settings, weights.distance),
    _typeFeature(subject, candidate, weights.propertyType),
    _amenityFeature(subject, candidate, weights.amenities),
    _countFeature(
      label: 'bedrooms',
      subjectValue: subject.bedrooms,
      candidateValue: candidate.bedrooms,
      scale: 4,
      weight: weights.bedrooms,
      noun: 'bedroom',
    ),
    _countFeature(
      label: 'bathrooms',
      subjectValue: subject.bathrooms,
      candidateValue: candidate.bathrooms,
      scale: 3,
      weight: weights.bathrooms,
      noun: 'bathroom',
    ),
    _areaFeature(subject, candidate, weights.livingArea),
  ];

  var active = 0;
  var observed = 0;
  var weighted = 0.0;
  final reasons = <String>[];
  final missing = <String>[];
  for (final feature in features) {
    if (feature.weight <= 0) continue;
    active += feature.weight;
    final similarity = feature.similarity;
    if (similarity == null) {
      missing.add(feature.missingLabel);
      continue;
    }
    observed += feature.weight;
    weighted += feature.weight * similarity;
    final reason = feature.reason;
    if (reason != null) reasons.add(reason);
  }

  final coverage = active == 0 ? 0.0 : observed / active;
  final score = observed == 0 ? 0.0 : weighted / observed;
  return ScoredListing(
    listing: candidate,
    score: score,
    coverage: coverage,
    reasons: List.unmodifiable(reasons),
    missingAttributes: List.unmodifiable(missing),
    outlierReasons: List.unmodifiable(outlierReasons),
  );
}

class _Feature {
  const _Feature({
    required this.weight,
    required this.missingLabel,
    required this.similarity,
    required this.reason,
  });

  final int weight;
  final String missingLabel;
  final double? similarity;
  final String? reason;
}

bool _isPriceOutlier(int subjectPrice, int candidatePrice, double ratio) {
  if (subjectPrice <= 0 || candidatePrice <= 0) return true;
  if (candidatePrice > subjectPrice * ratio) return true;
  if (subjectPrice > candidatePrice * ratio) return true;
  return false;
}

String _priceMultiple(int subjectPrice, int candidatePrice) {
  if (subjectPrice <= 0 || candidatePrice <= 0) return 'an unknown multiple of';
  final ratio = candidatePrice > subjectPrice
      ? candidatePrice / subjectPrice
      : subjectPrice / candidatePrice;
  return '${ratio.toStringAsFixed(1)}×';
}

String _formatKm(double kilometers) => kilometers < 10
    ? kilometers.toStringAsFixed(1)
    : kilometers.toStringAsFixed(0);

_Feature _priceFeature(Listing subject, Listing candidate, int weight) {
  if (subject.price <= 0) {
    return _Feature(
      weight: weight,
      missingLabel: 'price',
      similarity: null,
      reason: null,
    );
  }
  final gap = (candidate.price - subject.price).abs() / subject.price;
  final similarity = (1 - gap).clamp(0.0, 1.0);
  final percent = (gap * 100).round();
  final reason = percent == 0
      ? 'Same price'
      : candidate.price > subject.price
      ? 'Price is $percent% higher'
      : 'Price is $percent% lower';
  return _Feature(
    weight: weight,
    missingLabel: 'price',
    similarity: similarity,
    reason: reason,
  );
}

_Feature _distanceFeature(
  double? kilometers,
  RankingSettings settings,
  int weight,
) {
  if (kilometers == null || settings.maxDistanceKm <= 0) {
    return _Feature(
      weight: weight,
      missingLabel: 'coordinates',
      similarity: null,
      reason: null,
    );
  }
  final similarity = (1 - kilometers / settings.maxDistanceKm).clamp(0.0, 1.0);
  return _Feature(
    weight: weight,
    missingLabel: 'coordinates',
    similarity: similarity,
    reason: '${_formatKm(kilometers)} km away',
  );
}

_Feature _typeFeature(Listing subject, Listing candidate, int weight) {
  final same = subject.propertyType == candidate.propertyType;
  return _Feature(
    weight: weight,
    missingLabel: 'property type',
    similarity: same ? 1 : 0,
    reason: same
        ? 'Same ${subject.propertyType.label.toLowerCase()}'
        : '${candidate.propertyType.label}, not ${subject.propertyType.label.toLowerCase()}',
  );
}

_Feature _amenityFeature(Listing subject, Listing candidate, int weight) {
  final left = subject.amenities.toSet();
  final right = candidate.amenities.toSet();
  if (left.isEmpty && right.isEmpty) {
    return _Feature(
      weight: weight,
      missingLabel: 'amenities',
      similarity: null,
      reason: null,
    );
  }
  final shared = left.intersection(right);
  final union = left.union(right).length;
  final similarity = union == 0 ? null : shared.length / union;
  final reason = shared.isEmpty
      ? 'No shared amenities'
      : 'Shares ${shared.map((id) => kListingAmenities[id] ?? id).join(', ')}';
  return _Feature(
    weight: weight,
    missingLabel: 'amenities',
    similarity: similarity,
    reason: reason,
  );
}

_Feature _countFeature({
  required String label,
  required int? subjectValue,
  required int? candidateValue,
  required int scale,
  required int weight,
  required String noun,
}) {
  if (subjectValue == null || candidateValue == null || scale <= 0) {
    return _Feature(
      weight: weight,
      missingLabel: label,
      similarity: null,
      reason: null,
    );
  }
  final difference = (subjectValue - candidateValue).abs();
  final similarity = (1 - difference / scale).clamp(0.0, 1.0);
  final reason = difference == 0
      ? 'Same ${noun}s'
      : '$difference $noun${difference == 1 ? '' : 's'} apart';
  return _Feature(
    weight: weight,
    missingLabel: label,
    similarity: similarity,
    reason: reason,
  );
}

_Feature _areaFeature(Listing subject, Listing candidate, int weight) {
  final subjectArea = subject.livingAreaSqft;
  final candidateArea = candidate.livingAreaSqft;
  if (subjectArea == null || candidateArea == null || subjectArea <= 0) {
    return _Feature(
      weight: weight,
      missingLabel: 'living area',
      similarity: null,
      reason: null,
    );
  }
  final gap = (candidateArea - subjectArea).abs() / subjectArea;
  final similarity = (1 - gap).clamp(0.0, 1.0);
  final percent = (gap * 100).round();
  return _Feature(
    weight: weight,
    missingLabel: 'living area',
    similarity: similarity,
    reason: percent == 0
        ? 'Same living area'
        : 'Living area differs by $percent%',
  );
}
