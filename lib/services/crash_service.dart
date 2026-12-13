import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

/// Crash reporting. The base class does nothing, so tests need no Firebase.
/// `main.dart` sets [instance] to a [FirebaseCrashService].
class CrashService {
  const CrashService();

  static CrashService instance = const CrashService();

  /// Sends Flutter framework errors and uncaught async errors to the reporter.
  void installErrorHandlers() {}

  /// Force-closes the app so a crash report shows up in the console.
  void testCrash() {}
}

class FirebaseCrashService extends CrashService {
  FirebaseCrashService([FirebaseCrashlytics? crashlytics])
      : _crashlytics = crashlytics ?? FirebaseCrashlytics.instance;

  final FirebaseCrashlytics _crashlytics;

  @override
  void installErrorHandlers() {
    FlutterError.onError = _crashlytics.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (error, stack) {
      _crashlytics.recordError(error, stack, fatal: true);
      return true;
    };
  }

  @override
  void testCrash() => _crashlytics.crash();
}
