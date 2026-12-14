
const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require("@firebase/rules-unit-testing");

const {
  doc,
  getDoc,
  setDoc,
  updateDoc,
  writeBatch,
  serverTimestamp,
} = require("firebase/firestore");

const {
  ref,
  uploadBytes,
  getBytes,
} = require("firebase/storage");

const {
  test,
  before,
  after,
} = require("node:test");

const fs = require("node:fs");
const path = require("node:path");

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-zaffa",

    firestore: {
      host: "127.0.0.1",
      port: 8080,
      rules: fs.readFileSync(
        path.join(__dirname, "../firestore.rules"),
        "utf8"
      ),
    },

    storage: {
      host: "127.0.0.1",
      port: 9199,
      rules: fs.readFileSync(
        path.join(__dirname, "../storage.rules"),
        "utf8"
      ),
    },
  });

  await env.clearFirestore();
  await env.clearStorage();

  // Seed dummy accounts and bookings.
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();

    await setDoc(doc(db, "users", "client1"), {
      name: "Test Client",
      role: "client",
      phone: "01000000001",
    });

    await setDoc(doc(db, "users", "artist1"), {
      name: "Test Artist",
      role: "artist",
    });

    await setDoc(doc(db, "users", "other1"), {
      name: "Other User",
      role: "client",
    });

    await setDoc(doc(db, "users", "admin1"), {
      name: "Test Admin",
      role: "admin",
    });

    await setDoc(
      doc(db, "users/client1/private/meta"),
      {
        email: "client@example.com",
        fcmTokens: [],
        settings: {},
      }
    );

    await setDoc(doc(db, "artists", "artist1"), {
      displayName: "Test Studio",
      verified: false,
      rating: 0,
      reviewCount: 0,
    });

    await setDoc(doc(db, "bookings", "booking1"), {
      clientId: "client1",
      artistId: "artist1",
      status: "completed",
    });

    await setDoc(doc(db, "bookings", "briefBooking"), {
      clientId: "client1",
      artistId: "artist1",
      status: "requested",
      price: null,
      brief: null,
      aiBrief: null,
      updatedAt: null,
    });
  });
});

after(async () => {
  if (env) {
    await env.cleanup();
  }
});

function dbFor(uid) {
  return env.authenticatedContext(uid).firestore();
}

function storageFor(uid) {
  return env.authenticatedContext(uid).storage();
}

// ============================================
// USER SECURITY
// ============================================

test("Anonymous user cannot read profiles", async () => {
  const db = env.unauthenticatedContext().firestore();

  await assertFails(
    getDoc(doc(db, "users", "client1"))
  );
});

test("Authenticated user can read basic profile", async () => {
  await assertSucceeds(
    getDoc(doc(dbFor("other1"), "users", "client1"))
  );
});

test("Owner can edit their name", async () => {
  await assertSucceeds(
    updateDoc(
      doc(dbFor("client1"), "users", "client1"),
      { name: "Updated Client" }
    )
  );
});

test("Another user cannot edit profile", async () => {
  await assertFails(
    updateDoc(
      doc(dbFor("other1"), "users", "client1"),
      { name: "Unauthorized Edit" }
    )
  );
});

test("User cannot promote themselves to admin", async () => {
  await assertFails(
    updateDoc(
      doc(dbFor("client1"), "users", "client1"),
      { role: "admin" }
    )
  );
});

test("Cannot register directly as admin", async () => {
  await assertFails(
    setDoc(
      doc(dbFor("newAdmin"), "users", "newAdmin"),
      { name: "New Admin", role: "admin" }
    )
  );
});

test("Cannot store email in public profile", async () => {
  await assertFails(
    updateDoc(
      doc(dbFor("client1"), "users", "client1"),
      { email: "private@example.com" }
    )
  );
});

test("Cannot store tokens in public profile", async () => {
  await assertFails(
    updateDoc(
      doc(dbFor("client1"), "users", "client1"),
      { fcmTokens: ["test-token"] }
    )
  );
});

// ============================================
// PRIVATE METADATA
// ============================================

test("Owner can read private metadata", async () => {
  await assertSucceeds(
    getDoc(
      doc(dbFor("client1"), "users/client1/private/meta")
    )
  );
});

