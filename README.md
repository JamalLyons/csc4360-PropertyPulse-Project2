# PropertyPulse

PropertyPulse is a Flutter + Firebase real estate marketplace for Android, built for CSC 4360 Project 2 (undergraduate track). Sellers post listings with photos. Buyers search, save, and compare listings, book a viewing time, and message the seller. On any listing, buyers can rank similar homes with an explainable comparable-property score.

## Audience

- **Buyers** looking for a home in one city who want to filter by price, type, and amenities, keep a shortlist, and book a viewing without phone calls.
- **Sellers** and small independent agents who post a few listings and need to answer viewing requests and messages in one place.
- **The course team**, who grade Firebase integration, security rules, testing, and the Featured AI Logic contract.

## Problem

Small sellers list homes across general classifieds sites where:

1. Search is coarse. Price, type, and amenities can't be combined, and results don't explain why a home matched.
2. Booking a viewing means calls or texts, and two buyers can be promised the same time.
3. "Similar homes" lists are black boxes. A buyer can't tell why a home was suggested or change what matters to them.
4. Contact details get exposed to anyone who opens the listing.

PropertyPulse keeps listings, viewings, and messages in one app. A viewing time can be booked only once, private contact details stay owner-only, and the comparable ranking shows a score and reason for every attribute.

## Constraints

