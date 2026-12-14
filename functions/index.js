/**
 * Zaffa Cloud Functions (requirement H – push notifications).
 *
 * Every step of the booking workflow is a Firestore change; these triggers
 * turn those changes into FCM notifications for the other person. Tapping a
 * notification opens /booking/<id> in the app (see `data.route`).
 *
 * IMPORTANT: Firestore triggers must run in the same region as the database.
 * Create the database in "nam5 (United States)" or change REGION below.
 */
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue, Timestamp } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");
const { setGlobalOptions, logger } = require("firebase-functions/v2");
const {
  onDocumentCreated,
  onDocumentUpdated,
  onDocumentWritten,
} = require("firebase-functions/v2/firestore");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { defineSecret } = require("firebase-functions/params");

const REGION = "us-central1";
setGlobalOptions({ region: REGION, maxInstances: 5 });

initializeApp();
const db = getFirestore();

// Free-tier Gemini key (Functions secret), used by the AI review summary and
// the tagLook style tagger:  firebase functions:secrets:set GEMINI_API_KEY
const GEMINI_API_KEY = defineSecret("GEMINI_API_KEY");

// --------------------------------------------------------------------------
// helpers
// --------------------------------------------------------------------------
const OCCASIONS = {
  wedding: "wedding",
  engagement: "engagement",
  katb_ketab: "katb ketab",
  henna: "henna night",
  graduation: "graduation",
  other: "occasion",
};

function occasionName(type) {
  return OCCASIONS[type] || "occasion";
}

function formatDate(ts) {
  const d = ts instanceof Timestamp ? ts.toDate() : new Date(ts);
  return d.toLocaleDateString("en-GB", {
    weekday: "short", day: "numeric", month: "short", timeZone: "Africa/Cairo",
  });
}

function egp(n) {
  return `EGP ${Math.round(Number(n || 0)).toLocaleString("en-US")}`;
}


// AI review summary (from Part 3, Dana): Gemini summarises the latest visible
// reviews; only this trusted trigger writes it to the artist profile.
function redactReviewText(value) {
  return String(value || "")
    .replace(/[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}/g, "[redacted email]")
    .replace(/(?<!\d)\+?\d[\d ()-]{7,}\d(?!\d)/g, "[redacted phone]")
    .slice(0, 500);
}

function sanitizeGeminiError(value) {
  return String(value || "Unknown Gemini error")
    .replace(/AIza[\w-]{20,}/g, "[redacted-api-key]")
    .replace(/([?&](?:key|api_key)=)[^&\s]+/gi, "$1[redacted]")
    .replace(/[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}/g, "[redacted email]")
    .replace(/(?<!\d)\+?\d[\d ()-]{7,}\d(?!\d)/g, "[redacted phone]")
    .replace(/\s+/g, " ")
    .slice(0, 300);
}

/** Generate summaries only from this trusted Functions trigger. */
async function generateReviewSummary(texts) {
  const apiKey = GEMINI_API_KEY.value();
  if (!apiKey || texts.length === 0) return null;

  const response = await fetch(
    "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent",
    {
      method: "POST",
      headers: { "content-type": "application/json", "x-goog-api-key": apiKey },
      body: JSON.stringify({
        contents: [{
          parts: [{
            text: "Summarize these makeup artist reviews in one or two neutral sentences. Do not include names, contact details, or private information. Reviews:\n" + texts.join("\n"),
          }],
        }],
        generationConfig: { temperature: 0.2, maxOutputTokens: 120 },
      }),
    },
  );
  if (!response.ok) {
    const errorText = await response.text();
    let providerMessage = "Provider returned a non-JSON error response";
    try {
      const errorBody = JSON.parse(errorText);
      providerMessage = errorBody.error?.message || errorBody.error?.status || errorText;
    } catch (_) {
      // Keep the sanitized raw response when the provider does not return JSON.
    }
    logger.warn(
      `review summary request failed: status=${response.status} ` +
      `model=gemini-3.5-flash-lite message=${sanitizeGeminiError(providerMessage)}`,
    );
    return null;
  }
  const body = await response.json();
  const summary = body.candidates?.[0]?.content?.parts?.[0]?.text;
  return typeof summary === "string" && summary.trim()
    ? summary.trim().slice(0, 500)
    : null;
}