test("Another user cannot read private metadata", async () => {
  await assertFails(
    getDoc(
      doc(dbFor("other1"), "users/client1/private/meta")
    )
  );
});

test("Admin client cannot read private metadata", async () => {
  await assertFails(
    getDoc(
      doc(dbFor("admin1"), "users/client1/private/meta")
    )
  );
});

test("Owner can update own FCM tokens", async () => {
  await assertSucceeds(
    updateDoc(
      doc(dbFor("client1"), "users/client1/private/meta"),
      { fcmTokens: ["test-token"] }
    )
  );
});

test("Other user cannot update private metadata", async () => {
  await assertFails(
    updateDoc(
      doc(dbFor("other1"), "users/client1/private/meta"),
      { fcmTokens: ["unauthorized-token"] }
    )
  );
});

// ============================================
// ARTIST REGISTRATION
// ============================================

test("Artist can create related profiles atomically", async () => {
  const db = dbFor("newArtist");
  const batch = writeBatch(db);

  batch.set(doc(db, "users", "newArtist"), {
    name: "New Artist",
    role: "artist",
  });

  batch.set(doc(db, "users/newArtist/private/meta"), {
    email: "artist@example.com",
    fcmTokens: [],
    settings: {},
  });

  batch.set(doc(db, "artists", "newArtist"), {
    displayName: "New Studio",
    rating: 0,
    reviewCount: 0,
    verified: false,
    onboardingCompleted: false,
  });

  await assertSucceeds(batch.commit());
});

test("Artist cannot create a fake rating", async () => {
  const db = dbFor("fakeArtist");
  const batch = writeBatch(db);

  batch.set(doc(db, "users", "fakeArtist"), {
    name: "Fake Artist",
    role: "artist",
  });

  batch.set(doc(db, "artists", "fakeArtist"), {
    displayName: "Fake Studio",
    rating: 5,
    verified: false,
  });

  await assertFails(batch.commit());
});

// ============================================
// ARTIST PROFILE SECURITY
// ============================================

test("Artist can update business name", async () => {
  await assertSucceeds(
    updateDoc(
      doc(dbFor("artist1"), "artists", "artist1"),
      { displayName: "Updated Studio" }
    )
  );
});

test("Client cannot edit artist profile", async () => {
  await assertFails(
    updateDoc(
      doc(dbFor("client1"), "artists", "artist1"),
      { displayName: "Unauthorized Studio" }
    )
  );
});

test("Artist cannot change rating", async () => {
  await assertFails(
    updateDoc(
      doc(dbFor("artist1"), "artists", "artist1"),
      { rating: 5 }
    )
  );
});

test("Artist cannot verify themselves", async () => {
  await assertFails(
    updateDoc(
      doc(dbFor("artist1"), "artists", "artist1"),
      { verified: true }
    )
  );
});

test("Admin can verify artist", async () => {
  await assertSucceeds(
    updateDoc(
      doc(dbFor("admin1"), "artists", "artist1"),
      { verified: true }
    )
  );
});

// ============================================
// BOOKING AND CHAT SECURITY
// ============================================

test("Booking client can read booking", async () => {
  await assertSucceeds(
    getDoc(
      doc(dbFor("client1"), "bookings", "booking1")
    )
  );
});

test("Booking artist can read booking", async () => {
  await assertSucceeds(
    getDoc(
      doc(dbFor("artist1"), "bookings", "booking1")
    )
  );
});

test("Unrelated user cannot read booking", async () => {
  await assertFails(
    getDoc(
      doc(dbFor("other1"), "bookings", "booking1")
    )
  );
});

const validBrief = {
  brief: "Soft glam makeup and bridal hairstyle for the bride.",
  aiBrief: {
    tags: ["soft glam", "hollywood waves"],
    summary: "Soft glam makeup and bridal hairstyle for the bride.",
    estDurationMin: 180,
    suggestedMin: 3500,
    suggestedMax: 5000,
  },
  updatedAt: serverTimestamp(),
};

test("Booking client can save brief, aiBrief and updatedAt together", async () => {
  await assertSucceeds(
    updateDoc(doc(dbFor("client1"), "bookings/briefBooking"), validBrief)
  );
});

