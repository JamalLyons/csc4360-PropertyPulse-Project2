import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { sendToUser } from "./notify";

/**
 * Pushes to the other party when a viewing is created or its status changes.
 * The buyer requests and cancels, so those go to the seller. The seller
 * confirms and declines, so those go to the buyer.
 */
export const onViewingWritten = onDocumentWritten(
  "viewings/{viewingId}",
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!after || before?.status === after.status) return;

    const status = String(after.status);
    const toSeller = status === "requested" || status === "cancelled";
    const recipient = String(toSeller ? after.sellerId : after.buyerId);
    const title = `Viewing ${status}`;
    const body = String(after.listingTitle ?? "A listing");

    await sendToUser(recipient, title, body, {
      viewingId: event.params.viewingId,
      listingId: String(after.listingId ?? ""),
    });
  },
);
