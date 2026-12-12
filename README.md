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

## Week 3 Viewing slots

- On a published listing, someone who is not the owner picks a future 30-minute start and requests a viewing. The seller confirms or declines from the Inbox tab. The buyer can cancel a requested or confirmed viewing, and decline or cancel frees that time.
- Booking is a Firestore transaction. The lock document id is `viewingSlots/{listingId}_{startEpochMillis}`. A second active (`requested` or `confirmed`) booking for the same listing and start is rejected, including two requests that race. The screen says "That time is already booked." Past times and starts that are not on a 30-minute mark are rejected.
- Both the buyer and the seller get an in-app document at `users/{uid}/notifications/{id}` when a viewing is requested, confirmed, declined, or cancelled. Only the recipient can read it. Rules let the buyer create a request (`buyerId == auth.uid`), the listing seller confirm or decline, and the buyer cancel. `sellerId` cannot change. Saved/compare and seller messaging stay out of this slice.

## Comparable properties

- On a published listing, **Rank comparable properties** scores the other published listings. The score is a weighted average of price, distance, property type, amenities, bedrooms, bathrooms, and living area. A blank attribute is left out of that listing's score and named on the row. A price beyond 2× the open listing, or a distance beyond 25 km, is listed as an outlier instead of ranked.
- The same screen shows the baseline: listings within 20% of the price and 10 km, sorted by distance. On the fixed synthetic set the baseline puts a nearby house first. The attribute ranking puts the closest matching condo first.
- Rank quality is **nDCG@5**. On the default weights that synthetic set scores **0.98**. The miss is a full match about 8 km away ranking above a nearer home whose size is missing. If every other listing is a price outlier, or the top score is below 0.45, the screen says to use the price and distance filter instead. Weights and cutoffs change on the screen. The quality number uses the synthetic set, not private contact details.
- The decision record is [docs/comparable-ranking.md](docs/comparable-ranking.md). Bedrooms, bathrooms, living area, and coordinates are optional on the listing form. Saving and side-by-side comparison are in the section below.

## Saved & Compare

- On a published listing someone else owns, the bookmark icon in the app bar saves or unsaves it. Each save is one document at `users/{uid}/saved/{listingId}` holding only `listingId` and `savedAt`; the existing owner-only rule covers it.
- The **Saved** tab is a live list (`lib/screens/saved_screen.dart`). With nothing saved it shows an empty state. A saved listing that was archived or deleted shows as **No longer available** with a remove button instead of failing to load.
- Tick 2 or 3 saved listings and tap **Compare** (`lib/screens/compare_screen.dart`). The table rows are price, type, location, bedrooms / bathrooms, size, and amenities, with the same labels and units in every column and `—` for a missing value.
- Compare is capped at 3 (`kMaxCompareListings`). Ticking a 4th shows a snackbar. Three columns still fit a phone screen and stay readable; more would need sideways scrolling.
- Test: `flutter test test/saved_compare_test.dart` covers save/unsave, the cap, the `—` cell, and the archived row, using the in-memory fake in `test/support/memory_saved_repository.dart`. By hand: save two listings from Explore, archive one from the seller account, and check the Saved tab.
