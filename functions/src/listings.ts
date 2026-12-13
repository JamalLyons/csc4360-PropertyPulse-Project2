import { getMessaging } from "firebase-admin/messaging";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { NEW_LISTINGS_TOPIC } from "./notify";

/** Sends to the new_listings topic when a listing's status becomes published. */
export const onListingPublished = onDocumentWritten(
  "listings/{listingId}",
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (after?.status !== "published" || before?.status === "published") {
      return;
    }

    await getMessaging().send({
      topic: NEW_LISTINGS_TOPIC,
      notification: {
        title: "New listing",
        body: `${after.title} in ${after.city}`,
      },
      data: { listingId: event.params.listingId, sellerId: String(after.sellerId ?? "") },
    });
  },
);