- **Team and time:** a small student team over four weeks (Nov 28 – Dec 13, 2026), with weekly milestones.
- **Platform:** Android first. The iOS config exists but was not tested.
- **Backend:** Firebase only (Auth, Firestore, Storage, FCM, Cloud Functions, Remote Config, Analytics, Crashlytics). No custom server.
- **Cost:** the project stays on the free **Spark** plan. Cloud Functions need Blaze to deploy, so they run only in the emulator (see [Limitations](#limitations)).
- **Firestore queries:** one range filter (price) and one `array-contains` (first amenity) per query. Other filters run on the device.
- **AI logic:** the course requires an explainable result, a named metric, a baseline, and inputs the user can change. No chatbot ranking and no trained model.
- **Privacy:** only synthetic demo data. No real people, addresses, or credentials in the repo.

## MVP scope

| In scope (shipped) | Out of scope |
|---|---|
| Email/password and Google sign-in with Buyer/Seller roles; public profile plus owner-only private contact | Agent or brokerage accounts, identity verification |
| Seller listings with up to 6 photos (5 MB each), draft → published → archived | Video tours, map view, listing import |
| Multi-filter search: city, inclusive price range, type, amenities | Full-text search, saved searches |
| Viewing requests in 30-minute slots, with a transaction lock so a time is booked once; confirm, decline, and cancel | Calendar sync, rescheduling |
| Comparable-property ranking with a price/distance baseline and nDCG@5 | Price estimates (valuation model) |
| Saved listings and side-by-side compare (up to 3) | Shared shortlists |
| Buyer-to-seller messaging with read state and blocking | Attachments, typing indicators, group chats |
| Analytics funnel, Crashlytics, two Remote Config flags | A/B tests |
| FCM push (topic, foreground alert, deep links) and three Firestore-triggered Cloud Functions (emulator only) | Email or SMS notifications |

## Measured outcome

**Comparable-property ranking: nDCG@5 = 0.98, against 0.84 for the price/distance baseline.**

- **Setup:** a fixed synthetic set of 8 listings around one subject condo. Each listing has a hand-assigned relevance grade from 0 to 3 ([lib/ranking/ranking_quality.dart](lib/ranking/ranking_quality.dart)).
- **Ranker:** with the default weights, the attribute ranker scores **0.984**. The app shows this number and recomputes it live when the weights change.
- **Baseline:** keep listings within 20% of the price and 10 km, then sort by distance. Scored the same way, it gets **0.844**, because it puts a nearby house of the wrong type first. Listings it filters out are appended in grade order, which is the most favorable order for the baseline.
- **The miss:** in the ranker's 0.02 gap, a full match about 8 km away ranks above a nearer home whose living area was left blank.

The full contract, scoring rules, and rejected alternatives are in [docs/comparable-ranking.md](docs/comparable-ranking.md). Tests in [test/comparable_ranking_test.dart](test/comparable_ranking_test.dart) check that the score is between 0.8 and 1 and beats the reversed order.

> **Note:** The baseline's 0.844 was computed once from the same synthetic set and grades for this README. The app and tests compute only the ranker's score.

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

## Feature notes

Implementation notes per feature, written when each PR merged.

### Week 1 Foundation Status

- Firebase Core, Firebase Auth (Email/Password, Google Sign-In, Password Reset), and Cloud Firestore configured.
- Firestore schema and draft security rules (`users/{uid}` public profile + `users/{uid}/private/contact` owner-only private contact details, plus draft rules for listings, conversations, and viewings).
- Material 3 theme (`lib/theme/app_theme.dart`) and auth-gated bottom navigation shell (`lib/app.dart`, `lib/screens/main_shell.dart`).
- Authenticated Buyer/Seller profiles (`lib/screens/profile_screen.dart`) with owner-only editing and private contact protection.

### Week 2 Listings and Search

- Sellers create, edit, publish, and archive listings (`lib/screens/listing_form_screen.dart`, `lib/services/listing_service.dart`). Buyers cannot create listings, and another seller cannot change one they do not own. Firestore rules require the seller role plus `sellerId == auth.uid`.
- Photos upload to Cloud Storage at `listings/{sellerId}/{listingId}/…` with a progress bar. Each image is capped at 5 MB, and a listing holds at most 6. Search cards load only the first photo. The form has a **Force the next upload to fail** switch for the upload-failure demo; the listing is not saved when that upload is rejected.
- Explore search combines city, inclusive min/max price, property type, and amenities. Firestore ranges only on price and `array-contains` only the first amenity. Further amenities are checked on the device, and the screen says so. A search with no matches explains that the price bounds are inclusive and suggests widening the filters.
- Price must be from $1 to $100,000,000. Publishing requires at least one image.

### Week 3 Viewing slots

- On a published listing, someone who is not the owner picks a future 30-minute start and requests a viewing. The seller confirms or declines from the Inbox tab. The buyer can cancel a requested or confirmed viewing, and decline or cancel frees that time.
- Booking is a Firestore transaction. The lock document id is `viewingSlots/{listingId}_{startEpochMillis}`. A second active (`requested` or `confirmed`) booking for the same listing and start is rejected, including two requests that race. The screen says "That time is already booked." Past times and starts that are not on a 30-minute mark are rejected.
- Both the buyer and the seller get an in-app document at `users/{uid}/notifications/{id}` when a viewing is requested, confirmed, declined, or cancelled. Only the recipient can read it. Rules let the buyer create a request (`buyerId == auth.uid`), the listing seller confirm or decline, and the buyer cancel. `sellerId` cannot change. Saved/compare and seller messaging stay out of this slice.

### Comparable properties

- On a published listing, **Rank comparable properties** scores the other published listings. The score is a weighted average of price, distance, property type, amenities, bedrooms, bathrooms, and living area. A blank attribute is left out of that listing's score and named on the row. A price beyond 2× the open listing, or a distance beyond 25 km, is listed as an outlier instead of ranked.
- The same screen shows the baseline: listings within 20% of the price and 10 km, sorted by distance. On the fixed synthetic set the baseline puts a nearby house first. The attribute ranking puts the closest matching condo first.
- Rank quality is **nDCG@5**. On the default weights that synthetic set scores **0.98**. The miss is a full match about 8 km away ranking above a nearer home whose size is missing. If every other listing is a price outlier, or the top score is below 0.45, the screen says to use the price and distance filter instead. Weights and cutoffs change on the screen. The quality number uses the synthetic set, not private contact details.
- The decision record is [docs/comparable-ranking.md](docs/comparable-ranking.md). Bedrooms, bathrooms, living area, and coordinates are optional on the listing form. Saving and side-by-side comparison are in the section below.

### Saved & Compare

- On a published listing someone else owns, the bookmark icon in the app bar saves or unsaves it. Each save is one document at `users/{uid}/saved/{listingId}` holding only `listingId` and `savedAt`; the existing owner-only rule covers it.
- The **Saved** tab is a live list (`lib/screens/saved_screen.dart`). With nothing saved it shows an empty state. A saved listing that was archived or deleted shows as **No longer available** with a remove button instead of failing to load.
- Tick 2 or 3 saved listings and tap **Compare** (`lib/screens/compare_screen.dart`). The table rows are price, type, location, bedrooms / bathrooms, size, and amenities, with the same labels and units in every column and `—` for a missing value.
- Compare is capped at 3 (`kMaxCompareListings`). Ticking a 4th shows a snackbar. Three columns still fit a phone screen and stay readable; more would need sideways scrolling.
- Test: `flutter test test/saved_compare_test.dart` covers save/unsave, the cap, the `—` cell, and the archived row, using the in-memory fake in `test/support/memory_saved_repository.dart`. By hand: save two listings from Explore, archive one from the seller account, and check the Saved tab.

### Messaging

- On a published listing someone else owns, **Message seller** opens the buyer's thread with that seller, creating it the first time. The button is hidden on your own listing, and `MessagingService.openForListing` refuses it too. The **Messages** tab lists your conversations, newest message first (`lib/screens/messages_screen.dart`). The thread is `lib/screens/conversation_screen.dart`.
- **Data model.** `conversations/{listingId}_{buyerId}` holds `participantIds` (`[buyerId, sellerId]`), `listingId`, `listingTitle`, `lastMessage`, `lastMessageAt`, and a `lastReadAt` map of `{uid: timestamp}`. The id is deterministic, so opening twice reuses one thread. Messages live at `conversations/{id}/messages/{msgId}` with `senderId`, `text` (trimmed, 1–1000 characters), and `sentAt` (server timestamp). The thread streams them ordered by `sentAt` ascending. Sending is one batch: the message plus the thread's `lastMessage`, `lastMessageAt`, and the sender's `lastReadAt`.
- **Read state.** Opening a thread sets `lastReadAt[myUid]`, and so does each new message that arrives while it is open. The inbox shows a dot when `lastMessageAt > lastReadAt[myUid]`. Sending moves your own `lastReadAt` to the same server time, so your own message never looks unread. A new thread starts with `lastMessageAt: null` (not missing) so the inbox query still returns it.
- **Blocking.** Either user can block the other from the thread's menu, which writes `users/{uid}/blocked/{otherUid}`. If either side has blocked the other, the send box is disabled with "You can't message this user", the service refuses to send, and the rules reject the message.
- **Rules** (`firestore.rules`). The old draft conversations rule read `resource.data` on create, where it is null, so no thread could be created. Now: create needs `request.auth.uid` in `request.resource.data.participantIds` with exactly 2 different participants. Get, list, and update are for participants only; a missing thread can be read so the buyer can check before creating it. Updates may change only `lastMessage`, `lastMessageAt`, and `lastReadAt`, and a new `lastMessage` needs no block between the two. Messages: create only when the sender is a participant, `senderId == auth.uid`, `text` is a non-empty string of at most 1000, `sentAt` is the request time, and neither `users/{a}/blocked/{b}` nor `users/{b}/blocked/{a}` exists. Messages cannot be updated or deleted. `users/{uid}/blocked/{otherUid}` is written only by its owner; the blocked user may read the one document naming them so their send box can explain why it is off. The inbox query (`participantIds` array-contains, `lastMessageAt` descending) has a composite index in `firestore.indexes.json`.
- No typing indicators, attachments, or push notifications.
- Test: `flutter test test/messaging_test.dart` covers send/receive order, empty and too-long messages, the unread dot clearing after opening, blocking, and the seller's own listing, using `test/support/memory_messaging_repository.dart`. The rules compile (`firebase deploy --only firestore:rules --dry-run`) but were not run against the emulator.

### Analytics, Crashlytics & Remote Config

Each product is one small service in `lib/services/` with a no-op base class, so widget and unit tests run without Firebase. `lib/main.dart` installs the Firebase versions after `Firebase.initializeApp`.

#### Analytics funnel (`lib/services/analytics_service.dart`)

| Step | Event | Logged when | Parameters |
|---|---|---|---|
| 1 | `search_performed` | **Apply filters** on Explore passes validation | `city`, `property_type` (`any` if unset), `amenity_count`, `has_price_filter` (0/1) |
| 2 | `listing_viewed` | A listing is opened from Explore or Saved | `listing_id`, `source` (`explore`, `my_listings`, `saved`) |
| 3 | `listing_saved` | The bookmark saves a listing (not on unsave) | `listing_id` |
| 4 | `viewing_requested` | A viewing request is written | `listing_id` |
| 5 | `viewing_confirmed` | The seller confirms a viewing | `listing_id` |

`listing_saved`, `viewing_requested`, and `viewing_confirmed` are logged in `SavedService` and `ViewingService` after the write succeeds, so a rejected request logs nothing. A failed send is ignored.

To see it: in the console, **Analytics → Funnels → New funnel**, add the five events in the order above. Events show up in **DebugView** within seconds if debug mode is on for the device:

```bash
adb shell setprop debug.firebase.analytics.app com.example.property_pulse
```

The standard reports take up to 24 hours.

#### Remote Config (`lib/services/remote_config_service.dart`)

| Parameter | Type | In-app default | Effect |
|---|---|---|---|
| `show_comparable_ranking` | Boolean | `true` | Shows the **Rank comparable properties** button on a published listing |
| `seasonal_banner_text` | String | empty | Shows a banner at the top of Explore; empty hides it |

- The app fetches on startup with a 10 s timeout and a 1-minute `minimumFetchInterval`. Startup does not wait for the fetch. If the fetch fails or the device is offline, the in-app defaults stay.
- The app listens to `onConfigUpdated` (real-time Remote Config). A published change is activated and the screens rebuild without a restart, usually within a few seconds. If real-time updates are blocked, restart the app after a minute to pick up the change.
- To toggle: **Remote Config** in the console, add both parameters with the names and types above (once), change a value, then **Publish changes**. For example set `seasonal_banner_text` to `Spring open houses this weekend`, or set `show_comparable_ranking` to `false` while a listing is open.

#### Crashlytics (`lib/services/crash_service.dart`)

- `FlutterError.onError` records Flutter framework errors as fatal, and `PlatformDispatcher.instance.onError` records uncaught async errors.
- The Android build applies the `com.google.firebase.crashlytics` Gradle plugin (`android/settings.gradle.kts`, `android/app/build.gradle.kts`) so native stack traces are symbolicated.
- **Send test crash** is at the bottom of your own Profile tab in debug builds only (`kDebugMode`). It calls `FirebaseCrashlytics.instance.crash()`, which closes the app. Reopen the app so the report is sent, then check **Crashlytics** in the console (it can take a few minutes the first time).
- Debug builds are not obfuscated, so Dart frames are readable as-is. For an obfuscated release build, keep the symbols and upload them so Crashlytics can deobfuscate:

```bash
flutter build apk --release --obfuscate --split-debug-info=build/symbols
firebase crashlytics:symbols:upload --app=1:1099299338620:android:62f0ca810af5d5068eccf9 build/symbols
```

The app id is `mobilesdk_app_id` from `android/app/google-services.json`.

- Test: `flutter test test/analytics_test.dart test/remote_config_test.dart` covers the funnel events, that a rejected request logs nothing, and both flags applying live. `test/widget_test.dart` checks the crash button shows only on your own profile.

### Push Notifications (FCM + Cloud Functions)

#### Client (`lib/services/push_service.dart`)

- After sign-in, `MainShell` calls `PushService.instance.start(uid)`. It asks for notification permission (Android 13+ shows the system prompt), saves the FCM registration token to `users/{uid}/private/fcm` as `{token, updatedAt}`, and rewrites it on every token refresh. The existing owner-only `private/{docId}` rule covers that document; the functions read it with the Admin SDK.
- Every signed-in user subscribes to the `new_listings` topic.
- **Foreground:** a push that arrives while the app is open shows a SnackBar (`title: body`) with an **Open** action when the push names a screen.
- **Tap (background or terminated):** `onMessageOpenedApp` and `getInitialMessage` route by the `data` payload. `viewingId` switches to the Inbox tab, `conversationId` to the Messages tab, and `listingId` alone opens the listing detail. A viewing push also carries `listingId`; the viewing wins.
- Like the other services, the base class does nothing, so tests need no Firebase. `test/push_test.dart` covers the routing rules, the foreground SnackBar, a background tap opening the listing, and a launch tap opening the Inbox.

#### Functions (`functions/`, TypeScript, 2nd gen, Node 20, `firebase-functions` v6, `firebase-admin` v13)

| Function | Trigger | Sends when | Recipient | `data` payload |
|---|---|---|---|---|
| `onViewingWritten` | `viewings/{viewingId}` written | Created, or `status` changed | `requested`/`cancelled` → seller; `confirmed`/`declined` → buyer | `viewingId`, `listingId` |
| `onMessageCreated` | `conversations/{cid}/messages/{mid}` created | Every new message | The participant who is not `senderId` | `conversationId`, `listingId` |
| `onListingPublished` | `listings/{listingId}` written | `status` becomes `published` (not on later edits) | Topic `new_listings` | `listingId` |

Every push has a `notification` (`title`, `body`) and a `data` map of string ids. A user with no saved token is skipped, and a stale or invalid token is logged as a warning instead of failing the trigger. No retries.

> **Note:** The `new_listings` topic includes the seller's own device, so the seller also gets the push for their own listing.

#### How to test

```bash
cd functions && npm install && npm run build && cd ..
firebase emulators:start --only functions,firestore   # needs Java 21+
```

Write documents into the emulator (Emulator UI at http://127.0.0.1:4000/firestore, or an Admin SDK script with `FIRESTORE_EMULATOR_HOST=127.0.0.1:8080`). Then check the function log for `Sent "…" to <uid>`, `Push to <uid> failed: …`, or `No FCM token for <uid>`. The functions emulator does not emulate FCM. With local Google credentials, the Admin SDK calls the **real** FCM API: a fake token is rejected, and a topic send really goes to devices on `new_listings`.

This was checked in the emulator. A viewing set to `requested` and then `cancelled` went to the seller, `confirmed` went to the buyer, and a status-free edit sent nothing. A buyer's message went to the seller, a user with no token was skipped, and a draft-to-published listing sent once to the topic while a later edit sent nothing.

On a device: sign in on two phones (buyer and seller), request a viewing, then confirm it, and send a message. Background the app to see the system notification and tap it. Publishing a listing should reach every signed-in device.

#### Billing status (known limitation)

`property-pulse-csc4360` is on the **Spark** plan (billing not enabled as of 2026-12-13). Deploying Cloud Functions needs **Blaze**, so the functions are **not deployed**. They were checked only in the emulator. Once billing is enabled:

```bash
firebase deploy --only functions
```

Until then, no viewing, message, or listing push is delivered on real devices. The client still saves tokens and joins the topic, so a test message from the console (**Messaging → New campaign**, to a token or the `new_listings` topic, with a `listingId` custom data key) checks the SnackBar and the deep links.

The functions request the `nodejs20` runtime as specified. Node 20 is past end of life, so the deploy may warn or need `nodejs22` in `firebase.json` and `functions/package.json`.