async function refreshReviewSummary(artistId) {
  const artistRef = db.collection("artists").doc(artistId);
  const [artistSnap, reviewsSnap] = await Promise.all([
    artistRef.get(),
    db.collection("reviews")
      .where("artistId", "==", artistId)
      .orderBy("createdAt", "desc")
      .limit(20)
      .get(),
  ]);
  if (!artistSnap.exists) return;
  const texts = reviewsSnap.docs
    .filter((doc) => doc.get("hidden") !== true)
    .map((doc) => redactReviewText(doc.get("text")))
    .filter((text) => text.trim());
  const summary = await generateReviewSummary(texts);
  if (
    summary &&
    (summary !== artistSnap.get("aiReviewSummary") ||
      summary !== artistSnap.get("reviewSummary"))
  ) {
    await artistRef.set(
      { aiReviewSummary: summary, reviewSummary: summary },
      { merge: true },
    );
  }
}

/** Sends a notification to every device of a user and drops dead tokens. */
async function notifyUser(uid, title, body, bookingId, type) {
  if (!uid) return;

  const ref = db
  .collection("users")
  .doc(uid)
  .collection("private")
  .doc("meta");
  const snap = await ref.get();
  const tokens = (snap.get("fcmTokens") || []).filter(Boolean);

  if (tokens.length === 0) return;

  const res = await getMessaging().sendEachForMulticast({
    tokens,

    notification: { title, body },

    data: {
      type: type || "booking",
      bookingId: bookingId || "",
      recipientUid: uid,

      route: bookingId
        ? type === "chat"
          ? `/chat/${bookingId}`
          : `/booking/${bookingId}`
        : "/",
    },

    android: {
      priority: "high",
      notification: {
        channelId: "zaffa_bookings",
        sound: "default",
      },
    },

    apns: {
      payload: {
        aps: { sound: "default" },
      },
    },
  });

  const dead = [];

  res.responses.forEach((r, i) => {
    const code = r.error && r.error.code;

    if (
      code === "messaging/registration-token-not-registered" ||
      code === "messaging/invalid-registration-token"
    ) {
      dead.push(tokens[i]);
    }
  });

  if (dead.length) {
    await ref.update({
      fcmTokens: FieldValue.arrayRemove(...dead),
    });
  }

  logger.info(
    `notified ${uid}: ${title} (${res.successCount}/${tokens.length})`
  );
}

// --------------------------------------------------------------------------
// 1. New request -> artist
// --------------------------------------------------------------------------
exports.onBookingCreated = onDocumentCreated("bookings/{bookingId}", async (event) => {
  const b = event.data && event.data.data();
  if (!b) return;
  const people = (b.people || []).length;
  await notifyUser(
    b.artistId,
    "New booking request 💄",
    `${b.clientName || "A client"} wants you for a ${occasionName(b.occasionType)} on ` +
      `${formatDate(b.date)} (${people} ${people === 1 ? "person" : "people"}).`,
    event.params.bookingId,
    "request",
  );
});

// --------------------------------------------------------------------------
// Studio pin: clients only see the artist's exact studio (kept in
// artists/{id}/private/studio) once the booking is confirmed. It is removed
// again if the booking is cancelled or declined.
// --------------------------------------------------------------------------
const PIN_STATUSES = ["confirmed", "on_the_way", "arrived", "completed"];

async function shareStudioPin(ref, b) {
  try {
    if (PIN_STATUSES.includes(b.status)) {
      if (b.studioLocation) return;
      const artistRef = db.collection("artists").doc(b.artistId);
      const studio = await artistRef.collection("private").doc("studio").get();
      let pin = studio.exists ? studio.get("location") : null;
      if (!pin) {
        // Profiles saved before the private pin existed.
        const a = await artistRef.get();
        pin = a.exists ? (a.get("baseLocation") || a.get("location")) : null;
      }
      if (pin) await ref.update({ studioLocation: pin });
    } else if (b.studioLocation) {
      await ref.update({ studioLocation: FieldValue.delete() });
    }
  } catch (e) {
    logger.error(`studio pin for ${ref.id} failed`, e);
  }
}

