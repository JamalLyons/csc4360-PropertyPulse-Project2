# AI Usage Log — PropertyPulse

This log tracks AI assistance used during development in accordance with CSC 4360 Project 2 guidelines.

| Date | Tool | Task | What Was Generated / Source | Accepted / Changed / Rejected | Verification & Learnings |
|---|---|---|---|---|---|
| 2026-11-28 | Gemini 4 Hydrogen | Write test for flutter UI widget functionality. Create the github readme.md file. Flutter clould configuration setup | README.md, Firebase configs | todo | todo |
| 2026-12-12 | Grok 4.7 (Cursor) | Week 2 listings, Cloud Storage uploads, and multi-filter search | Listing model, Firestore/Storage rules, explore and form screens, unit and widget tests | Accepted the ownership checks, inclusive price bounds, one-amenity index limit, and the forced upload failure. Kept saved/compare and messaging as placeholders. | `flutter test` and `flutter analyze` passed. Learned Firestore can range-filter only one field here, so extra amenities are applied on the device. |
| 2026-12-12 | Grok 4.7 | Week 3 atomic viewing slots | Viewing model, transaction repository, Firestore rules, listing-detail request, Inbox tab, unit and widget tests | Accepted the deterministic slot id and the transaction that writes the viewing and the slot together. Changed the draft viewing rules, which let any signed-in user create and either party update, so only the buyer can request, only the seller can confirm or decline, and only the buyer can cancel. Seller id stays fixed. Decline and cancel delete the slot. Notifications are in-app documents, not FCM or Cloud Functions. | `flutter test` and `flutter analyze` passed. A client-side check cannot stop two racing requests; the slot document has to be created inside the transaction. |
