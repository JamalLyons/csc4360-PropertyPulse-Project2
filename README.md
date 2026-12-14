# PropertyPulse

> [!IMPORTANT]
> **For grading:**
> - **Demo video (20–25 min):** [Google Drive](https://drive.google.com/drive/folders/1s7lXpopkneIfUiI2jqea589kze1o2hjc?usp=sharing)
> - **Slide deck:** [PropertyPulse_Final_Demo.pptx](PropertyPulse_Final_Demo.pptx)
> - **APK:** [GitHub release v1.0.0](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/releases/tag/v1.0.0)
> - **AI usage log:** [AI_Usage_Log.md](AI_Usage_Log.md)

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
- **Cost:** the project is on the **Blaze** plan because Cloud Functions need it to deploy. At demo traffic the usage stays inside the free tier.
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
| Analytics funnel, Crashlytics, three Remote Config flags | A/B tests |
| FCM push (topic, foreground alert, deep links) and three Firestore-triggered Cloud Functions (emulator only) | Email or SMS notifications |

## Measured outcome

**Comparable-property ranking: nDCG@5 = 0.98, against 0.84 for the price/distance baseline.**

- **Setup:** a fixed synthetic set of 8 listings around one subject condo. Each listing has a hand-assigned relevance grade from 0 to 3 ([lib/ranking/ranking_quality.dart](lib/ranking/ranking_quality.dart)).
- **Ranker:** with the default weights, the attribute ranker scores **0.984**. The app shows this number and recomputes it live when the weights change.
- **Baseline:** keep listings within 20% of the price and 10 km, then sort by distance. Scored the same way, it gets **0.844**, because it puts a nearby house of the wrong type first. Listings it filters out are appended in grade order, which is the most favorable order for the baseline.
- **The miss:** in the ranker's 0.02 gap, a full match about 8 km away ranks above a nearer home whose living area was left blank.

The full contract, scoring rules, and rejected alternatives are in [docs/comparable-ranking.md](docs/comparable-ranking.md). Tests in [test/comparable_ranking_test.dart](test/comparable_ranking_test.dart) check that the score is between 0.8 and 1 and beats the reversed order.

> **Note:** The baseline's 0.844 was computed once from the same synthetic set and grades for this README. The app and tests compute only the ranker's score.

## Architecture

Screens never call Firestore directly. Each feature has a thin **service** (validation, rules the UI must follow, analytics after a successful write) over a **repository** interface. The repository has a Firestore version for the app and an in-memory fake in `test/support/` for tests. Cross-cutting Firebase products (Analytics, Crashlytics, Remote Config, push) are single services with a no-op base class, set once in `lib/main.dart`, so tests run without Firebase.

```mermaid
flowchart LR
  subgraph Screens["Flutter screens (lib/screens)"]
    Auth[AuthScreen]
    Shell[MainShell]
    Explore[ExploreScreen]
    Detail[ListingDetailScreen]
    Form[ListingFormScreen]
    Comp[ComparablePropertiesScreen]
    Saved[SavedScreen / CompareScreen]
    Inbox[ViewingsScreen - Inbox]
    Msgs[MessagesScreen / ConversationScreen]
    Profile[ProfileScreen]
  end

  subgraph Services["Services (lib/services)"]
    AuthS[AuthService]
    ProfS[ProfileService]
    ListS[ListingService]
    ViewS[ViewingService]
    SavS[SavedService]
    MsgS[MessagingService]
    Rank["ranking/ (pure Dart)"]
    Ana[AnalyticsService]
    RC[RemoteConfigService]
    Crash[CrashService]
    Push[PushService]
  end

  subgraph Repos["Repositories (lib/services/*_repository.dart)"]
    ListR[ListingRepository]
    Upl[ListingImageUploader]
    ViewR[ViewingRepository]
    SavR[SavedRepository]
    MsgR[MessagingRepository]
  end

  subgraph Firebase
    FA[(Auth)]
    FS[(Firestore)]
    ST[(Storage)]
    FN[[Cloud Functions]]
    FCM[[FCM]]
    Other[(Analytics / Remote Config / Crashlytics)]
  end

  Auth --> AuthS --> FA
  Profile --> ProfS --> FS
  Explore & Form & Detail --> ListS --> ListR --> FS
  ListS --> Upl --> ST
  Comp --> Rank
  Comp --> ListS
  Detail & Inbox --> ViewS --> ViewR --> FS
  Saved --> SavS --> SavR --> FS
  Msgs --> MsgS --> MsgR --> FS
  Explore & Detail --> RC
  ListS & SavS & ViewS --> Ana
  Ana & RC & Crash --> Other
  Shell --> Push --> FCM
  Push --> FS
  FS -- "viewings, messages, listings triggers" --> FN --> FCM
```

## Feature map

| Feature | Screen(s) | Service | Firestore / Storage | Test file(s) | PR |
|---|---|---|---|---|---|
| Auth and profiles | `auth_screen.dart`, `profile_screen.dart` | `AuthService`, `ProfileService` | `users/{uid}`, `users/{uid}/private/contact` | `widget_test.dart` | [#1](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/1) |
| Listings and photos | `listing_form_screen.dart`, `listing_detail_screen.dart` | `ListingService`, `ListingImageUploader` | `listings/{id}`; Storage `listings/{sellerId}/{listingId}/…` | `listing_test.dart`, `listing_screen_test.dart` | [#3](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/3) |
| Multi-filter search | `explore_screen.dart` | `ListingService.watchPublished` | `listings` + composite indexes | `listing_test.dart`, `listing_screen_test.dart` | [#3](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/3) |
| Viewing slots | `listing_detail_screen.dart`, `viewings_screen.dart` (Inbox) | `ViewingService` | `viewings`, `viewingSlots`, `users/{uid}/notifications` | `viewing_test.dart`, `viewing_screen_test.dart` | [#4](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/4) |
| Comparable ranking (AI logic) | `comparable_properties_screen.dart` | `lib/ranking/`, `ListingService` | `listings` (read only) | `comparable_ranking_test.dart`, `comparable_screen_test.dart` | [#5](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/5) |
| Saved and compare | `saved_screen.dart`, `compare_screen.dart`, bookmark on detail | `SavedService` | `users/{uid}/saved/{listingId}` | `saved_compare_test.dart` | [#6](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/6) |
| Messaging | `messages_screen.dart`, `conversation_screen.dart` | `MessagingService` | `conversations/{id}`, `…/messages`, `users/{uid}/blocked` | `messaging_test.dart` | [#7](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/7) |
| Analytics funnel | Explore, Saved, listing detail | `AnalyticsService` | — | `analytics_test.dart` | [#8](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/8) |
| Remote Config flags | Explore banner, listing detail | `RemoteConfigService` | — | `remote_config_test.dart` | [#8](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/8) |
| Crashlytics | Profile (debug test crash) | `CrashService` | — | `widget_test.dart` | [#8](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/8) |
| Push notifications | `main_shell.dart` (SnackBar, deep links) | `PushService` | `users/{uid}/private/fcm`, topic `new_listings` | `push_test.dart` | [#9](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/9) |
| Cloud Functions | — | `functions/src/*.ts` | Triggers on `viewings`, `conversations/*/messages`, `listings` | Deployed; checked on the emulator device | [#9](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/9) |

## Firebase services

| Service | Used for | How to see it live |
|---|---|---|
| Authentication | Email/password and Google sign-in, password reset | Console → **Authentication → Users**: a new account appears after sign-up. |
| Cloud Firestore | All app data (below) | Console → **Firestore Database → Data**: create a listing or request a viewing and watch the documents appear. |
| Cloud Storage | Listing photos | Console → **Storage** → `listings/{sellerId}/{listingId}/`. The listing form shows upload progress, and **Force the next upload to fail** demonstrates the failure path. |
| Cloud Messaging (FCM) | Topic `new_listings`, per-user pushes, deep links | Console → **Messaging → New campaign → Notification**. Target the topic `new_listings`, or a token from `users/{uid}/private/fcm`, and add custom data `listingId` or `viewingId`. With the app open you get a SnackBar; in the background, tap the notification to deep-link. |
| Cloud Functions | `onViewingWritten`, `onMessageCreated`, `onListingPublished` | Deployed to `us-central1` (Blaze plan). Publish a listing, request or confirm a viewing, or send a message, then check Console → **Functions → Logs** (or `firebase functions:log`). |
| Remote Config | `show_comparable_ranking`, `seasonal_banner_text`, `show_crash_test` | Console → **Remote Config**: change a value and **Publish**. The app updates in real time without a restart (for example, type a `seasonal_banner_text` and watch the Explore banner appear). |
| Analytics | Search → view → save → request → confirm funnel | Run `adb shell setprop debug.firebase.analytics.app com.example.property_pulse`, then check Console → **Analytics → DebugView**. Funnel report: **Analytics → Funnels**. |
| Crashlytics | Fatal Flutter and async errors | Profile tab → **Send test crash** (always in debug builds; in the release APK while the Remote Config flag `show_crash_test` is `true`). Reopen the app so the report uploads, then check Console → **Crashlytics**. |

## Data model and trust boundaries

| Path | Holds | Who can read | Who can write |
|---|---|---|---|
| `users/{uid}` | `uid`, `displayName`, `role` (`buyer`/`seller`), `bio`, `city`, `photoUrl` | Any signed-in user | Owner only; `uid` must match, name 2–60 characters, valid role |
| `users/{uid}/private/{doc}` | `contact` (email, phone, preferred method) and `fcm` (`token`, `updatedAt`) | Owner only | Owner only (Functions read with the Admin SDK) |
| `users/{uid}/saved/{listingId}` | `listingId`, `savedAt` | Owner only | Owner only |
| `users/{uid}/blocked/{otherUid}` | A block | Owner, plus the blocked user may `get` the one document naming them | Owner only |
| `users/{uid}/notifications/{id}` | In-app viewing notices | Recipient only | Created by the buyer or seller of that viewing, matching its current status; never updated or deleted |
| `listings/{id}` | Seller fields, price, type, amenities, status, photo URLs, optional size and coordinates | Signed-in users if `published`; drafts and archives only by the owner | Seller role and `sellerId == auth.uid`; the payload must pass `isValidListing` (price $1–$100M, ≤ 8 amenities, ≤ 6 photos, ≥ 1 photo to publish); `sellerId` can't change |
| `viewings/{id}` | Buyer, seller, listing, `start`, 30 minutes, status | The buyer and the seller | Buyer creates `requested` for a future half-hour on a published listing, together with its slot. Seller confirms or declines; buyer cancels. Only `status`/`updatedAt` change; never deleted |
| `viewingSlots/{listingId}_{startMillis}` | Lock for an active booking | The buyer and the seller | Created only in the same transaction as its viewing; deleted only on decline or cancel. A second create of an existing slot is denied, so a time can't be double-booked |
| `conversations/{listingId}_{buyerId}` | `participantIds`, `listingId`, `listingTitle`, `lastMessage`, `lastMessageAt`, `lastReadAt` | The two participants (a missing thread can be checked before creation) | Participants; only `lastMessage`, `lastMessageAt`, `lastReadAt` change, and a new `lastMessage` requires no block |
| `…/messages/{id}` | `senderId`, `text` (1–1000), `sentAt` | Participants | Sender is a participant, `senderId == auth.uid`, `sentAt == request.time`, no block either way; never updated or deleted |

**Storage** (`storage.rules`): `listings/{sellerId}/{listingId}/{file}` is readable by any signed-in user. Only `sellerId` can upload or delete, and only `image/*` files up to 5 MB.

**Trust boundaries.** The client is never trusted for ownership: every write checks `request.auth.uid` against the document's owner field, and fields that set ownership (`sellerId`, `participantIds`, `buyerId`) can't change after creation. Double-booking is prevented by the server-side slot document inside the transaction, not by a client check. Private contact details and push tokens live in an owner-only subcollection, separate from the public profile. Cloud Functions run with the Admin SDK, bypass rules, and only read tokens and send pushes.

## Setup, run, and test

**Tested with:** Flutter 3.50.0 (stable, framework `ab2912035e`), Dart 3.14.0, Java 21 (Homebrew `openjdk@21`), Node 26 locally for the functions (the declared runtime is `nodejs22`, which `firebase-admin` 14 requires). The release APK was installed and launched on an **Android 16 (API 36)** emulator. Firebase project: `property-pulse-csc4360`.

```bash
git clone https://github.com/JamalLyons/csc4360-PropertyPulse-Project2.git
cd csc4360-PropertyPulse-Project2
flutter pub get
flutter analyze          # no issues
flutter test             # 84 tests pass
flutter run              # on a connected Android device or emulator
```

The Firebase client config is committed (`android/app/google-services.json`, `ios/Runner/GoogleService-Info.plist`, `lib/firebase_options.dart`). These are public identifiers, not secrets; Firestore and Storage rules do the access control. To point the app at your own project instead, run `flutterfire configure`.

Deploy rules, indexes, and Storage rules:

```bash
firebase deploy --only firestore:rules,firestore:indexes,storage
```

Cloud Functions (deployed on the Blaze plan; the emulator works for local checks):

```bash
cd functions && npm install && npm run build && cd ..
firebase deploy --only functions
firebase emulators:start --only functions,firestore    # optional, needs Java 21+
```

Tests use in-memory repositories in `test/support/`, so `flutter test` needs no network or Firebase project.

## Demo accounts and data

The repo contains **no accounts or passwords**. The live project already has two synthetic demo accounts, `seller.demo@example.com` (Seller) and `buyer.demo@example.com` (Buyer); the team shares their password privately. They hold five invented Atlanta listings (one priced as an outlier), a saved pair, a confirmed viewing, and a short message thread. To start fresh instead, create your own synthetic users:

1. Run the app, tap **New to PropertyPulse? Create an account**, and create two accounts: one with the **Seller** role and one with **Buyer**. Use addresses you control or a placeholder domain such as `seller.demo@example.com` and `buyer.demo@example.com`, and a password you keep locally. Don't commit it.
2. Signed in as the seller, tap **New listing** and publish a few made-up homes in one city, each with at least one photo. For example:

   | Title | City | Price | Type | Beds / baths / sqft | Amenities |
   |---|---|---|---|---|---|
   | Midtown corner condo | Atlanta | 350000 | Condo | 2 / 2 / 1100 | Parking, Gym, Balcony |
   | Inman Park bungalow | Atlanta | 420000 | House | 3 / 2 / 1600 | Parking, Hardwood floors |
   | Westside loft | Atlanta | 365000 | Condo | 2 / 2 / 1150 | Gym, Central air |

   Add coordinates (for example `33.78, -84.38`) to try the distance part of the ranking.
3. Signed in as the buyer: search Atlanta, save two listings and compare them, request a viewing, and message the seller. Switch back to the seller to confirm the viewing in **Inbox**.
4. The comparable ranking's quality score always uses the built-in synthetic set, so it works without any of the data above.

Use only invented names, addresses, and photos you have rights to.

## Presentation

The final demo slide deck is [PropertyPulse_Final_Demo.pptx](PropertyPulse_Final_Demo.pptx), in the repository root.

## APK

- **Download:** the `app-release.apk` asset on the repository's [GitHub release](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/releases) (v1.0.0).
- **Build it yourself:** `flutter build apk --release` writes `build/app/outputs/flutter-apk/app-release.apk` (about 57 MB, version `1.0.0+1`, application id `com.example.property_pulse`).
- **Signing:** the project has **no release keystore**. `android/app/build.gradle.kts` signs release builds with the local **debug key**. The APK installs and runs, but it isn't suitable for the Play Store, and an APK built on another machine has a different signature, so it won't install over this one without uninstalling first. No keystore is committed.

Install on a device:

1. Copy the APK to the phone, or connect it with USB debugging on.
2. With USB: `adb install -r app-release.apk`. Without: open the file on the phone and allow **Install unknown apps** for the file manager or browser when asked.
3. Open **property_pulse**, register, and allow notifications when asked (Android 13+).

## Limitations

- **Release APK is signed with the debug key** (no release keystore exists). See [APK](#apk).
- **Google Sign-In depends on the build machine's key.** The Google provider is enabled, and the SHA-1 of the debug key that signed the release APK is registered on the Firebase Android app, so that APK can use Google Sign-In. An APK built on another machine is signed with a different debug key. Add that machine's SHA-1 in **Project settings → Your apps**, or Google Sign-In there fails with `DEVELOPER_ERROR`. Email/password works everywhere. Google Sign-In was not tried on the emulator (no Google account on it).
- **Only tested on Android.** On 2026-12-13 the release APK was walked through end to end on an Android 16 (API 36) emulator against the live project: sign-up for both roles, listing publish with three photo uploads plus the forced upload failure, multi-filter search, save and compare, comparable ranking, viewing request, double-booking refusal, seller confirm, messaging both ways, block and unblock, the `new_listings` push, a live Remote Config change, and a test crash. iOS has config files but was never built, and push on iOS would also need an APNs key.
- **No rules unit tests.** The rules are deployed and were exercised from the app and with signed-in REST calls (a blocked user's message is refused, a free slot is readable), but there is no `@firebase/rules-unit-testing` suite. The in-memory fakes can't catch rule bugs: the walkthrough found that viewing booking was denied on real Firestore because the slot read rule dereferenced a missing document. That is fixed in `firestore.rules`.
- **Search does part of the work on the phone.** Firestore filters by city, type, price range, and the first amenity. Extra amenities are checked on the device, and the comparable ranking reads every published listing. Fine for a demo; slow for thousands of listings.
- **One push token per user.** `users/{uid}/private/fcm` keeps only the latest device, so someone signed in on two phones gets pushes on the newer one only. Sign-out deletes the token, leaves `new_listings`, and resets the device's FCM token, so the next user on a shared phone doesn't get the last user's pushes ([#12](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/issues/12)).
- **Placeholder app identity.** The application id is `com.example.property_pulse` and the launcher label is `property_pulse`.

## Post-release backlog

### Known issues

| Issue | Impact | Next step |
|---|---|---|
| Google Sign-In tied to one machine's debug SHA-1 | Builds from other machines can't use Google Sign-In | Register each builder's SHA-1, or use one shared upload key |
| Debug-signed release | Can't publish; reinstall conflicts across machines | Create an upload keystore kept out of Git (`key.properties` in `.gitignore`) |
| No rules unit tests | Rule regressions go unnoticed | Add `@firebase/rules-unit-testing` cases for listings, viewings, and messages |

### Next experiments

1. **Learn ranking weights from behavior.** Use saves and viewing requests (already logged as Analytics events) as implicit relevance, and compare nDCG@5 of the learned weights with the current defaults on held-out listings.
2. **Real-data quality check.** Grade the top 5 comparables for 20 real-looking synthetic subjects with two raters, and report nDCG@5 with agreement, instead of one fixed set.
3. **Server-side geo filter.** Store a geohash and query by distance band, then measure read counts and latency against reading the whole published set.
4. **Notification usefulness.** Use Remote Config to turn the `new_listings` topic push on for half of users and compare the listing-view rate.

### Trade-offs we made

- **On-device ranking instead of a Cloud Function or an LLM.** Explainable, free, and testable offline, but it reads every published listing, and the weights are hand-set.
- **Deterministic ids** (`{listingId}_{buyerId}` threads, `{listingId}_{startMillis}` slots). One thread per buyer and listing, and no double-booking without a server, but a buyer can't have two separate threads about one listing.
- **In-app notification documents and FCM pushes** both exist. The documents work without Functions; the pushes come from the deployed Functions. The cost is two notification paths to keep in sync.
- **Self-chosen roles.** Users pick Buyer or Seller at sign-up and can switch on their Profile. Any account can sell, so a role switch grants nothing new. A seller who switches to Buyer can no longer edit or archive their listings until they switch back.
- **Repository + in-memory fakes** instead of a state-management package. More files, but 87 tests run without Firebase.
- **Client-side amenity filtering** avoids a composite index per amenity combination, at the cost of reading extra documents.

## Team and feature credit

| Member | GitHub | Role |
|---|---|---|
| Jamal Lyons | [@JamalLyons](https://github.com/JamalLyons) | Backend Systems |
| arahman-25 | [@arahman-25](https://github.com/arahman-25) | Frontend/UI |

> [!NOTE]
> The "Opened by" and "Merged by" columns come from GitHub and only show who pressed the buttons, not who designed, built, or tested the feature. Each member built one layer of every feature: Jamal Lyons the backend (Firebase services, repositories, rules, Cloud Functions) and arahman-25 the UI (screens, theme, navigation).

| Feature | PR | Merge commit | Opened by | Merged by | Built by |
|---|---|---|---|---|---|
| Week 1: auth, profiles, theme, rules | [#1](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/1) | `f607681` | JamalLyons | arahman-25 | Jamal Lyons (backend), arahman-25 (UI) |
| Listings, photo upload, multi-filter search | [#3](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/3) | `c56e86c` | JamalLyons | JamalLyons | Jamal Lyons (backend), arahman-25 (UI) |
| Atomic viewing slots | [#4](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/4) | `e479aa4` | JamalLyons | JamalLyons | Jamal Lyons (backend), arahman-25 (UI) |
| Comparable-property ranking | [#5](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/5) | `55131c3` | JamalLyons | JamalLyons | Jamal Lyons (backend), arahman-25 (UI) |
| Saved & Compare | [#6](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/6) | `c9c6e08` | JamalLyons | JamalLyons | Jamal Lyons (backend), arahman-25 (UI) |
| Messaging | [#7](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/7) | `bc9ab8f` | JamalLyons | arahman-25 | Jamal Lyons (backend), arahman-25 (UI) |
| Analytics, Crashlytics, Remote Config | [#8](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/8) | `cd1a25b` | JamalLyons | JamalLyons | Jamal Lyons (backend), arahman-25 (UI) |
| FCM push and Cloud Functions | [#9](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/9) | `2920335` | JamalLyons | JamalLyons | Jamal Lyons (backend), arahman-25 (UI) |
| Release prep (this README, APK) | [#11](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/11), [#14](https://github.com/JamalLyons/csc4360-PropertyPulse-Project2/pull/14) | `21e0505`, `02f22bf` | JamalLyons | JamalLyons | Jamal Lyons |

AI assistance for each PR is disclosed in [AI_Usage_Log.md](AI_Usage_Log.md).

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
- No typing indicators or attachments. A new message triggers `onMessageCreated` (see Push Notifications below; emulator only until Functions are deployed).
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
| `show_crash_test` | Boolean | `false` | Shows **Send test crash** on your own Profile in release builds (debug builds always show it) |

- The app fetches on startup with a 10 s timeout and a 1-minute `minimumFetchInterval`. Startup does not wait for the fetch. If the fetch fails or the device is offline, the in-app defaults stay.
- The app listens to `onConfigUpdated` (real-time Remote Config). A published change is activated and the screens rebuild without a restart, usually within a few seconds. If real-time updates are blocked, restart the app after a minute to pick up the change.
- To toggle: **Remote Config** in the console, the three parameters above are already published, change a value, then **Publish changes**. For example set `seasonal_banner_text` to `Spring open houses this weekend`, or set `show_comparable_ranking` to `false` while a listing is open.

#### Crashlytics (`lib/services/crash_service.dart`)

- `FlutterError.onError` records Flutter framework errors as fatal, and `PlatformDispatcher.instance.onError` records uncaught async errors.
- The Android build applies the `com.google.firebase.crashlytics` Gradle plugin (`android/settings.gradle.kts`, `android/app/build.gradle.kts`) so native stack traces are symbolicated.
- **Send test crash** is at the bottom of your own Profile tab. Debug builds always show it; release builds show it while `show_crash_test` is `true`, so the release APK can demo Crashlytics. It calls `FirebaseCrashlytics.instance.crash()`, which closes the app. Reopen the app so the report is sent, then check **Crashlytics** in the console (it can take a few minutes the first time).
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

#### Functions (`functions/`, TypeScript, 2nd gen, Node 22, `firebase-functions` v7, `firebase-admin` v14)

| Function | Trigger | Sends when | Recipient | `data` payload |
|---|---|---|---|---|
| `onViewingWritten` | `viewings/{viewingId}` written | Created, or `status` changed | `requested`/`cancelled` → seller; `confirmed`/`declined` → buyer | `viewingId`, `listingId` |
| `onMessageCreated` | `conversations/{cid}/messages/{mid}` created | Every new message | The participant who is not `senderId` | `conversationId`, `listingId` |
| `onListingPublished` | `listings/{listingId}` written | `status` becomes `published` (not on later edits) | Topic `new_listings` | `listingId`, `sellerId` |

Every push has a `notification` (`title`, `body`) and a `data` map of string ids. A user with no saved token is skipped, and a stale or invalid token is logged as a warning instead of failing the trigger. No retries.

> **Note:** The `new_listings` topic includes the seller's own device. The push carries `sellerId`, and the app skips the in-app alert when it is the signed-in user's own listing.

#### How to test

```bash
cd functions && npm install && npm run build && cd ..
firebase emulators:start --only functions,firestore   # needs Java 21+
```

Write documents into the emulator (Emulator UI at http://127.0.0.1:4000/firestore, or an Admin SDK script with `FIRESTORE_EMULATOR_HOST=127.0.0.1:8080`). Then check the function log for `Sent "…" to <uid>`, `Push to <uid> failed: …`, or `No FCM token for <uid>`. The functions emulator does not emulate FCM. With local Google credentials, the Admin SDK calls the **real** FCM API: a fake token is rejected, and a topic send really goes to devices on `new_listings`.

This was checked in the emulator. A viewing set to `requested` and then `cancelled` went to the seller, `confirmed` went to the buyer, and a status-free edit sent nothing. A buyer's message went to the seller, a user with no token was skipped, and a draft-to-published listing sent once to the topic while a later edit sent nothing.

On a device: sign in on two phones (buyer and seller), request a viewing, then confirm it, and send a message. Background the app to see the system notification and tap it. Publishing a listing should reach every signed-in device.

#### Deployment

`property-pulse-csc4360` is on the **Blaze** plan, and all three functions are deployed to `us-central1`:

```bash
firebase deploy --only functions
```

On 2026-12-13 a listing published from the app reached the `new_listings` topic as an in-app SnackBar, and viewing and message writes from the app ran their triggers with no errors in `firebase functions:log`.

The functions declare the `nodejs22` runtime because `firebase-admin` 14 requires Node 22 or newer.
