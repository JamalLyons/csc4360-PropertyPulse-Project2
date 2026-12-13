import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:property_pulse/models/user_profile.dart';
import 'package:property_pulse/ranking/ranking_quality.dart';
import 'package:property_pulse/screens/explore_screen.dart';
import 'package:property_pulse/screens/listing_detail_screen.dart';
import 'package:property_pulse/services/listing_service.dart';
import 'package:property_pulse/services/remote_config_service.dart';

import 'support/memory_listing_repository.dart';

void main() {
  late MemoryListingRepository repository;
  late ListingService service;

  setUp(() async {
    RemoteConfigService.instance = RemoteConfigService();
    repository = MemoryListingRepository();
    service = ListingService(
      repository: repository,
      imageUploader: RecordingUploader(),
    );
    await repository.upsert(
      fixedRankingScenario().subject.copyWith(
        id: 'listing-1',
        sellerId: 'seller-1',
      ),
    );
  });

  tearDown(() => RemoteConfigService.instance = RemoteConfigService());

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: home));
    await tester.pump();
  }

  testWidgets('show_comparable_ranking hides and shows the entry live', (
    tester,
  ) async {
    await pump(
      tester,
      ListingDetailScreen(
        listingId: 'listing-1',
        currentUserUid: 'buyer-1',
        role: UserRole.buyer,
        listingService: service,
      ),
    );
    final entry = find.byKey(const Key('rank-comparables'));
    expect(entry, findsOneWidget);

    final flags = RemoteConfigService.instance.flags;
    flags.value = const AppFlags(showComparableRanking: false);
    await tester.pump();
    expect(entry, findsNothing);

    flags.value = const AppFlags();
    await tester.pump();
    expect(entry, findsOneWidget);
  });

  testWidgets('seasonal_banner_text shows a banner on Explore when set', (
    tester,
  ) async {
    await pump(
      tester,
      ExploreScreen(
        currentUserUid: 'buyer-1',
        role: UserRole.buyer,
        listingService: service,
      ),
    );
    final banner = find.byKey(const Key('seasonal-banner'));
    expect(banner, findsNothing);

    RemoteConfigService.instance.flags.value = const AppFlags(
      seasonalBannerText: 'Spring open houses this weekend',
    );
    await tester.pump();
    expect(banner, findsOneWidget);
    expect(find.text('Spring open houses this weekend'), findsOneWidget);
  });
}