// --------------------------------------------------------------------------
// 2. Status changes -> the other side
// --------------------------------------------------------------------------
exports.onBookingUpdated = onDocumentUpdated("bookings/{bookingId}", async (event) => {
  const before = event.data.before.data();
  const after = event.data.after.data();
  if (!before || !after || before.status === after.status) return;
  const id = event.params.bookingId;
  const artist = after.artistName || "Your artist";
  const client = after.clientName || "The client";

  await shareStudioPin(event.data.after.ref, after);

  switch (after.status) {
    case "offered":
      return notifyUser(after.clientId, "You have an offer ✨",
        `${artist} offered ${egp(Number(after.price || 0) + Number(after.travelFee || 0))} for your ${occasionName(after.occasionType)}.`, id, "offer");
    case "countered":
      return notifyUser(after.artistId, "Counter-offer received",
        `${client} suggested ${egp(after.clientCounter)}.`, id, "counter");
    case "declined":
      return notifyUser(after.clientId, "Request declined",
        `${artist} can't make it this time. Try another artist 💕`, id, "declined");
    case "confirmed":
      return notifyUser(after.artistId, "Booking confirmed 🎉",
        `${client} paid the ${egp(after.depositAmount)} deposit for ${formatDate(after.date)}.`, id, "confirmed");
    case "cancelled":
      return notifyUser(after.artistId, "Booking cancelled",
        `${client} cancelled the booking for ${formatDate(after.date)}.`, id, "cancelled");
    case "on_the_way":
      return notifyUser(after.clientId, "Your artist is on the way 🚗",
        `${artist} is heading to you now.`, id, "on_the_way");
    case "arrived":
      return notifyUser(after.clientId, "Checked in ✅",
        `${artist} has arrived. Enjoy your glam session!`, id, "arrived");
    case "completed":
      return notifyUser(after.clientId, "How did it go? ⭐",
        `Tap to review ${artist} and share your photos.`, id, "review_prompt");
    default:
      return null;
  }
});


// --------------------------------------------------------------------------
// 3. Chat messages -> the other person
// --------------------------------------------------------------------------
exports.onMessageCreated = onDocumentCreated(
  "bookings/{bookingId}/messages/{messageId}",
  async (event) => {
    const m = event.data && event.data.data();
    if (!m) return;

    const bookingSnap = await db
      .collection("bookings")
      .doc(event.params.bookingId)
      .get();

    const b = bookingSnap.data();
    if (!b) return;

    // Only booking participants may trigger notifications.
    if (
      m.senderId !== b.clientId &&
      m.senderId !== b.artistId
    ) {
      return;
    }

    const fromClient = m.senderId === b.clientId;
    const to = fromClient ? b.artistId : b.clientId;
    const name = fromClient ? b.clientName : b.artistName;

    // Protect private conversation content.
    const text = m.text
      ? "You have a new message."
      : "You have received a photo.";

    await notifyUser(
      to,
      name || "New message",
      text,
      event.params.bookingId,
      "chat"
    );
  }
);

// --------------------------------------------------------------------------
// 4. Reviews -> artist rating (updates live on the profile)
// --------------------------------------------------------------------------
exports.onReviewWritten = onDocumentWritten(
  { document: "reviews/{reviewId}", secrets: [GEMINI_API_KEY] },
  async (event) => {
  const after = event.data.after.exists ? event.data.after.data() : null;
  const before = event.data.before.exists ? event.data.before.data() : null;
  const artistId = (after || before || {}).artistId;
  if (!artistId) return;

  const snap = await db.collection("reviews").where("artistId", "==", artistId).get();
  let sum = 0;
  let count = 0;
  snap.forEach((d) => {
    if (d.get("hidden") === true) return;
    sum += Number(d.get("rating") || 0);
    count += 1;
  });
  await db.collection("artists").doc(artistId).update({
    rating: count ? Math.round((sum / count) * 10) / 10 : 0,
    reviewCount: count,
  });

  // Persist the summary with Admin SDK privileges; clients never write it.
  await refreshReviewSummary(artistId);

  if (!before && after) {
    await notifyUser(artistId, `New ${after.rating}★ review`,
      after.text ? String(after.text).slice(0, 120) : "A client reviewed you.",
      after.bookingId, "review");
  }
  },
);

// --------------------------------------------------------------------------
// 5. Day-before reminder (every day at 10:00 Cairo time)
// --------------------------------------------------------------------------
exports.dayBeforeReminder = onSchedule(
  { schedule: "every day 10:00", timeZone: "Africa/Cairo" },
  async () => {
    const now = new Date();
    // tomorrow 00:00 -> day after 00:00 in Cairo (UTC+2/+3); a 24h window
    // starting 14h from now is close enough for a reminder.
    const start = new Date(now.getTime() + 14 * 3600 * 1000);
    const end = new Date(start.getTime() + 24 * 3600 * 1000);
    const snap = await db.collection("bookings")
      .where("status", "==", "confirmed")
      .where("date", ">=", Timestamp.fromDate(start))
      .where("date", "<", Timestamp.fromDate(end))
      .get();
    const jobs = [];
    snap.forEach((d) => {
      const b = d.data();
      jobs.push(notifyUser(b.clientId, "Tomorrow is the day 💍",
        `${b.artistName || "Your artist"} is booked for ${formatDate(b.date)}.`, d.id, "reminder"));
      jobs.push(notifyUser(b.artistId, "Reminder for tomorrow",
        `${b.clientName || "Client"} – ${occasionName(b.occasionType)}, ${(b.people || []).length} people.`,
        d.id, "reminder"));
    });
    await Promise.all(jobs);
    logger.info(`sent ${jobs.length} reminders`);
  },
);

