import 'dart:math';

import '../models/listing.dart';
import 'comparable_ranking.dart';

/// Normalized discounted cumulative gain. Rank 1 is undiscounted.
///
/// [gradedInRankOrder] uses the fixed gold grades, highest first in a perfect
/// list. Outliers belong at the end so a high rank for a grade of 0 is penalized.
double ndcgAt(List<int> gradedInRankOrder, {int k = 5}) {
  if (gradedInRankOrder.isEmpty || k <= 0) return 0;
  double dcg(List<int> grades) {
    var sum = 0.0;
    final limit = min(k, grades.length);
    for (var i = 0; i < limit; i++) {
      sum += grades[i] / (log(i + 2) / ln2);
    }
    return sum;
  }

  final ideal = [...gradedInRankOrder]..sort((a, b) => b.compareTo(a));
  final idealDcg = dcg(ideal);
  if (idealDcg == 0) return 0;
  return dcg(gradedInRankOrder) / idealDcg;
}

class FixedRankingScenario {
  const FixedRankingScenario({
    required this.name,
    required this.subject,
    required this.candidates,
    required this.relevance,
  });

  final String name;
  final Listing subject;
  final List<Listing> candidates;

  /// Listing id to a gold grade from 0 to 3. Assigned from the scenario, not from the score.
  final Map<String, int> relevance;
}

class RankQualityReport {
  const RankQualityReport({
    required this.metricName,
    required this.ndcgAt5,
    required this.scenarioRanking,
    required this.failureRanking,
    required this.missNote,
  });

  static const metricNameValue = 'nDCG@5';

  final String metricName;
  final double ndcgAt5;
  final ComparableRanking scenarioRanking;
  final ComparableRanking failureRanking;
  final String missNote;
}

/// Eight synthetic Atlanta listings plus a subject. Grades are fixed.
FixedRankingScenario fixedRankingScenario() {
  final subject = _synthetic(
    id: 'eval-subject',
    title: 'Subject condo',
    price: 400000,
    latitude: 33.780,
  );
  return FixedRankingScenario(
    name: 'synthetic-atlanta',
    subject: subject,
    relevance: const {
      'eval-close': 3,
      'eval-also-close': 3,
      'eval-missing-size': 2,
      'eval-farther-condo': 2,
      'eval-nearby-house': 1,
      'eval-right-size-far': 1,
      'eval-cheap-outlier': 0,
      'eval-far-outlier': 0,
    },
    candidates: [
      _synthetic(
        id: 'eval-close',
        title: 'Piedmont condo',
        price: 410000,
        latitude: 33.789,
        livingAreaSqft: 1120,
      ),
      _synthetic(
        id: 'eval-also-close',
        title: 'North Avenue condo',
        price: 390000,
        latitude: 33.798,
        livingAreaSqft: 1050,
      ),
      _synthetic(
        id: 'eval-missing-size',
        title: 'Unmeasured condo',
        price: 450000,
        latitude: 33.810,
        bedrooms: null,
        bathrooms: null,
        livingAreaSqft: null,
      ),
      _synthetic(
        id: 'eval-farther-condo',
        title: 'Decatur condo',
        price: 460000,
        latitude: 33.825,
        bedrooms: 3,
        livingAreaSqft: 1400,
        amenities: const ['gym'],
      ),
      _synthetic(
        id: 'eval-nearby-house',
        title: 'Nearby house',
        price: 420000,
        latitude: 33.786,
        propertyType: PropertyType.house,
        bedrooms: 3,
        livingAreaSqft: 1800,
        amenities: const ['pool'],
      ),
      _synthetic(
        id: 'eval-right-size-far',
        title: 'Exact match, farther out',
        price: 400000,
        latitude: 33.852,
      ),
      _synthetic(
        id: 'eval-cheap-outlier',
        title: 'Implausibly cheap condo',
        price: 120000,
        latitude: 33.789,
      ),
      _synthetic(
        id: 'eval-far-outlier',
        title: 'Same price, 40 km away',
        price: 400000,
        latitude: 34.140,
        amenities: const ['pool'],
      ),
    ],
  );
}

/// Every other listing is several times the subject price, so the default cutoff excludes all of them.
FixedRankingScenario priceOutlierFailureScenario() {
  final subject = _synthetic(
    id: 'fail-subject',
    title: 'Failure subject',
    price: 400000,
    latitude: 33.780,
  );
  return FixedRankingScenario(
    name: 'all-price-outliers',
    subject: subject,
    relevance: const {},
    candidates: [
      _synthetic(
        id: 'fail-low',
        title: 'Far below the price',
        price: 100000,
        latitude: 33.780,
      ),
      _synthetic(
        id: 'fail-high',
        title: 'Far above the price',
        price: 1600000,
        latitude: 33.780,
      ),
      _synthetic(
        id: 'fail-lower',
        title: 'Even further below',
        price: 50000,
        latitude: 33.780,
      ),
    ],
  );
}

RankQualityReport rankQualityReport([
  RankingSettings settings = const RankingSettings(),
]) {
  final scenario = fixedRankingScenario();
  final ranking = rankComparables(
    scenario.subject,
    scenario.candidates,
    settings,
  );
  final failure = priceOutlierFailureScenario();
  final failureRanking = rankComparables(
    failure.subject,
    failure.candidates,
    settings,
  );
  return RankQualityReport(
    metricName: RankQualityReport.metricNameValue,
    ndcgAt5: ndcgAt(_gradesInRankOrder(ranking, scenario.relevance)),
    scenarioRanking: ranking,
    failureRanking: failureRanking,
    missNote: _missNote(ranking),
  );
}

List<int> _gradesInRankOrder(
  ComparableRanking ranking,
  Map<String, int> relevance,
) {
  final seen = <String>{};
  final grades = <int>[];
  for (final item in [...ranking.ranked, ...ranking.outliers]) {
    final grade = relevance[item.listing.id];
    if (grade == null || !seen.add(item.listing.id)) continue;
    grades.add(grade);
  }
  for (final entry in relevance.entries) {
    if (seen.add(entry.key)) grades.add(entry.value);
  }
  return grades;
}

String _missNote(ComparableRanking ranking) {
  final ids = [for (final item in ranking.ranked) item.listing.id];
  final far = ids.indexOf('eval-right-size-far');
  final missing = ids.indexOf('eval-missing-size');
  if (far >= 0 && missing >= 0 && far < missing) {
    return 'Miss: the full match about 8 km away ranks above a nearer home whose size is missing.';
  }
  if (far >= 0 && missing >= 0 && missing < far) {
    return 'On these weights the nearer home with missing size ranks above the farther exact match.';
  }
  return 'The fixed set did not rank both the far exact match and the home with missing size.';
}

Listing _synthetic({
  required String id,
  required String title,
  required int price,
  required double latitude,
  PropertyType propertyType = PropertyType.condo,
  int? bedrooms = 2,
  int? bathrooms = 2,
  int? livingAreaSqft = 1100,
  List<String> amenities = const ['pool', 'gym'],
}) {
  return Listing(
    id: id,
    sellerId: 'synthetic-seller',
    title: title,
    description: 'Synthetic listing used only to measure rank quality.',
    price: price,
    city: 'Atlanta',
    cityKey: cityKeyOf('Atlanta'),
    propertyType: propertyType,
    amenities: amenities,
    status: ListingStatus.published,
    imageUrls: const ['https://example.test/synthetic.jpg'],
    bedrooms: bedrooms,
    bathrooms: bathrooms,
    livingAreaSqft: livingAreaSqft,
    latitude: latitude,
    longitude: -84.380,
  );
}
