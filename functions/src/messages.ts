import { getFirestore } from "firebase-admin/firestore";
import { onDocumentCreated } from "firebase-functions/v2/firestore";
import { sendToUser } from "./notify";

/** Pushes a new chat message to the other participant in the thread. */
export const onMessageCreated = onDocumentCreated(
  "conversations/{conversationId}/messages/{messageId}",
  async (event) => {
    const message = event.data?.data();
    if (!message) return;

    const { conversationId } = event.params;
    const thread = await getFirestore()
      .doc(`conversations/${conversationId}`)
      .get();
    const participants: string[] = thread.get("participantIds") ?? [];
    const recipient = participants.find((uid) => uid !== message.senderId);
    if (!recipient) return;

    await sendToUser(
      recipient,
      String(thread.get("listingTitle") ?? "New message"),
      String(message.text ?? ""),
      { conversationId, listingId: String(thread.get("listingId") ?? "") },
    );
  },
);
