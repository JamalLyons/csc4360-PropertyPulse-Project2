import { initializeApp } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";

initializeApp();

/** Topic every signed-in app user joins (see lib/services/push_service.dart). */
export const NEW_LISTINGS_TOPIC = "new_listings";

/**
 * Sends one notification to a user's saved token at users/{uid}/private/fcm.
 * A user with no token (never signed in on a device) is skipped.
 */
export async function sendToUser(
  uid: string,
  title: string,
  body: string,
  data: Record<string, string>,
): Promise<void> {
  const snap = await getFirestore().doc(`users/${uid}/private/fcm`).get();
  const token = snap.get("token");
  if (typeof token !== "string" || token === "") return;
  await getMessaging().send({ token, notification: { title, body }, data });
}
