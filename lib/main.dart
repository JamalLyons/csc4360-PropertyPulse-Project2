import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'firebase_options.dart';
import 'services/analytics_service.dart';
import 'services/crash_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  AnalyticsService.instance = FirebaseAnalyticsService();
  CrashService.instance = FirebaseCrashService()..installErrorHandlers();
  runApp(const PropertyPulseApp());
}