// --------------------------------------------------------------------------
// 6. AI style tagging (requirement F)
// --------------------------------------------------------------------------
// The app sends a makeup / hair photo; Gemini answers with style tags from
// the closed list below (keep it in sync with StyleTags in
// lib/core/constants.dart). Used for portfolio auto-tagging and the look
// matcher. The Gemini key is a free-tier key kept as a Functions secret:
//   firebase functions:secrets:set GEMINI_API_KEY (declared at the top)

const STYLE_TAGS = [
  "soft glam", "full glam", "natural", "smokey eye", "cut crease",
  "winged liner", "graphic liner", "glitter", "bold lip", "nude lip",
  "red lip", "glowy skin", "matte skin", "bronzed", "pink tones",
  "arabic makeup", "korean makeup", "lashes heavy",
  "low bun", "high bun", "messy bun", "braided", "half up",
  "hollywood waves", "beach waves", "straight sleek", "curly",
  "veil styling", "hijab styling", "hair accessories",
];

// Tried in order; the next one is used if a model is unavailable.
const TAG_MODELS = ["gemini-3.5-flash-lite", "gemini-flash-lite-latest"];

exports.tagLook = onCall(
  { secrets: [GEMINI_API_KEY], timeoutSeconds: 60, memory: "256MiB" },
  async (request) => {
    if (!request.auth) throw new HttpsError("unauthenticated", "Sign in first.");
    const image = request.data && request.data.image;
    const mimeType = (request.data && request.data.mimeType) || "image/jpeg";
    if (typeof image !== "string" || image.length === 0) {
      throw new HttpsError("invalid-argument", "No photo sent.");
    }
    if (image.length > 7 * 1024 * 1024) {
      throw new HttpsError("invalid-argument", "The photo is too big.");
    }
    if (!/^image\/(jpeg|png|webp|heic|heif)$/.test(mimeType)) {
      throw new HttpsError("invalid-argument", "Only photos can be tagged.");
    }

    const body = {
      systemInstruction: { parts: [{ text:
        "You are a professional bridal makeup artist and hairstylist in Egypt. " +
        "You describe makeup looks and hairstyles in photos using only the allowed style tags." }] },
      contents: [{ role: "user", parts: [
        { text: "Tag the makeup and hairstyle in this photo. Only tag what is clearly visible. " +
          "If there is no makeup or hairstyle to describe, set isLook to false and return an empty tags list." },
        { inlineData: { mimeType, data: image } },
      ] }],
      generationConfig: {
        temperature: 0.2,
        responseMimeType: "application/json",
        responseSchema: {
          type: "OBJECT",
          properties: {
            isLook: { type: "BOOLEAN", description: "true if the photo shows a person's makeup and/or hairstyle" },
            tags: {
              type: "ARRAY", maxItems: 6,
              description: "Between 2 and 6 tags that clearly describe the visible makeup and hair",
              items: { type: "STRING", enum: STYLE_TAGS },
            },
            description: { type: "STRING", description: "One short sentence describing the look, max 15 words" },
          },
          propertyOrdering: ["isLook", "tags", "description"],
          required: ["isLook", "tags"],
        },
      },
    };

    let lastError = "unknown";
    for (const model of TAG_MODELS) {
      const res = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
        {
          method: "POST",
          headers: { "Content-Type": "application/json", "x-goog-api-key": GEMINI_API_KEY.value() },
          body: JSON.stringify(body),
        },
      );
      const json = await res.json().catch(() => ({}));
      if (res.ok) {
        const text = (json.candidates?.[0]?.content?.parts || []).map((p) => p.text || "").join("");
        if (!text) throw new HttpsError("internal", "Gemini gave an empty answer.");
        return { text, model };
      }
      lastError = `${model}: ${res.status} ${json.error?.message || ""}`;
      logger.warn(`tagLook ${lastError}`);
      if (res.status === 429) {
        throw new HttpsError("resource-exhausted", "The AI is busy (free limit reached). Try again in a minute.");
      }
      if (res.status !== 404 && res.status !== 400) break;
    }
    logger.error(`tagLook failed: ${lastError}`);
    throw new HttpsError("internal", "The AI could not tag this photo.");
  },
);
