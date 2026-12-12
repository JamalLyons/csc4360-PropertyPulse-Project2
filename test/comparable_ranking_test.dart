import 'package:flutter_test/flutter_test.dart';
import 'package:property_pulse/models/listing.dart';
import 'package:property_pulse/ranking/comparable_ranking.dart';
import 'package:property_pulse/ranking/ranking_quality.dart';

Listing _home({
  String id = 'home',
  int price = 400000,
  PropertyType propertyType = PropertyType.condo,
  List<String> amenities = const ['pool', 'gym'],
  ListingStatus status = ListingStatus.published,
  int? bedrooms = 2,
  int? bathrooms = 2,
  int? livingAreaSqft = 1100,
  double? latitude = 33.780,
  double? longitude = -84.380,
  String title = 'Home',
}) {
  return Listing(
    id: id,
    sellerId: 'seller-1',
    title: title,
    description: 'Synthetic home used by the ranking tests.',
    price: price,
    city: 'Atlanta',
    cityKey: cityKeyOf('Atlanta'),
    propertyType: propertyType,
    amenities: amenities,
    status: status,
    imageUrls: const ['https://example.test/a.jpg'],
    bedrooms: bedrooms,
    bathrooms: bathrooms,
    livingAreaSqft: livingAreaSqft,
    latitude: latitude,
    longitude: longitude,
  );
}

