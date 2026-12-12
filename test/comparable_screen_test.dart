import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:property_pulse/models/listing.dart';
import 'package:property_pulse/models/user_profile.dart';
import 'package:property_pulse/ranking/ranking_quality.dart';
import 'package:property_pulse/screens/comparable_properties_screen.dart';
import 'package:property_pulse/screens/listing_detail_screen.dart';
import 'package:property_pulse/services/listing_service.dart';

import 'support/memory_listing_repository.dart';

Future<void> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(800, 6400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: home));
  await tester.pump();
}

void main() {
  testWidgets('the screen shows both orders, the metric, and a live fallback', (
    tester,
  ) async {
    final scenario = fixedRankingScenario();
    await _pump(
      tester,
      ComparablePropertiesScreen(
        subject: scenario.subject,
        candidates: scenario.candidates,
      ),
    );

    expect(find.text('Comparable properties'), findsOneWidget);
    expect(find.text('Piedmont condo'), findsWidgets);
    expect(find.text('Nearby house'), findsWidgets);
    expect(find.textContaining('nDCG@5'), findsOneWidget);
    expect(
      find.textContaining('when every other listing is a price outlier'),
      findsOneWidget,
    );

    final rankedClose = tester
        .getTopLeft(find.byKey(const Key('ranked-eval-close')))
        .dy;
    final rankedHouse = tester
        .getTopLeft(find.byKey(const Key('ranked-eval-nearby-house')))
        .dy;
    expect(rankedClose, lessThan(rankedHouse));
    final baselineHouse = tester
        .getTopLeft(find.byKey(const Key('baseline-eval-nearby-house')))
        .dy;
    final baselineClose = tester
        .getTopLeft(find.byKey(const Key('baseline-eval-close')))
        .dy;
    expect(baselineHouse, lessThan(baselineClose));
    expect(find.byKey(const Key('outlier-eval-cheap-outlier')), findsOneWidget);

    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('outlier-ratio')),
      400,
      scrollable: scrollable,
    );
    tester.widget<Slider>(find.byKey(const Key('outlier-ratio'))).onChanged!(4);
    await tester.pump();
    expect(
      find.textContaining('did not fall back with these inputs'),
      findsOneWidget,
    );

    for (final key in const [
      'weight-price',
      'weight-distance',
      'weight-type',
      'weight-amenities',
      'weight-bedrooms',
      'weight-bathrooms',
      'weight-living-area',
    ]) {
      await tester.scrollUntilVisible(
        find.byKey(Key(key)),
        400,
        scrollable: scrollable,
      );
      tester.widget<Slider>(find.byKey(Key(key))).onChanged!(0);
      await tester.pump();
    }

    expect(find.byKey(const Key('comparable-fallback')), findsOneWidget);
    expect(
      find.textContaining('at least one attribute weight'),
      findsOneWidget,
    );
  });

  testWidgets('a failed listing load is shown instead of a ranking', (
    tester,
  ) async {
    await _pump(
      tester,
      ComparablePropertiesScreen(
        subject: fixedRankingScenario().subject,
        candidateStream: Stream<List<Listing>>.error(Exception('offline')),
      ),
    );

    expect(find.text('Could not load listings.'), findsOneWidget);
    expect(find.byKey(const Key('comparable-ranked')), findsNothing);
  });

  testWidgets('a published listing opens ranking and a draft does not', (
    tester,
  ) async {
    final repository = MemoryListingRepository();
    final published = fixedRankingScenario().subject.copyWith(
      id: 'listing-1',
      sellerId: 'seller-1',
    );
    await repository.upsert(published);
    await repository.upsert(
      published.copyWith(id: 'listing-2', title: 'Second condo'),
    );
    final service = ListingService(
      repository: repository,
      imageUploader: RecordingUploader(),
    );

    await _pump(
      tester,
      ListingDetailScreen(
        listingId: 'listing-1',
        currentUserUid: 'buyer-1',
        role: UserRole.buyer,
        listingService: service,
      ),
    );
    expect(find.text('2 bd · 2 ba · 1100 sqft'), findsOneWidget);
    await tester.tap(find.byKey(const Key('rank-comparables')));
    await tester.pumpAndSettle();
    expect(find.text('Comparable properties'), findsOneWidget);
    expect(find.text('Second condo'), findsWidgets);

    final draft = published.copyWith(
      id: 'draft-1',
      status: ListingStatus.draft,
      title: 'Hidden draft',
    );
    await repository.upsert(draft);
    await _pump(
      tester,
      ListingDetailScreen(
        listingId: 'draft-1',
        currentUserUid: 'seller-1',
        role: UserRole.seller,
        listingService: service,
      ),
    );
    expect(find.byKey(const Key('rank-comparables')), findsNothing);
  });
}
