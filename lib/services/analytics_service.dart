import 'package:firebase_analytics/firebase_analytics.dart';

/// Logs the buyer funnel: search, view, save, request, confirm.
///
/// The base class does nothing, so tests and widgets need no Firebase.
/// `main.dart` sets [instance] to a [FirebaseAnalyticsService].
class AnalyticsService {
  const AnalyticsService();

  static AnalyticsService instance = const AnalyticsService();

  /// Sends one event. Overridden by the Firebase and test versions.
  Future<void> logEvent(String name, Map<String, Object> parameters) async {}

  Future<void> searchPerformed({
    required String city,
    required String propertyType,
    required int amenityCount,
    required bool hasPriceFilter,
  }) =>
      logEvent('search_performed', {
        'city': city,
        'property_type': propertyType,
        'amenity_count': amenityCount,
        'has_price_filter': hasPriceFilter ? 1 : 0,
      });

  Future<void> listingViewed(String listingId, {required String source}) =>
      logEvent('listing_viewed', {'listing_id': listingId, 'source': source});

  Future<void> listingSaved(String listingId) =>
      logEvent('listing_saved', {'listing_id': listingId});

  Future<void> viewingRequested(String listingId) =>
      logEvent('viewing_requested', {'listing_id': listingId});

  Future<void> viewingConfirmed(String listingId) =>
      logEvent('viewing_confirmed', {'listing_id': listingId});
}

/// Sends events to Firebase Analytics. A failed send is ignored so it never
/// breaks the screen that logged it.
class FirebaseAnalyticsService extends AnalyticsService {
  FirebaseAnalyticsService([FirebaseAnalytics? analytics])
      : _analytics = analytics ?? FirebaseAnalytics.instance;

  final FirebaseAnalytics _analytics;

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    try {
      await _analytics.logEvent(name: name, parameters: parameters);
    } catch (_) {
      // Analytics is best effort.
    }
  }
}