test("Unrelated user cannot modify the AI brief fields", async () => {
  await assertFails(
    updateDoc(doc(dbFor("other1"), "bookings/briefBooking"), validBrief)
  );
});

test("AI brief cannot change booking status or price", async () => {
  await assertFails(
    updateDoc(doc(dbFor("client1"), "bookings/briefBooking"), {
      ...validBrief,
      status: "offered",
    })
  );
  await assertFails(
    updateDoc(doc(dbFor("client1"), "bookings/briefBooking"), {
      ...validBrief,
      price: 1,
    })
  );
});

test("Invalid AI brief field types are rejected", async () => {
  await assertFails(
    updateDoc(doc(dbFor("client1"), "bookings/briefBooking"), {
      ...validBrief,
      brief: 123,
    })
  );
  await assertFails(
    updateDoc(doc(dbFor("client1"), "bookings/briefBooking"), {
      ...validBrief,
      aiBrief: "not a map",
    })
  );
  await assertFails(
    updateDoc(doc(dbFor("client1"), "bookings/briefBooking"), {
      ...validBrief,
      updatedAt: "not a timestamp",
    })
  );
});

test("Participant can send a chat message", async () => {
  await assertSucceeds(
    setDoc(
      doc(
        dbFor("client1"),
        "bookings/booking1/messages/message1"
      ),
      {
        senderId: "client1",
        text: "Test message",
        createdAt: serverTimestamp(),
      }
    )
  );
});

test("Unrelated user cannot send chat message", async () => {
  await assertFails(
    setDoc(
      doc(
        dbFor("other1"),
        "bookings/booking1/messages/message2"
      ),
      {
        senderId: "other1",
        text: "Unauthorized message",
        createdAt: serverTimestamp(),
      }
    )
  );
});

test("Participant cannot impersonate another sender", async () => {
  await assertFails(
    setDoc(
      doc(
        dbFor("client1"),
        "bookings/booking1/messages/message3"
      ),
      {
        senderId: "artist1",
        text: "Fake message",
        createdAt: serverTimestamp(),
      }
    )
  );
});

// ============================================
// REVIEW SECURITY
// ============================================

test("Cannot review an unrelated artist", async () => {
  await assertFails(
    setDoc(doc(dbFor("client1"), "reviews", "booking1"), {
      bookingId: "booking1",
      clientId: "client1",
      artistId: "other1",
      rating: 5,
    })
  );
});

test("Completed booking client can review artist", async () => {
  await assertSucceeds(
    setDoc(doc(dbFor("client1"), "reviews", "booking1"), {
      bookingId: "booking1",
      clientId: "client1",
      artistId: "artist1",
      rating: 5,
    })
  );
});

// ============================================
// STORAGE SECURITY
// ============================================

const imageBytes = new Uint8Array([255, 216, 255, 217]);

test("Owner can upload avatar", async () => {
  await assertSucceeds(
    uploadBytes(
      ref(storageFor("client1"), "users/client1/avatar.jpg"),
      imageBytes,
      { contentType: "image/jpeg" }
    )
  );
});

test("Other user cannot overwrite avatar", async () => {
  await assertFails(
    uploadBytes(
      ref(storageFor("other1"), "users/client1/avatar.jpg"),
      imageBytes,
      { contentType: "image/jpeg" }
    )
  );
});

test("Non-image upload is rejected", async () => {
  await assertFails(
    uploadBytes(
      ref(storageFor("client1"), "users/client1/avatar.jpg"),
      imageBytes,
      { contentType: "application/pdf" }
    )
  );
});

test("Image of 5 MiB is rejected", async () => {
  await assertFails(
    uploadBytes(
      ref(storageFor("client1"), "users/client1/avatar.jpg"),
      new Uint8Array(5 * 1024 * 1024),
      { contentType: "image/jpeg" }
    )
  );
});

test("Booking participant can upload chat image", async () => {
  await assertSucceeds(
    uploadBytes(
      ref(
        storageFor("client1"),
        "bookings/booking1/client1/photo.jpg"
      ),
      imageBytes,
      { contentType: "image/jpeg" }
    )
  );
});