void main() {
  group('Listing size and coordinates', () {
    test('round-trips present fields and omits blanks', () {
      final listing = _home(
        bedrooms: 2,
        bathrooms: 1,
        livingAreaSqft: 980,
        latitude: 33.78,
        longitude: -84.38,
      );
      final again = Listing.fromMap(listing.toMap(), id: listing.id);
      expect(again.bedrooms, 2);
      expect(again.bathrooms, 1);
      expect(again.livingAreaSqft, 980);
      expect(again.latitude, closeTo(33.78, 0.0001));
      expect(again.longitude, closeTo(-84.38, 0.0001));

      final blank = _home(
        bedrooms: null,
        bathrooms: null,
        livingAreaSqft: null,
        latitude: null,
        longitude: null,
      );
      expect(blank.toMap().containsKey('bedrooms'), isFalse);
      expect(blank.toMap().containsKey('latitude'), isFalse);
    });

    test('rejects an out-of-range size and a single coordinate', () {
      final errors = ListingValidators.validate(
        _home(bedrooms: 21, latitude: 33.7, longitude: null),
        publishing: true,
      );
      expect(errors, contains('Bedrooms must be a whole number from 0 to 20.'));
      expect(
        errors,
        contains('Enter both latitude and longitude, or leave both blank.'),
      );
      expect(
        ListingValidators.validate(
          _home(bedrooms: 0, livingAreaSqft: ListingLimits.maxLivingAreaSqft),
          publishing: true,
        ),
        isEmpty,
      );
    });
  });

  group('Attribute ranking', () {
    test(
      'a missing bedroom is left out instead of lowering a perfect match',
      () {
        final subject = _home(id: 'subject');
        final result = rankComparables(subject, [
          _home(id: 'complete'),
          _home(id: 'missing', bedrooms: null),
          _home(id: 'different', bedrooms: 6),
        ]);
        final complete = result.ranked.singleWhere(
          (item) => item.listing.id == 'complete',
        );
        final missing = result.ranked.singleWhere(
          (item) => item.listing.id == 'missing',
        );
        final different = result.ranked.singleWhere(
          (item) => item.listing.id == 'different',
        );

        expect(complete.score, closeTo(1, 0.0001));
        expect(missing.score, closeTo(1, 0.0001));
        expect(missing.coverage, lessThan(complete.coverage));
        expect(missing.missingAttributes, contains('bedrooms'));
        expect(different.score, lessThan(0.95));
        expect(result.usedFallback, isFalse);
      },
    );

    test('the fixed set ranks a matching condo above the nearby house', () {
      final scenario = fixedRankingScenario();
      final ranking = rankComparables(scenario.subject, scenario.candidates);

      expect(ranking.ranked.map((item) => item.listing.id).toList(), [
        'eval-close',
        'eval-also-close',
        'eval-right-size-far',
        'eval-missing-size',
        'eval-farther-condo',
        'eval-nearby-house',
      ]);
      expect(ranking.outliers.map((item) => item.listing.id).toList(), [
        'eval-cheap-outlier',
        'eval-far-outlier',
      ]);
      expect(ranking.baseline.first.id, 'eval-nearby-house');
      expect(ranking.ranked.first.listing.id, isNot(ranking.baseline.first.id));
      expect(compareRankingToBaseline(ranking), rankingOrdersDiffer);

      final missing = ranking.ranked.singleWhere(
        (item) => item.listing.id == 'eval-missing-size',
      );
      expect(
        missing.missingAttributes,
        containsAll(['bedrooms', 'bathrooms', 'living area']),
      );
      expect(
        ranking.outliers.first.outlierReasons.join(' '),
        contains('cutoff'),
      );
    });

    test('exactly twice the price and exactly the distance cutoff stay in', () {
      final subject = _home(id: 'subject');
      final atPrice = _home(id: 'at-price', price: 800000);
      final overPrice = _home(id: 'over-price', price: 800001);
      final atLow = _home(id: 'at-low', price: 200000);
      final underLow = _home(id: 'under-low', price: 199999);
      final priceResult = rankComparables(subject, [
        atPrice,
        overPrice,
        atLow,
        underLow,
      ]);
      final rankedIds = priceResult.ranked.map((item) => item.listing.id);
      final outlierIds = priceResult.outliers.map((item) => item.listing.id);
      expect(rankedIds, containsAll(['at-price', 'at-low']));
      expect(outlierIds, containsAll(['over-price', 'under-low']));

      final moved = _home(id: 'moved', latitude: 33.90);
      final kilometers = distanceKm(subject, moved)!;
      final atDistance = rankComparables(subject, [
        moved,
        _home(id: 'other'),
      ], RankingSettings(maxDistanceKm: kilometers));
      expect(
        atDistance.outliers.map((item) => item.listing.id),
        isNot(contains('moved')),
      );
      final pastDistance = rankComparables(subject, [
        moved,
        _home(id: 'other'),
      ], RankingSettings(maxDistanceKm: kilometers - 0.01));
      expect(
        pastDistance.outliers.map((item) => item.listing.id),
        contains('moved'),
      );
    });

    test('the baseline price band is inclusive and skips a home with no coordinates', () {
      final subject = _home(id: 'subject');
      final atBand = _home(id: 'at-band', price: 480000);
      final overBand = _home(id: 'over-band', price: 480001);
      final noCoordinates = _home(
        id: 'no-coordinates',
        latitude: null,
        longitude: null,
      );
      final ranking = rankComparables(subject, [
        atBand,
        overBand,
        noCoordinates,
      ]);
      final baselineIds = ranking.baseline.map((listing) => listing.id);
      expect(baselineIds, contains('at-band'));
      expect(baselineIds, isNot(contains('over-band')));
      expect(baselineIds, isNot(contains('no-coordinates')));
      expect(ranking.baselineMissingCoordinates, 1);
      expect(baselineExplanation(ranking), contains('1 listing'));
      expect(
        ranking.ranked
            .singleWhere((item) => item.listing.id == 'no-coordinates')
            .missingAttributes,
        contains('coordinates'),
      );
    });

    test('drafts are ignored and an unpublished subject falls back', () {
      final subject = _home(id: 'subject');
      final ranking = rankComparables(subject, [
        _home(id: 'draft', status: ListingStatus.draft),
        _home(id: 'kept-a'),
        _home(id: 'kept-b'),
      ]);
      expect(
        ranking.ranked.map((item) => item.listing.id),
        isNot(contains('draft')),
      );
      expect(
        ranking.baseline.map((listing) => listing.id),
        isNot(contains('draft')),
      );

      final unpublished = rankComparables(
        _home(id: 'draft-subject', status: ListingStatus.draft),
        [_home(id: 'other')],
      );
      expect(unpublished.ranked, isEmpty);
      expect(unpublished.fallbackReason, ComparableRanking.unpublishedFallback);
    });

    test('no weights, too few survivors, and a weak top score fall back', () {
      final subject = _home(id: 'subject');
      final zeroWeights = rankComparables(
        subject,
        [_home(id: 'a'), _home(id: 'b')],
        const RankingSettings(
          weights: RankingWeights(
            price: 0,
            distance: 0,
            propertyType: 0,
            amenities: 0,
            bedrooms: 0,
            bathrooms: 0,
            livingArea: 0,
          ),
        ),
      );
      expect(zeroWeights.fallbackReason, ComparableRanking.noWeightFallback);

      final onlyOne = rankComparables(subject, [_home(id: 'only')]);
      expect(onlyOne.fallbackReason, contains('Fewer than 2'));

      final weak = rankComparables(subject, [
        _home(
          id: 'weak-a',
          price: 700000,
          propertyType: PropertyType.land,
          amenities: const ['hardwood'],
          bedrooms: 8,
          bathrooms: 8,
          livingAreaSqft: 20000,
          latitude: 33.96,
        ),
        _home(
          id: 'weak-b',
          price: 720000,
          propertyType: PropertyType.land,
          amenities: const ['hardwood'],
          bedrooms: 8,
          bathrooms: 8,
          livingAreaSqft: 20000,
          latitude: 33.97,
        ),
      ]);
      expect(weak.usedFallback, isTrue);
      expect(weak.fallbackReason, contains('Top score'));
    });

    test('a subject with no coordinates uses a price-only baseline', () {
      final subject = _home(id: 'subject', latitude: null, longitude: null);
      final ranking = rankComparables(subject, [
        _home(id: 'near-price', price: 410000, latitude: null, longitude: null),
        _home(id: 'far-price', price: 900000, latitude: null, longitude: null),
      ]);
      expect(ranking.baselineUsedPriceOnly, isTrue);
      expect(ranking.baseline.map((listing) => listing.id), ['near-price']);
      expect(baselineExplanation(ranking), contains('price only'));
    });
  });

  group('nDCG@5', () {
    test('a perfect order scores 1 and the fixed set does not', () {
      expect(ndcgAt(const [3, 3, 2, 2, 1]), closeTo(1, 1e-9));
      final reversed = ndcgAt(const [0, 0, 0, 3, 3]);
      expect(reversed, lessThan(0.6));

      final report = rankQualityReport();
      expect(report.metricName, 'nDCG@5');
      expect(report.ndcgAt5, greaterThan(0.8));
      expect(report.ndcgAt5, lessThan(1));
      expect(report.ndcgAt5, greaterThan(reversed));
      expect(report.missNote, contains('size is missing'));
      expect(report.failureRanking.usedFallback, isTrue);
      expect(report.failureRanking.ranked, isEmpty);
    });

    test(
      'widening the price cutoff stops the outlier failure from falling back',
      () {
        final loosened = rankQualityReport(
          const RankingSettings(outlierPriceRatio: 4),
        );
        expect(loosened.failureRanking.usedFallback, isFalse);
        expect(loosened.failureRanking.ranked, isNotEmpty);
      },
    );
  });
}
