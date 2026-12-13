import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

/// Values the console can change without a new build.
@immutable
class AppFlags {
  const AppFlags({
    this.showComparableRanking = true,
    this.seasonalBannerText = '',
    this.showCrashTest = false,
  });

  /// Shows the "Rank comparable properties" button on listing detail.
  final bool showComparableRanking;

  /// Banner on Explore. Empty hides it.
  final String seasonalBannerText;

  /// Shows "Send test crash" on the profile in release builds, so the demo
  /// can show a deobfuscated Crashlytics report. Debug builds always show it.
  final bool showCrashTest;
}

/// Remote Config flags. The base class only holds the in-app defaults, so
/// tests need no Firebase. `main.dart` sets [instance] to a
/// [FirebaseRemoteConfigService].
class RemoteConfigService {
  RemoteConfigService([AppFlags initial = const AppFlags()])
      : flags = ValueNotifier(initial);

  static RemoteConfigService instance = RemoteConfigService();

  /// Screens rebuild when this changes.
  final ValueNotifier<AppFlags> flags;

  /// Fetches the latest values. Never throws; on failure the defaults stay.
  Future<void> init() async {}
}

class FirebaseRemoteConfigService extends RemoteConfigService {
  FirebaseRemoteConfigService([FirebaseRemoteConfig? remoteConfig])
      : _rc = remoteConfig ?? FirebaseRemoteConfig.instance;

  static const showComparableRankingKey = 'show_comparable_ranking';
  static const seasonalBannerTextKey = 'seasonal_banner_text';
  static const showCrashTestKey = 'show_crash_test';

  final FirebaseRemoteConfig _rc;

  @override
  Future<void> init() async {
    try {
      await _rc.setDefaults(const {
        showComparableRankingKey: true,
        seasonalBannerTextKey: '',
        showCrashTestKey: false,
      });
      // A 1-minute interval lets a console change show up during a demo.
      await _rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 10),
          minimumFetchInterval: const Duration(minutes: 1),
        ),
      );
      await _rc.fetchAndActivate();
    } catch (error) {
      debugPrint('Remote Config fetch failed, using defaults: $error');
    }
    _publish();

    // Real-time updates: apply a published change without a restart.
    _rc.onConfigUpdated.listen(
      (_) async {
        try {
          await _rc.activate();
          _publish();
        } catch (error) {
          debugPrint('Remote Config activate failed: $error');
        }
      },
      onError: (Object error) =>
          debugPrint('Remote Config listener failed: $error'),
    );
  }

  void _publish() {
    // `valueStatic` means neither a fetched value nor our default was set
    // (for example setDefaults failed), so keep the in-app default.
    const fallback = AppFlags();
    final show = _rc.getValue(showComparableRankingKey);
    final banner = _rc.getValue(seasonalBannerTextKey);
    final crashTest = _rc.getValue(showCrashTestKey);
    flags.value = AppFlags(
      showComparableRanking: show.source == ValueSource.valueStatic
          ? fallback.showComparableRanking
          : show.asBool(),
      seasonalBannerText: banner.source == ValueSource.valueStatic
          ? fallback.seasonalBannerText
          : banner.asString().trim(),
      showCrashTest: crashTest.source == ValueSource.valueStatic
          ? fallback.showCrashTest
          : crashTest.asBool(),
    );
  }
}