test("Unrelated user cannot upload chat image", async () => {
  await assertFails(
    uploadBytes(
      ref(
        storageFor("other1"),
        "bookings/booking1/other1/photo.jpg"
      ),
      imageBytes,
      { contentType: "image/jpeg" }
    )
  );
});

test("Unrelated user cannot read chat image", async () => {
  await assertFails(
    getBytes(
      ref(
        storageFor("other1"),
        "bookings/booking1/client1/photo.jpg"
      )
    )
  );
});




// ============================================
// BOOKING TRANSITION AND CHAT SECURITY
// ============================================

async function seedBooking(id, status, extra = {}) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(
      doc(ctx.firestore(), "bookings", id),
      {
        clientId: "client1",
        artistId: "artist1",
        status,
        price: 2000,
        ...extra,
      }
    );
  });
}

test("Artist can make a valid booking offer", async () => {
  await seedBooking("offerTest", "requested");

  await assertSucceeds(
    updateDoc(
      doc(dbFor("artist1"), "bookings", "offerTest"),
      {
        status: "offered",
        price: 2500,
        updatedAt: serverTimestamp(),
      }
    )
  );
});

test("Artist cannot offer a negative price", async () => {
  await seedBooking("negativePrice", "requested");

  await assertFails(
    updateDoc(
      doc(dbFor("artist1"), "bookings", "negativePrice"),
      {
        status: "offered",
        price: -500,
      }
    )
  );
});

test("Client can confirm an offered booking", async () => {
  await seedBooking("confirmTest", "offered");

  await assertSucceeds(
    updateDoc(
      doc(dbFor("client1"), "bookings", "confirmTest"),
      {
        status: "confirmed",
        depositPaid: true,
        depositAmount: 500,
        updatedAt: serverTimestamp(),
      }
    )
  );
});

test("Client cannot change price during confirmation", async () => {
  await seedBooking("priceChange", "offered");

  await assertFails(
    updateDoc(
      doc(dbFor("client1"), "bookings", "priceChange"),
      {
        status: "confirmed",
        depositPaid: true,
        depositAmount: 500,
        price: 1,
      }
    )
  );
});

test("Client cannot impersonate the artist", async () => {
  await seedBooking("fakeOffer", "requested");

  await assertFails(
    updateDoc(
      doc(dbFor("client1"), "bookings", "fakeOffer"),
      {
        status: "offered",
        price: 100,
      }
    )
  );
});

test("Artist cannot skip booking workflow steps", async () => {
  await seedBooking("skipStep", "requested");

  await assertFails(
    updateDoc(
      doc(dbFor("artist1"), "bookings", "skipStep"),
      {
        status: "completed",
      }
    )
  );
});

test("Participant can update own chat read time", async () => {
  await seedBooking("readTime", "confirmed");

  await assertSucceeds(
    updateDoc(
      doc(dbFor("client1"), "bookings", "readTime"),
      {
        "chatRead.client1": serverTimestamp(),
      }
    )
  );
});

test("Participant cannot update another user's read time", async () => {
  await seedBooking("fakeReadTime", "confirmed");

  await assertFails(
    updateDoc(
      doc(dbFor("client1"), "bookings", "fakeReadTime"),
      {
        "chatRead.artist1": serverTimestamp(),
      }
    )
  );
});

test("Chat message requires a timestamp", async () => {
  await assertFails(
    setDoc(
      doc(
        dbFor("client1"),
        "bookings/booking1/messages/noTimestamp"
      ),
      {
        senderId: "client1",
        text: "Missing timestamp",
      }
    )
  );
});

test("Chat message cannot exceed 1000 characters", async () => {
  await assertFails(
    setDoc(
      doc(
        dbFor("client1"),
        "bookings/booking1/messages/longMessage"
      ),
      {
        senderId: "client1",
        text: "a".repeat(1001),
        createdAt: serverTimestamp(),
      }
    )
  );
});

test("Chat message cannot contain unexpected fields", async () => {
  await assertFails(
    setDoc(
      doc(
        dbFor("client1"),
        "bookings/booking1/messages/extraField"
      ),
      {
        senderId: "client1",
        text: "Test message",
        createdAt: serverTimestamp(),
        admin: true,
      }
    )
  );
});

