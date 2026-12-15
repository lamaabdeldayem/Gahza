#!/usr/bin/env node
/**
 * Removes everything tool/seed/seed.js created, and nothing else.
 *
 *   node tool/seed/cleanup.js          # list what would be deleted
 *   node tool/seed/cleanup.js --yes    # delete it
 *
 * Deletes, in users / artists / bookings / reviews, only documents whose id
 * starts with "seed_" (with all their subcollections: private/meta,
 * private/studio, portfolio, messages). Every seeded document has such an id
 * (and, except users docs, seed: true). Also deletes the Auth users whose
 * uid starts with "seed_" and any Storage files under seed/.
 *
 * Documents the demo accounts created later through the app (auto ids, e.g. a
 * new booking request) are listed as a warning but NOT deleted.
 */
'use strict';

const fs = require('fs');
const path = require('path');
const { createRequire } = require('module');

const REPO = path.resolve(__dirname, '..', '..');
const PROJECT_ID = 'zaffa-2c311';
const COLLECTIONS = ['users', 'artists', 'bookings', 'reviews'];
const PREFIX = 'seed_';

const argv = process.argv.slice(2);
const YES = argv.includes('--yes');
const EMULATOR = !!process.env.FIRESTORE_EMULATOR_HOST;
const pi = argv.indexOf('--project');
const projectId = pi >= 0 ? argv[pi + 1] : PROJECT_ID;
if (projectId !== PROJECT_ID && !EMULATOR) {
  console.error('--project is only allowed with FIRESTORE_EMULATOR_HOST set.');
  process.exit(1);
}

function loadAdmin() {
  const candidates = [path.join(REPO, 'functions', 'package.json')];
  if (process.env.SEED_NODE_MODULES) candidates.push(path.join(process.env.SEED_NODE_MODULES, '..', 'package.json'));
  for (const c of candidates) {
    try {
      const req = createRequire(c);
      return {
        app: req('firebase-admin/app'),
        firestore: req('firebase-admin/firestore'),
        auth: req('firebase-admin/auth'),
        storage: req('firebase-admin/storage'),
      };
    } catch (_) { /* try next */ }
  }
  console.error('firebase-admin not found in functions/node_modules. Run: npm ci --prefix functions');
  process.exit(1);
}

function storageBucket() {
  const src = fs.readFileSync(path.join(REPO, 'lib/firebase_options.dart'), 'utf8');
  const m = src.match(/storageBucket:\s*'([^']+)'/);
  return m ? m[1] : `${PROJECT_ID}.firebasestorage.app`;
}

async function main() {
  const admin = loadAdmin();
  const opts = { projectId };
  if (!EMULATOR) opts.credential = admin.app.applicationDefault();
  const app = admin.app.initializeApp(opts, 'seed-cleanup');
  const db = admin.firestore.getFirestore(app);
  const { FieldPath } = admin.firestore;
  console.log(`Target: ${EMULATOR ? `EMULATOR ${process.env.FIRESTORE_EMULATOR_HOST}` : 'LIVE'} project ${projectId}${YES ? '' : ' (listing only; add --yes to delete)'}`);

  // ---- Firestore: top-level docs with a seed_ id (range query on the id).
  const targets = [];
  for (const col of COLLECTIONS) {
    const snap = await db.collection(col)
      .orderBy(FieldPath.documentId())
      .startAt(PREFIX).endAt(PREFIX + '')
      .get();
    const refs = snap.docs.map((d) => d.ref).filter((r) => r.id.startsWith(PREFIX));
    console.log(`  ${col}: ${refs.length} seed docs`);
    targets.push(...refs);
  }

  // Warn about app-created docs that involve seed accounts (not deleted).
  const seedUids = new Set(targets.filter((r) => r.parent.id === 'users').map((r) => r.id));
  const stray = [];
  for (const field of ['clientId', 'artistId']) {
    for (const uid of ['seed_demo_client', 'seed_demo_artist']) {
      if (!seedUids.has(uid)) continue;
      const s = await db.collection('bookings').where(field, '==', uid).get();
      s.docs.filter((d) => !d.id.startsWith(PREFIX)).forEach((d) => stray.push(d.ref.path));
    }
  }
  if (stray.length) {
    console.log(`  note: ${stray.length} booking(s) made in the app by the demo accounts are NOT deleted:`);
    stray.forEach((p) => console.log(`    ${p}`));
  }

  // ---- Auth users with a seed_ uid.
  const auth = admin.auth.getAuth(app);
  const authUids = [];
  let page;
  do {
    page = await auth.listUsers(1000, page && page.pageToken);
    page.users.filter((u) => u.uid.startsWith(PREFIX)).forEach((u) => authUids.push(u.uid));
  } while (page.pageToken);
  console.log(`  auth users: ${authUids.length} (${authUids.join(', ') || 'none'})`);

  // ---- Storage files under seed/.
  let files = [];
  let bucket = null;
  if (!EMULATOR || process.env.FIREBASE_STORAGE_EMULATOR_HOST) {
    try {
      bucket = admin.storage.getStorage(app).bucket(storageBucket());
      [files] = await bucket.getFiles({ prefix: 'seed/' });
      files = files.filter((f) => f.name.startsWith('seed/'));
      console.log(`  storage seed/ files: ${files.length}`);
    } catch (e) {
      console.log(`  storage: skipped (${e.code || e.message})`);
    }
  }

  if (!YES) {
    console.log('\nNothing deleted. Re-run with --yes to delete the items above.');
    await app.delete();
    return;
  }

  for (const ref of targets) {
    if (!ref.id.startsWith(PREFIX)) continue; // belt and braces
    await db.recursiveDelete(ref); // the doc and all its subcollections
  }
  if (authUids.length) {
    const r = await auth.deleteUsers(authUids);
    if (r.failureCount) console.warn(`  auth: ${r.failureCount} delete(s) failed`);
  }
  for (const f of files) if (f.name.startsWith('seed/')) await f.delete();
  console.log(`Deleted ${targets.length} docs (with subcollections), ${authUids.length} auth users, ${files.length} files.`);
  await app.delete();
}

main().catch((e) => {
  console.error(e && e.stack ? e.stack : e);
  process.exit(1);
});
