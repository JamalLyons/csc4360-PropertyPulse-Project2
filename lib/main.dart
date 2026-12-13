import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'firebase_options.dart';
import 'services/analytics_service.dart';
import 'services/crash_service.dart';
import 'services/push_service.dart';
import 'services/remote_config_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  AnalyticsService.instance = FirebaseAnalyticsService();
  CrashService.instance = FirebaseCrashService()..installErrorHandlers();
  PushService.instance = FirebasePushService();
  // Not awaited: the app starts on the in-app defaults and picks up fetched
  // values when they arrive. A failed fetch keeps the defaults.
  RemoteConfigService.instance = FirebaseRemoteConfigService();
  unawaited(RemoteConfigService.instance.init());
  runApp(const PropertyPulseApp());
}