// ============================================
// STUDIO PIN PRIVACY
// ============================================

const { GeoPoint } = require("firebase/firestore");

test("Artist can save a rounded public studio pin", async () => {
  await assertSucceeds(
    updateDoc(doc(dbFor("artist1"), "artists", "artist1"), {
      location: new GeoPoint(30.06, 31.33),
      baseLocation: new GeoPoint(30.06, 31.33),
    })
  );
});

test("Artist cannot publish the exact studio pin", async () => {
  await assertFails(
    updateDoc(doc(dbFor("artist1"), "artists", "artist1"), {
      location: new GeoPoint(30.061234, 31.331234),
    })
  );
});

test("Artist can keep the exact pin privately", async () => {
  await assertSucceeds(
    setDoc(doc(dbFor("artist1"), "artists/artist1/private/studio"), {
      location: new GeoPoint(30.061234, 31.331234),
    })
  );
  await assertSucceeds(getDoc(doc(dbFor("artist1"), "artists/artist1/private/studio")));
});

test("Clients cannot read the exact studio pin", async () => {
  await assertFails(getDoc(doc(dbFor("client1"), "artists/artist1/private/studio")));
});

test("Client cannot put the studio pin or limit fields on a new booking", async () => {
  await assertFails(
    setDoc(doc(dbFor("client1"), "bookings", "sneaky"), {
      clientId: "client1",
      artistId: "artist1",
      status: "requested",
      artistReplied: true,
    })
  );
});

test("Client cannot copy the studio pin onto a booking", async () => {
  await assertFails(
    updateDoc(doc(dbFor("client1"), "bookings", "booking1"), {
      studioLocation: new GeoPoint(30.061234, 31.331234),
    })
  );
});

// ============================================
// MESSAGE LIMIT BEFORE THE ARTIST REPLIES
// ============================================

async function seedPending(id, extra = {}) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), "bookings", id), {
      clientId: "client1",
      artistId: "artist1",
      status: "requested",
      ...extra,
    });
  });
}

function clientMessage(db, bookingId, msgId, count) {
  const batch = writeBatch(db);
  batch.set(doc(db, `bookings/${bookingId}/messages/${msgId}`), {
    senderId: "client1",
    text: "hi",
    createdAt: serverTimestamp(),
  });
  if (count !== undefined) {
    batch.update(doc(db, "bookings", bookingId), { clientMsgsBeforeReply: count });
  }
  return batch.commit();
}

test("Client can send up to 3 messages before the artist replies", async () => {
  await seedPending("limit1", { clientMsgsBeforeReply: 2 });
  const db = dbFor("client1");
  await assertSucceeds(clientMessage(db, "limit1", "m3", 3));
  await assertFails(clientMessage(db, "limit1", "m4", 4));
});

test("Client message must bump the counter", async () => {
  await seedPending("limit2");
  await assertFails(clientMessage(dbFor("client1"), "limit2", "m1"));
});

test("Client cannot skip or reset the counter", async () => {
  await seedPending("limit3", { clientMsgsBeforeReply: 3 });
  await assertFails(
    updateDoc(doc(dbFor("client1"), "bookings", "limit3"), { clientMsgsBeforeReply: 0 })
  );
});

test("Client cannot mark the artist as replied", async () => {
  await seedPending("limit4", { clientMsgsBeforeReply: 3 });
  await assertFails(
    updateDoc(doc(dbFor("client1"), "bookings", "limit4"), { artistReplied: true })
  );
});

test("After the artist replies the client can write freely", async () => {
  await seedPending("limit5", { clientMsgsBeforeReply: 3 });
  const artist = dbFor("artist1");
  const batch = writeBatch(artist);
  batch.set(doc(artist, "bookings/limit5/messages/a1"), {
    senderId: "artist1",
    text: "Hello!",
    createdAt: serverTimestamp(),
  });
  batch.update(doc(artist, "bookings", "limit5"), { artistReplied: true });
  await assertSucceeds(batch.commit());
  await assertSucceeds(clientMessage(dbFor("client1"), "limit5", "m4"));
});
