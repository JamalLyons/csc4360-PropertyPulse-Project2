# PropertyPulse (CSC 4360 Project 2)

**PropertyPulse** is a Flutter + Firebase real estate marketplace app built for CSC 4360 (Undergraduate track).

## Environment & Setup

- **Flutter:** 3.50.0 (channel `stable`)
- **Dart:** 3.14.0
- **App directory:** repository root (`csc4360-PropertyPulse-Project2`)
- **Firebase project:** `property-pulse-csc4360`
  - Android config: `android/app/google-services.json` (`com.example.property_pulse`)
  - iOS config: `ios/Runner/GoogleService-Info.plist` (`com.example.propertyPulse`)
  - FlutterFire options: `lib/firebase_options.dart`
  - Firestore rules & indexes: `firestore.rules`, `firestore.indexes.json`

## Run & Test Commands

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

To deploy Firestore rules:

```bash
firebase deploy --only firestore:rules
```

## Week 1 Foundation Status

- Firebase Core, Firebase Auth (Email/Password, Google Sign-In, Password Reset), and Cloud Firestore configured.
- Firestore schema and draft security rules (`users/{uid}` public profile + `users/{uid}/private/contact` owner-only private contact details, plus draft rules for listings, conversations, and viewings).
- Material 3 theme (`lib/theme/app_theme.dart`) and auth-gated bottom navigation shell (`lib/app.dart`, `lib/screens/main_shell.dart`).
- Authenticated Buyer/Seller profiles (`lib/screens/profile_screen.dart`) with owner-only editing and private contact protection.
