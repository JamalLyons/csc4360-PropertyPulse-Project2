import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/auth_screen.dart';
import 'screens/listing_form_screen.dart';
import 'screens/main_shell.dart';
import 'services/auth_service.dart';
import 'services/listing_service.dart';
import 'services/messaging_service.dart';
import 'services/profile_service.dart';
import 'services/saved_service.dart';
import 'services/viewing_service.dart';
import 'theme/app_theme.dart';

/// Root widget for PropertyPulse.
class PropertyPulseApp extends StatelessWidget {
  const PropertyPulseApp({
    super.key,
    this.authService,
    this.profileService,
    this.listingService,
    this.viewingService,
    this.savedService,
    this.messagingService,
    this.pickListingImage,
  });

  final AuthService? authService;
  final ProfileService? profileService;
  final ListingService? listingService;
  final ViewingService? viewingService;
  final SavedService? savedService;
  final MessagingService? messagingService;
  final PickListingImage? pickListingImage;

  @override
  Widget build(BuildContext context) {
    final resolvedProfileService = profileService ?? ProfileService();
    final resolvedAuthService =
        authService ?? AuthService(profileService: resolvedProfileService);

    return MaterialApp(
      title: 'PropertyPulse',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      home: AuthGate(
        authService: resolvedAuthService,
        profileService: resolvedProfileService,
        listingService: listingService,
        viewingService: viewingService,
        savedService: savedService,
        messagingService: messagingService,
        pickListingImage: pickListingImage,
      ),
    );
  }
}

/// Routes between [AuthScreen] and [MainShell] based on Firebase auth state.
class AuthGate extends StatelessWidget {
  const AuthGate({
    super.key,
    required this.authService,
    required this.profileService,
    this.listingService,
    this.viewingService,
    this.savedService,
    this.messagingService,
    this.pickListingImage,
  });

  final AuthService authService;
  final ProfileService profileService;
  final ListingService? listingService;
  final ViewingService? viewingService;
  final SavedService? savedService;
  final MessagingService? messagingService;
  final PickListingImage? pickListingImage;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: authService.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final user = snapshot.data;
        if (user == null) {
          return AuthScreen(authService: authService);
        }

        return MainShell(
          currentUserUid: user.uid,
          authService: authService,
          profileService: profileService,
          listingService: listingService ?? ListingService(),
          viewingService: viewingService ?? ViewingService(),
          savedService: savedService ?? SavedService(),
          messagingService: messagingService ?? MessagingService(),
          pickListingImage: pickListingImage,
        );
      },
    );
  }
}
