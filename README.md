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
  - Storage rules: `storage.rules`

## Run & Test Commands

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

To deploy Firestore rules, composite indexes, and Storage rules:

```bash
firebase deploy --only firestore:rules,firestore:indexes,storage
```

## Week 1 Foundation Status

- Firebase Core, Firebase Auth (Email/Password, Google Sign-In, Password Reset), and Cloud Firestore configured.
- Firestore schema and draft security rules (`users/{uid}` public profile + `users/{uid}/private/contact` owner-only private contact details, plus draft rules for listings, conversations, and viewings).
- Material 3 theme (`lib/theme/app_theme.dart`) and auth-gated bottom navigation shell (`lib/app.dart`, `lib/screens/main_shell.dart`).
- Authenticated Buyer/Seller profiles (`lib/screens/profile_screen.dart`) with owner-only editing and private contact protection.

## Week 2 Listings and Search

- Sellers create, edit, publish, and archive listings (`lib/screens/listing_form_screen.dart`, `lib/services/listing_service.dart`). Buyers cannot create listings, and another seller cannot change one they do not own. Firestore rules require the seller role plus `sellerId == auth.uid`.
- Photos upload to Cloud Storage at `listings/{sellerId}/{listingId}/…` with a progress bar. Each image is capped at 5 MB, and a listing holds at most 6. Search cards load only the first photo. The form has a **Force the next upload to fail** switch for the upload-failure demo; the listing is not saved when that upload is rejected.
- Explore search combines city, inclusive min/max price, property type, and amenities. Firestore ranges only on price and `array-contains` only the first amenity. Further amenities are checked on the device, and the screen says so. A search with no matches explains that the price bounds are inclusive and suggests widening the filters.
- Price must be from $1 to $100,000,000. Publishing requires at least one image.
