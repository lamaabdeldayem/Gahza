#!/usr/bin/env node
/**
 * Gahza / Zaffa demo data seeder.
 *
 * Fills Firestore with fake artists, clients, bookings (every status),
 * reviews and chat messages that match the app's models exactly.
 *
 *   node tool/seed/seed.js --dry-run            # no network: counts + samples
 *   node tool/seed/seed.js --dump               # no network: every doc as JSON
 *   node tool/seed/seed.js --yes                # write to zaffa-2c311
 *   node tool/seed/seed.js --yes --with-auth    # + 2 demo login accounts
 *
 * Safety:
 *  - every document id the script chooses starts with "seed_";
 *  - every document gets seed: true, EXCEPT users/{uid} and
 *    users/{uid}/private/meta: firestore.rules only let other people read a
 *    users doc whose keys are all public profile fields, and only let the
 *    owner update private/meta when it has exactly email/fcmTokens/settings.
 *    Those two are recognised by their seed_ uid instead;
 *  - re-running overwrites the same documents (idempotent);
 *  - tool/seed/cleanup.js removes everything again.
 *
 * Catalogues (areas, service ids, occasion ids, role ids, style tags) are
 * parsed from lib/core/constants.dart at start-up so they cannot drift.
 */
'use strict';

const fs = require('fs');
const path = require('path');
const { createRequire } = require('module');

const REPO = path.resolve(__dirname, '..', '..');
const PROJECT_ID = 'zaffa-2c311';
const RNG_SEED = 20261215;
const DEMO_PASSWORD = 'Gahza2026!';

// ------------------------------------------------------------------ args
const argv = process.argv.slice(2);
const flag = (name) => argv.includes(name);
const opt = (name) => {
  const i = argv.indexOf(name);
  return i >= 0 ? argv[i + 1] : undefined;
};
const DRY_RUN = flag('--dry-run');
const WITH_AUTH = flag('--with-auth');
const YES = flag('--yes');
const EMULATOR = !!process.env.FIRESTORE_EMULATOR_HOST;
// A different project id is only accepted against the emulator (demo-* ids).
const projectId = opt('--project') || PROJECT_ID;
if (projectId !== PROJECT_ID && !EMULATOR) {
  fail(`--project ${projectId} is only allowed with FIRESTORE_EMULATOR_HOST set.`);
}

function fail(msg) {
  console.error(`\nseed: ${msg}\n`);
  process.exit(1);
}

// ------------------------------------------------- catalogues from Dart
function loadCatalogues() {
  const src = fs.readFileSync(path.join(REPO, 'lib/core/constants.dart'), 'utf8');
  const section = (start, end) => {
    const a = src.indexOf(start);
    const b = src.indexOf(end, a + start.length);
    if (a < 0 || b < 0) fail(`could not find "${start}" in constants.dart`);
    return src.slice(a, b);
  };
  const occasions = [...section('class OccasionType', 'static OccasionType byId')
    .matchAll(/OccasionType\('([a-z_]+)'/g)].map((m) => m[1]);
  const roles = [...section('class PersonRole', 'static PersonRole byId')
    .matchAll(/PersonRole\('([a-z_]+)'/g)].map((m) => m[1]);
  const services = {};
  for (const m of section('class ServiceTemplate', 'static ServiceTemplate? byId')
    .matchAll(/ServiceTemplate\('([a-z_]+)', ServiceCategory\.(\w+), '([^']+)', '[^']*', (\d+)\)/g)) {
    services[m[1]] = { id: m[1], category: m[2], name: m[3], minutes: Number(m[4]) };
  }
  const tagList = (name) => {
    const s = section(`static const ${name} = [`, '];');
    return [...s.matchAll(/'([^']+)'/g)].map((m) => m[1]);
  };
  const styleTags = { makeup: tagList('makeup'), hair: tagList('hair') };
  const areaList = [...section('static const all = [\n    \'Maadi\'', '];')
    .matchAll(/'([^']+)'/g)].map((m) => m[1]);
  const centers = {};
  for (const m of section('static const centers', '};')
    .matchAll(/'([^']+)': \(([\d.]+), ([\d.]+)\)/g)) {
    centers[m[1]] = [Number(m[2]), Number(m[3])];
  }
  const depositRate = Number((src.match(/depositRate = ([\d.]+)/) || [])[1]);
  const cat = { occasions, roles, services, styleTags, areas: areaList, centers, depositRate };
  if (occasions.length < 6 || roles.length < 6 || Object.keys(services).length < 9 ||
      areaList.length < 17 || Object.keys(centers).length !== areaList.length ||
      styleTags.makeup.length < 10 || !(depositRate > 0)) {
    fail('constants.dart parse looks wrong: ' + JSON.stringify(cat).slice(0, 400));
  }
  return cat;
}
const CAT = loadCatalogues();

// --------------------------------------------------------- deterministic RNG
function mulberry32(a) {
  return function () {
    a |= 0; a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
function makeRng(seed) {
  const r = mulberry32(seed);
  const api = {
    next: r,
    int: (a, b) => a + Math.floor(r() * (b - a + 1)),
    pick: (arr) => arr[Math.floor(r() * arr.length)],
    chance: (p) => r() < p,
    shuffle: (arr) => {
      const a = arr.slice();
      for (let i = a.length - 1; i > 0; i--) {
        const j = Math.floor(r() * (i + 1));
        [a[i], a[j]] = [a[j], a[i]];
      }
      return a;
    },
    sample: (arr, n) => api.shuffle(arr).slice(0, n),
  };
  return api;
}

// ------------------------------------------------ Firestore value markers
// Built as plain markers so --dry-run needs no SDK; converted at write time.
class TS { constructor(d) { this.d = new Date(d); } toJSON() { return { __timestamp: this.d.toISOString() }; } }
class GEO { constructor(lat, lng) { this.lat = lat; this.lng = lng; } toJSON() { return { __geopoint: [this.lat, this.lng] }; } }
const ts = (d) => new TS(d);

// ------------------------------------------------------------ time helpers
const MIN = 60 * 1000;
const HOUR = 60 * MIN;
const DAY = 24 * HOUR;

/** Cairo wall-clock parts of an instant. */
function cairoParts(date) {
  const f = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Africa/Cairo', year: 'numeric', month: '2-digit', day: '2-digit',
    hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
  });
  const p = Object.fromEntries(f.formatToParts(date).map((x) => [x.type, x.value]));
  return { y: +p.year, m: +p.month, d: +p.day, h: +p.hour, mi: +p.minute };
}
/** The instant of a Cairo wall-clock time (handles Egypt's summer time). */
function cairoTime(y, m, d, h = 0, mi = 0) {
  const wall = Date.UTC(y, m - 1, d, h, mi);
  let guess = wall - 2 * HOUR;
  for (let i = 0; i < 2; i++) {
    const p = cairoParts(new Date(guess));
    const shown = Date.UTC(p.y, p.m - 1, p.d, p.h, p.mi);
    guess += wall - shown;
  }
  return new Date(guess);
}
const dayKey = (date) => {
  const p = cairoParts(date);
  return `${p.y}-${String(p.m).padStart(2, '0')}-${String(p.d).padStart(2, '0')}`;
};
const hhmm = (date) => {
  const p = cairoParts(date);
  return `${String(p.h).padStart(2, '0')}:${String(p.mi).padStart(2, '0')}`;
};

// "Now", floored to the hour: output is identical for runs in the same hour.
const NOW = (() => {
  const t = opt('--now') ? new Date(opt('--now')) : new Date();
  return new Date(Math.floor(t.getTime() / HOUR) * HOUR);
})();
const TODAY = cairoParts(NOW);
/** Cairo date [offset] days from today at h:mi. */
const dayAt = (offset, h, mi = 0) => cairoTime(TODAY.y, TODAY.m, TODAY.d + offset, h, mi);
const minDate = (...ds) => new Date(Math.min(...ds.map((d) => +d)));

// ------------------------------------------------------------------ geo
function km(a, b) {
  const R = 6371, rad = Math.PI / 180;
  const dLat = (b[0] - a[0]) * rad, dLng = (b[1] - a[1]) * rad;
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(a[0] * rad) * Math.cos(b[0] * rad) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(h));
}
const round2 = (x) => Math.round(x * 100) / 100; // ArtistProfile.publicPin
const roundTo = (x, step) => Math.round(x / step) * step;

// ================================================================== DATA
const ARTISTS = [
  // uid suffix, business name, personal name, kind, home area, areas, verified, instagram, custom services
  ['01', 'Glam by Nour', 'Nour El-Sherif', 'makeup', 'New Cairo', ['New Cairo', 'Fifth Settlement', 'Rehab', 'Madinaty', 'Heliopolis', 'Nasr City'], true, 'glambynour', ['Airbrush makeup']],
  ['02', 'Mariam Adel Makeup', 'Mariam Adel', 'makeup', 'Heliopolis', ['Heliopolis', 'Nasr City', 'Downtown', 'Zamalek', 'Shorouk'], true, 'mariamadel.mua', []],
  ['03', "Salma's Touch", 'Salma Fawzy', 'both', 'Maadi', ['Maadi', 'Downtown', 'Zamalek', 'New Cairo', 'North Coast'], true, 'salmas.touch', ['Henna']],
  ['04', 'Hair by Yasmine', 'Yasmine Khaled', 'hair', 'Sheikh Zayed', ['Sheikh Zayed', '6th of October', 'Mohandessin', 'Dokki', 'Haram'], false, 'hairbyyasmine', []],
  ['05', 'Rana Hamdy Artistry', 'Rana Hamdy', 'makeup', 'Zamalek', ['Zamalek', 'Mohandessin', 'Dokki', 'Downtown', 'Maadi', 'North Coast', 'Alexandria'], true, 'ranahamdy.artistry', []],
  ['06', 'Farida Beauty Studio', 'Farida Mansour', 'both', 'Fifth Settlement', ['Fifth Settlement', 'New Cairo', 'Rehab', 'Madinaty', 'Shorouk'], false, null, ['Hair extensions']],
  ['07', 'Habiba Hair Lounge', 'Habiba Samir', 'hair', 'Nasr City', ['Nasr City', 'Heliopolis', 'New Cairo', 'Downtown'], false, 'habiba.hairlounge', []],
  ['08', 'Dina Zaki Bridal', 'Dina Zaki', 'makeup', 'Mohandessin', ['Mohandessin', 'Dokki', 'Zamalek', 'Sheikh Zayed', 'Haram', '6th of October'], true, 'dinazaki.bridal', []],
  ['09', 'Malak Glow', 'Malak Tarek', 'makeup', '6th of October', ['6th of October', 'Sheikh Zayed', 'Haram', 'Dokki'], false, null, []],
  ['10', 'Laila Curls & Buns', 'Laila Ashraf', 'hair', 'Dokki', ['Dokki', 'Mohandessin', 'Zamalek', 'Downtown', 'Maadi'], false, 'laila.curls', []],
  ['11', 'Aya Mostafa MUA', 'Aya Mostafa', 'makeup', 'Alexandria', ['Alexandria', 'North Coast'], true, 'ayamostafa.mua', ['Bridal trial']],
  ['12', 'Noha Hijab Styling', 'Noha Ibrahim', 'hair', 'Madinaty', ['Madinaty', 'Shorouk', 'Rehab', 'New Cairo', 'Fifth Settlement'], false, null, []],
  ['13', 'Jana Studio', 'Jana Waleed', 'both', 'Rehab', ['Rehab', 'Madinaty', 'New Cairo', 'Fifth Settlement', 'Heliopolis'], true, 'jana.studio.eg', ['Henna']],
  ['14', 'Shahd Saeed Makeup', 'Shahd Saeed', 'makeup', 'Downtown', ['Downtown', 'Zamalek', 'Maadi', 'Heliopolis', 'Dokki'], false, 'shahdsaeed.makeup', []],
];
const DEMO_ARTIST = ['demo_artist', 'Demo Artist Studio', 'Demo Artist', 'both', 'Zamalek', ['Zamalek', 'Downtown', 'Mohandessin', 'Dokki', 'Maadi', 'New Cairo', 'North Coast'], true, 'gahza.demo', ['Henna']];

const CLIENTS = [
  'Salma Ahmed', 'Nada Mohamed', 'Hana Mahmoud', 'Menna Ali', 'Reem Hassan',
  'Mai Youssef', 'Esraa Gamal', 'Rahma Sayed', 'Sara Abdelrahman', 'Nourhan Emad',
  'Yara Hesham', 'Mariam Wael', 'Aliaa Nabil', 'Basma Kamal', 'Dalia Ramadan',
  'Heba Fathy', 'Asmaa Magdy', 'Rawan Sherif', 'Lojain Osama', 'Hagar Mostafa',
  'Shaimaa Adel', 'Farah Essam', 'Toka Ayman', 'Nadine Karim', 'Engy Samy',
];

const BIOS = {
  makeup: [
    'Bridal and soft-glam makeup artist. Long-lasting looks from the entrance to the last dance.',
    'Full glam, arabic makeup and flawless skin for brides, engagements and katb ketab.',
    'Ana bahebb el natural glam — skin first, lashes that photograph beautifully.',
    'ميكب أرتيست للعرايس والسواريه. بشتغل بمنتجات أصلية وبحب اللوك الناعم.',
  ],
  hair: [
    'Hair stylist for brides and their families. Updos, waves and hijab styling.',
    'Buns, braids and veil styling that stay put all night.',
    'لفة طرحة وتسريحات عرايس. بروح لحد البيت أو القاعة.',
  ],
  both: [
    'Makeup and hair under one roof — book the whole bridal party with one artist.',
    'Glam team for weddings: bride, mama and the girls, makeup + hair.',
    'Makeup w hair lel 3ara2es we el soirée. Team of 3, on time always.',
  ],
};

const STREETS = {
  'Maadi': ['Road 9', 'Road 233', 'Port Said St', 'Degla Road 250', 'Sarayat Road 77'],
  'Nasr City': ['Abbas El Akkad St', 'Makram Ebeid St', 'Mostafa El Nahhas St', 'Zaker Hussein St'],
  'Heliopolis': ['Baghdad St', 'El Merghany St', 'Korba Haroun El Rashid St', 'Nozha St'],
  'New Cairo': ['90th St', 'El Banafseg 2', 'Gharb El Golf', 'El Yasmeen 4'],
  'Fifth Settlement': ['South 90th St', 'El Narges 3', 'Lotus District', 'Mohammed Naguib Axis'],
  'Zamalek': ['26th of July St', 'Brazil St', 'Ismail Mohamed St', 'Hassan Sabry St'],
  'Downtown': ['Qasr El Nil St', 'Talaat Harb St', 'Champollion St', 'Sherif St'],
  'Mohandessin': ['Gameat El Dowal St', 'Shehab St', 'Syria St', 'Lebanon St'],
  'Dokki': ['Mesaha Sq', 'Tahrir St', 'Mossadak St', 'El Nil St'],
  'Sheikh Zayed': ['Beverly Hills', 'El Hay El Tasse3', 'Westown', 'Al Rabwa'],
  '6th of October': ['El Hay El Motamayez', 'Dreamland', 'El Hosary Sq', 'Gardenia'],
  'Shorouk': ['El Shorouk 2000', 'Hay 4', 'El Banafseg Zone'],
  'Rehab': ['Group 85', 'Group 120', 'Gate 13 St', 'Group 64'],
  'Madinaty': ['B6 Group 63', 'B2 Group 21', 'B11 Group 112', 'B8 Group 87'],
  'Haram': ['Haram St', 'Faisal St', 'Mariouteya St'],
  'Alexandria': ['Fouad St', 'Smouha El Nasr Rd', 'Gleem Corniche', 'Rushdy Syria St'],
  'North Coast': ['Marassi Blanca', 'Hacienda Bay', 'Sidi Abdel Rahman', 'Mountain View Ras El Hekma'],
};
const VENUES = {
  'Heliopolis': ['Baron Hotel ballroom', 'Fairmont Heliopolis'],
  'Nasr City': ['Al Masa Hotel', 'Tolip El Galaa'],
  'New Cairo': ['Dusit Thani LakeView', 'Tolip El Narges'],
  'Fifth Settlement': ['The Waterway garden', 'Royal Maxim Palace Kempinski'],
  'Zamalek': ['Marriott Mena Garden Zamalek', 'Sofitel El Gezirah'],
  'Downtown': ['Four Seasons Nile Plaza', 'Ritz-Carlton Nile ballroom'],
  'Maadi': ['Maadi Club hall', 'Le Meridien Maadi'],
  'Mohandessin': ['Shooting Club hall', 'Mohandessin events hall'],
  'Dokki': ['Sheraton Cairo', 'Cairo Marriott garden'],
  'Sheikh Zayed': ['Mövenpick Media City', 'Zayed Garden venue'],
  '6th of October': ['Dreamland Golf Club', 'Hilton Pyramids Golf'],
  'Haram': ['Marriott Mena House', 'Le Méridien Pyramids'],
  'Madinaty': ['Madinaty Clubhouse', 'Open Air Mall hall'],
  'Rehab': ['Rehab Club hall'],
  'Shorouk': ['Shorouk Club garden'],
  'Alexandria': ['Hilton Alexandria Green Plaza', 'Four Seasons San Stefano'],
  'North Coast': ['Marassi beach venue', 'Almaza Bay garden'],
};

const MOTHERS = ['Hoda', 'Amal', 'Samia', 'Nagwa', 'Mona', 'Soad', 'Magda', 'Wafaa'];
const GIRLS = ['Nada', 'Dina', 'Rana', 'Lina', 'Jana', 'Malak', 'Hana', 'Sama', 'Roqaya', 'Nesma'];

const NOTES = [
  '', '', '', '',
  'Please bring extra lashes, I have sensitive eyes.',
  'The wedding entrance is at 8 pm, I need to be ready by 6:30.',
  'عايزة لوك ناعم مش تقيل خالص',
  'Mama wears hijab, please do hijab styling for her.',
  'El fara7 fel North Coast, momken ne3mel trial abl?',
  'We are on the 4th floor, there is an elevator.',
  'ممكن تيجي بدري نص ساعة؟',
  'Reference: soft glam with a nude lip, like Yasmine Sabri.',
];

const REVIEWS = {
  5: [
    'She was amazing! The makeup lasted the whole night and looked perfect in photos.',
    'Best decision for my wedding day. On time, calm and so talented 💕',
    'تسلم إيديها، اللوك كان تحفة والكل سألني مين عملته',
    'Ana mabsoota gedan, el makeup kan natural w gamil, recommend 100%.',
    'She did me, my mom and my sister and everyone looked stunning.',
    'Very professional, clean tools and great vibes. Will book again for my sister.',
    'الطرحة فضلت ثابتة طول الليل والتسريحة كانت زي ما طلبت بالظبط',
    'Exactly the look I showed her. My husband cried 😂',
  ],
  4: [
    'Beautiful work, she was 20 minutes late but the result was worth it.',
    'Great makeup, lashes were a bit heavy for my taste but overall very happy.',
    'حلو جدا بس كنت عايزة الروج أفتح شوية',
    'Kollo tamam, el hair kan helw bas el waves fokket shwaya by the end.',
    'Lovely person and good prices for the North Coast.',
  ],
  3: [
    'Okay result, but it took longer than planned and we were rushed.',
    'Makeup was fine, the bun was not what I asked for.',
  ],
  2: [
    'Came late and the foundation did not match my skin. Not great for the price.',
  ],
};

const CHATS = [
  [
    ['c', 'Hi! Are you free on {date}? It\'s my {occasion} 💍'],
    ['a', 'Hi {first}! Yes I\'m free that day 😊 I\'ll send you an offer now.'],
    ['c', 'Does the price include lashes?'],
    ['a', 'Yes, lashes are included for the bride.'],
    ['c', 'Perfect, see you then 💕'],
  ],
  [
    ['c', 'السلام عليكم، ممكن أعرف السعر لو هنكون ٣ أشخاص؟'],
    ['a', 'وعليكم السلام يا قمر، بعتلك العرض في الطلب'],
    ['c', 'تمام، هبعتلك صورة اللوك اللي عايزاه'],
    ['a', 'حلو جدا، هيطلع تحفة إن شاء الله'],
  ],
  [
    ['c', 'Ahlan, momken ne3mel el bride el akher 3ashan el photographer?'],
    ['a', 'Akeed, I\'ll start with mama and the girls first.'],
    ['c', 'Tamam, w el venue fiha room lel makeup.'],
    ['a', 'Great, I\'ll be there 30 minutes early.'],
  ],
  [
    ['c', 'Hi, can you come 30 minutes earlier than the booking time?'],
    ['a', 'Sure, no problem.'],
    ['c', 'Thank you!'],
  ],
];

// ============================================================ build: artists
function buildArtist(row, rng, isDemo) {
  const [suffix, displayName, personalName, kind, home, areas, verified, instagram, customs] = row;
  const uid = `seed_${isDemo ? suffix : 'artist_' + suffix}`;
  const c = CAT.centers[home];
  const exact = [c[0] + (rng.next() - 0.5) * 0.024, c[1] + (rng.next() - 0.5) * 0.024]
    .map((x) => Math.round(x * 1e6) / 1e6);

  // Per-area travel fee: grows with distance from the studio.
  const areaFees = {};
  for (const a of areas) {
    const d = km(c, CAT.centers[a]);
    const fee = a === home ? roundTo(rng.int(0, 300), 50) : Math.min(2500, Math.max(250, roundTo(200 + d * 12, 50)));
    areaFees[a] = fee;
  }
  const travelFee = Math.min(...Object.values(areaFees));

  const S = CAT.services;
  const svc = [];
  const add = (id, lo, hi, minutes) => {
    const t = S[id];
    svc.push(serviceMap(id, t.name, t.category, lo, hi, minutes || t.minutes));
  };
  const range = (minLo, minHi, spreadLo, spreadHi, cap, step = 100) => {
    const lo = roundTo(rng.int(minLo, minHi), step);
    return [lo, Math.min(cap, lo + roundTo(rng.int(spreadLo, spreadHi), step))];
  };
  if (kind === 'makeup' || kind === 'both') {
    const premium = verified ? 1.25 : 1;
    add('bridal_makeup', ...range(3000 * premium, 7500 * premium, 1000, 4000, 12000, 250));
    add('soiree_makeup', ...range(1000, 2000, 300, 1000, 3000));
    if (rng.chance(0.75)) add('soft_makeup', ...range(700, 1200, 200, 500, 1800));
    if (rng.chance(0.7)) add('lashes', ...range(150, 250, 50, 150, 400, 50));
  }
  if (kind === 'hair' || kind === 'both') {
    add('bridal_hair', ...range(1500, 3000, 500, 2000, 5000));
    add('updo', ...range(600, 1000, 200, 500, 1500));
    if (rng.chance(0.8)) add('waves', ...range(500, 800, 100, 400, 1200));
    if (rng.chance(0.6)) add('blowout', ...range(300, 450, 100, 250, 700, 50));
    if (kind === 'hair' || rng.chance(0.6)) add('hijab_styling', ...range(300, 500, 100, 300, 800, 50));
  }
  for (const name of customs) {
    const spec = {
      'Airbrush makeup': ['makeup', 4500, 6500, 120],
      'Henna': ['makeup', 800, 1500, 90],
      'Hair extensions': ['hair', 1500, 2500, 60],
      'Bridal trial': ['makeup', 1500, 2000, 90],
    }[name];
    // "Other" services: the id is the name (artist_onboarding_screen.dart).
    svc.push(serviceMap(name, name, spec[0], spec[1], spec[2], spec[3]));
  }

  const tagPool = kind === 'hair' ? CAT.styleTags.hair
    : kind === 'makeup' ? CAT.styleTags.makeup
      : null;
  const styleTags = tagPool ? rng.sample(tagPool, rng.int(3, 5))
    : [...rng.sample(CAT.styleTags.makeup, 3), ...rng.sample(CAT.styleTags.hair, 2)];

  let occasions = CAT.occasions.slice();
  if (rng.chance(0.4)) occasions = occasions.filter((o) => o !== rng.pick(['graduation', 'henna', 'other']));

  // A few days off in the next two months.
  const blocked = new Set();
  const nBlocked = rng.int(2, 5);
  while (blocked.size < nBlocked) blocked.add(dayKey(dayAt(rng.int(2, 60), 12)));

  const createdAt = dayAt(-rng.int(200, 330), rng.int(9, 22));
  return {
    uid, kind, home, exact, personalName,
    doc: {
      displayName,
      bio: rng.pick(BIOS[kind]),
      photoUrl: null,
      coverUrl: null,
      areas,
      areaFees,
      travelFee,
      travelRadiusKm: Math.round(Math.max(...areas.map((a) => km(c, CAT.centers[a])))),
      occasions,
      services: svc,
      styleTags,
      location: new GEO(round2(exact[0]), round2(exact[1])),
      baseLocation: new GEO(round2(exact[0]), round2(exact[1])),
      blockedDates: [...blocked].sort(),
      instagram: instagram || null,
      rating: 0, reviewCount: 0, ratingAvg: 0, ratingCount: 0, // filled after reviews
      reviewSummary: null,
      verified,
      ...(verified ? { verifiedAt: ts(new Date(+createdAt + rng.int(5, 30) * DAY)) } : {}),
      onboardingCompleted: true,
      createdAt: ts(createdAt),
      updatedAt: ts(new Date(+createdAt + rng.int(1, 4) * DAY)),
      seed: true,
    },
    createdAt,
  };
}

/** Exactly ArtistService.toMap(). */
function serviceMap(id, name, category, priceMin, priceMax, minutes) {
  return { id, name, category, priceMin, priceMax, minutes, priceFrom: priceMin, durationMin: minutes };
}

// ============================================================ build: users
function phoneFor(n) {
  // Valid Egyptian format (^01[0125][0-9]{8}$) in an obviously fake block.
  return `0100000${String(n).padStart(4, '0')}`;
}
function userDoc(role, name, n, city, createdAt) {
  // Only fields in firestore.rules publicUserFields() (no seed flag, see top).
  return { role, name, phone: phoneFor(n), photoUrl: null, city, createdAt: ts(createdAt) };
}
function metaDoc(email, lang) {
  return { email, fcmTokens: [], settings: { themeMode: 'light', language: lang } };
}

// ============================================================ build: bookings
const HOURS = { wedding: [11, 15], engagement: [13, 17], katb_ketab: [12, 16], henna: [14, 18], graduation: [8, 11], other: [10, 17] };

function servicesFor(artist, role, occasion, rng) {
  const have = new Map(artist.doc.services.map((s) => [s.id, s]));
  const has = (id) => have.has(id);
  const out = [];
  if (role === 'bride') {
    if (has('Airbrush makeup') && rng.chance(0.35)) out.push('Airbrush makeup');
    else if (has('bridal_makeup')) out.push('bridal_makeup');
    if (has('bridal_hair')) out.push(has('hijab_styling') && rng.chance(0.35) ? 'hijab_styling' : 'bridal_hair');
    if (has('lashes') && rng.chance(0.6)) out.push('lashes');
    if (occasion === 'henna' && has('Henna')) out.push('Henna');
    if (has('Hair extensions') && rng.chance(0.3)) out.push('Hair extensions');
    if (!out.length) out.push(has('soiree_makeup') ? 'soiree_makeup' : 'updo');
  } else {
    const mk = ['soiree_makeup', 'soft_makeup'].filter(has);
    const hr = ['updo', 'waves', 'blowout', 'hijab_styling'].filter(has);
    if (mk.length && (rng.chance(0.85) || !hr.length)) out.push(rng.pick(mk));
    if (hr.length && (rng.chance(0.6) || !out.length)) out.push(rng.pick(hr));
    if (role === 'me' && occasion === 'henna' && has('Henna')) out.push('Henna');
  }
  return out.filter(has);
}

function buildPeople(artist, client, occasion, start, rng) {
  const first = client.name.split(' ')[0];
  const list = [];
  const bridal = ['wedding', 'engagement', 'katb_ketab', 'henna'].includes(occasion);
  if (bridal) {
    const extras = rng.int(0, occasion === 'wedding' ? 3 : 2);
    const roles = rng.sample(['mother', 'sister', 'bridesmaid', 'bridesmaid', 'guest'], extras);
    for (const r of roles) {
      const name = r === 'mother' ? `Mama ${rng.pick(MOTHERS)}` : rng.pick(GIRLS.filter((g) => g !== first));
      list.push({ name, role: r });
    }
    list.push({ name: first, role: 'bride' }); // bride last, closest to the entrance
  } else {
    list.push({ name: first, role: 'me' });
    if (rng.chance(0.3)) list.push({ name: rng.pick(GIRLS.filter((g) => g !== first)), role: rng.pick(['sister', 'guest']) });
  }
  const byId = new Map(artist.doc.services.map((s) => [s.id, s]));
  let t = +start;
  const people = [];
  for (const p of list) {
    const services = servicesFor(artist, p.role, occasion, rng);
    if (!services.length) continue;
    people.push({ name: p.name, role: p.role, services, time: hhmm(new Date(t)) });
    t += services.reduce((n, id) => n + byId.get(id).minutes, 0) * MIN;
  }
  return { people, endsAt: new Date(t) };
}

function qrCode(rng) {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  return Array.from({ length: 16 }, () => chars[Math.floor(rng.next() * chars.length)]).join('');
}

/**
 * spec: { id, status, when: 'past'|'future'|'now', artist, client, reviewed,
 *         path: how it got there (for cancelled / declined / confirmed) }
 */
function buildBooking(spec, rng, busy) {
  const { artist, client, status } = spec;
  const occasion = rng.pick(artist.doc.occasions);
  // ---- date
  let date;
  for (let tries = 0; tries < 60; tries++) {
    let off;
    if (spec.when === 'past') off = rng.int(-180, -2);
    else if (spec.when === 'future') off = status === 'confirmed' ? rng.int(2, 60) : rng.int(6, 60);
    else off = 0;
    const [h0, h1] = HOURS[occasion];
    date = spec.when === 'now'
      ? new Date(+NOW + (status === 'on_the_way' ? 30 : -30) * MIN)
      : dayAt(off, rng.int(h0, h1), rng.pick([0, 0, 30]));
    const k = `${artist.uid}|${dayKey(date)}`;
    if (!busy.has(k) && !artist.doc.blockedDates.includes(dayKey(date))) { busy.add(k); break; }
  }
  // ---- where
  const area = client.city && artist.doc.areas.includes(client.city) && rng.chance(0.7)
    ? client.city : rng.pick(artist.doc.areas);
  const place = rng.chance(0.4) ? 'venue' : 'home';
  const street = place === 'venue' && VENUES[area]
    ? rng.pick(VENUES[area])
    : `${rng.int(2, 60)} ${rng.pick(STREETS[area])} apt ${rng.int(1, 24)}`;
  const address = `${area} · ${street}`; // area first, as booking_request_screen.dart sends it
  const travelFee = artist.doc.areaFees[area];

  // ---- people + estimate
  const { people, endsAt } = buildPeople(artist, client, occasion, date, rng);
  const byId = new Map(artist.doc.services.map((s) => [s.id, s]));
  let estimateMin = 0, estimateMax = 0;
  for (const p of people) for (const id of p.services) {
    estimateMin += byId.get(id).priceMin;
    estimateMax += Math.max(byId.get(id).priceMin, byId.get(id).priceMax);
  }

  // ---- negotiation path (oldest first)
  const path = spec.path || {
    requested: ['requested'],
    offered: ['requested', 'offered'],
    countered: ['requested', 'offered', 'countered'],
    confirmed: ['requested', 'offered', 'confirmed'],
    on_the_way: ['requested', 'offered', 'confirmed', 'on_the_way'],
    arrived: ['requested', 'offered', 'confirmed', 'on_the_way', 'arrived'],
    completed: ['requested', 'offered', 'confirmed', 'on_the_way', 'arrived', 'completed'],
    declined: ['requested', 'declined'],
    cancelled: ['requested', 'offered', 'cancelled'],
  }[status];
  const pre = path.filter((s) => !['on_the_way', 'arrived', 'completed'].includes(s));
  // Latest pre-occasion event, then walk backwards for the earlier ones.
  const lastPre = spec.when === 'past'
    ? new Date(+date - rng.int(2, 25) * DAY - rng.int(0, 20) * HOUR)
    : minDate(new Date(+NOW - rng.int(1, 40) * HOUR), new Date(+date - 6 * HOUR));
  const times = {};
  let t = +lastPre;
  for (let i = pre.length - 1; i >= 0; i--) {
    times[pre[i]] = new Date(t);
    t -= rng.int(2, 48) * HOUR + rng.int(0, 59) * MIN;
  }
  if (path.includes('on_the_way')) times.on_the_way = new Date(+date - rng.int(35, 75) * MIN);
  if (path.includes('arrived')) times.arrived = new Date(+date - rng.int(3, 15) * MIN);
  if (path.includes('completed')) times.completed = new Date(+endsAt + rng.int(5, 30) * MIN);
  const createdAt = times.requested;

  // ---- money: offers are TOTALS (travel included); price = total − travel
  const offers = [];
  let price = null, clientCounter = null, depositAmount = 0, depositPaid = false;
  const midTotal = travelFee + roundTo(estimateMin + rng.next() * (estimateMax - estimateMin), 50);
  const artistNotes = [null, null, 'Lashes and touch-up kit included.', 'Includes travel and a trial look on WhatsApp.', 'السعر شامل الرموش',
    ...(['North Coast', 'Alexandria'].includes(area) ? ['Prices for the coast include the drive.'] : [])];
  const clientNotes = [null, 'Can we do a little less? 🙏', 'ممكن نقفل على كده؟', 'Budget is tight this month, hope that works.'];
  if (path.includes('offered')) {
    offers.push({ by: 'artist', amount: midTotal, at: ts(times.offered), note: rng.pick(artistNotes) });
    let finalTotal = midTotal;
    if (path.includes('countered')) {
      clientCounter = roundTo(midTotal * (0.82 + rng.next() * 0.1), 50);
      offers.push({ by: 'client', amount: clientCounter, at: ts(times.countered), note: rng.pick(clientNotes) });
      if (path.indexOf('offered2') > 0) {
        finalTotal = roundTo((midTotal + clientCounter) / 2, 50);
        offers.push({ by: 'artist', amount: finalTotal, at: ts(times.offered2), note: 'Meet you in the middle 🤝' });
      }
    }
    price = finalTotal - travelFee;
    if (path.includes('confirmed')) {
      depositPaid = true;
      depositAmount = Math.round(finalTotal * CAT.depositRate); // BookingFlow.deposit
    }
  }
  const statusTimes = {};
  for (const [k, v] of Object.entries(times)) if (k !== 'offered2') statusTimes[k] = ts(v);
  // offered2 is the artist's second offer: the status is "offered" again.
  if (times.offered2) statusTimes.offered = ts(times.offered2);
  const lastEvent = new Date(Math.max(...Object.values(times).map(Number)));

  const doc = {
    clientId: client.uid,
    artistId: artist.uid,
    status,
    occasionType: occasion,
    date: ts(date),
    location: { address, lat: null, lng: null, place },
    people,
    clientName: client.name,
    clientPhotoUrl: null,
    artistName: artist.doc.displayName,
    artistPhotoUrl: null,
    referencePhotoUrl: null,
    styleTags: rng.chance(0.35) ? rng.sample(artist.doc.styleTags, 2) : [],
    notes: rng.pick(NOTES),
    brief: null,
    estimateMin,
    estimateMax,
    price,
    clientCounter,
    offers,
    travelFee,
    depositAmount,
    depositPaid,
    depositReleased: path.includes('arrived'),
    qrCode: qrCode(rng),
    reviewed: false,
    createdAt: ts(createdAt),
    updatedAt: ts(lastEvent),
    statusTimes,
    seed: true,
  };
  if (status === 'cancelled') doc.cancelReason = rng.pick([null, 'The wedding date changed.', 'Found someone closer to the venue.', 'الفرح اتأجل']);
  if (status === 'declined') doc.declineReason = rng.pick([null, 'Sorry, I am fully booked that day.', 'I don\'t travel that far on weekdays.', 'معلش اليوم ده عندي عروسة تانية']);
  // onBookingUpdated copies the exact studio pin once confirmed; a seeded
  // doc is created already confirmed, so the trigger never runs: copy it here.
  if (['confirmed', 'on_the_way', 'arrived', 'completed'].includes(status)) {
    doc.studioLocation = new GEO(artist.exact[0], artist.exact[1]);
  }
  return { id: spec.id, doc, date, lastEvent, artist, client, reviewedWanted: !!spec.reviewed };
}

// ============================================================ build: reviews
function buildReview(b, rng) {
  const roll = rng.next();
  const rating = roll < 0.6 ? 5 : roll < 0.87 ? 4 : roll < 0.97 ? 3 : 2;
  const completed = b.doc.statusTimes.completed.d;
  const createdAt = minDate(new Date(+completed + rng.int(3, 96) * HOUR), new Date(+NOW - HOUR));
  b.doc.reviewed = true;
  if (+createdAt > +b.doc.updatedAt.d) b.doc.updatedAt = ts(createdAt);
  // Exactly what ReviewRepository.submit writes, keyed by booking id.
  return {
    id: b.id,
    doc: {
      bookingId: b.id,
      artistId: b.doc.artistId,
      clientId: b.doc.clientId,
      clientName: b.doc.clientName,
      rating,
      text: rng.chance(0.92) ? rng.pick(REVIEWS[rating]) : '',
      photoUrls: [],
      occasionType: b.doc.occasionType,
      reported: false,
      hidden: false,
      createdAt: ts(createdAt),
      seed: true,
    },
  };
}

// ============================================================ build: chats
function buildChat(b, rng, unread) {
  const script = rng.pick(CHATS);
  const status = b.doc.status;
  let lines = script.slice(0, rng.int(2, script.length));
  if (status === 'requested' && rng.chance(0.5)) {
    // Artist hasn't answered yet: up to 3 client messages (firestore.rules).
    lines = script.filter((l) => l[0] === 'c').slice(0, rng.int(1, 2));
  }
  const first = b.client.name.split(' ')[0];
  const occ = { katb_ketab: 'katb ketab', henna: 'henna night' }[b.doc.occasionType] || b.doc.occasionType;
  const dateTxt = b.date.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', timeZone: 'Africa/Cairo' });
  const cap = minDate(new Date(+NOW - 10 * MIN), new Date(+b.date + 2 * HOUR));
  let t = +b.doc.createdAt.d + rng.int(5, 90) * MIN;
  const msgs = [];
  lines.forEach((l, i) => {
    t = Math.min(t + rng.int(3, 300) * MIN, +cap - (lines.length - i) * MIN);
    const sender = l[0] === 'c' ? b.doc.clientId : b.doc.artistId;
    const text = l[1].replace('{date}', dateTxt).replace('{occasion}', occ).replace('{first}', first);
    msgs.push({ id: `seed_msg_${String(i + 1).padStart(2, '0')}`, doc: { senderId: sender, text, createdAt: ts(t), seed: true } });
  });
  const last = msgs[msgs.length - 1].doc;
  const firstArtist = msgs.findIndex((m) => m.doc.senderId === b.doc.artistId);
  const before = (firstArtist < 0 ? msgs : msgs.slice(0, firstArtist)).filter((m) => m.doc.senderId === b.doc.clientId).length;
  const other = last.senderId === b.doc.clientId ? b.doc.artistId : b.doc.clientId;
  const lastAt = last.createdAt.d;
  Object.assign(b.doc, {
    // ChatRepository._send: the booking keeps a summary of the last message.
    lastMessage: { text: last.text.length > 120 ? `${last.text.slice(0, 120)}…` : last.text, senderId: last.senderId },
    lastMessageAt: ts(lastAt),
    chatRead: {
      [last.senderId]: ts(lastAt),
      [other]: ts(unread ? new Date(+lastAt - rng.int(10, 120) * MIN) : minDate(new Date(+lastAt + rng.int(2, 60) * MIN), NOW)),
    },
    artistReplied: firstArtist >= 0,
    clientMsgsBeforeReply: Math.min(3, before),
  });
  return msgs;
}

// ============================================================ build: all
function build({ withDemo }) {
  const rng = makeRng(RNG_SEED);
  const artists = ARTISTS.map((r) => buildArtist(r, rng, false));
  const clients = CLIENTS.map((name, i) => ({
    uid: `seed_client_${String(i + 1).padStart(2, '0')}`,
    name,
    city: rng.pick(['Maadi', 'Nasr City', 'Heliopolis', 'New Cairo', 'Fifth Settlement', 'Zamalek', 'Mohandessin', 'Dokki', 'Sheikh Zayed', '6th of October', 'Rehab', 'Madinaty', 'Alexandria']),
    lang: rng.chance(0.3) ? 'ar' : 'en',
    createdAt: dayAt(-rng.int(10, 300), rng.int(8, 23)),
  }));

  // Status plan: 74 bookings.
  const plan = [
    ...Array(44).fill({ status: 'completed', when: 'past' }),
    ...Array(3).fill({ status: 'cancelled', when: 'past' }),
    ...Array(3).fill({ status: 'declined', when: 'past' }),
    { status: 'on_the_way', when: 'now' },
    { status: 'arrived', when: 'now' },
    ...Array(8).fill({ status: 'confirmed', when: 'future' }),
    ...Array(5).fill({ status: 'requested', when: 'future' }),
    ...Array(3).fill({ status: 'offered', when: 'future' }),
    ...Array(3).fill({ status: 'countered', when: 'future' }),
    { status: 'declined', when: 'future' },
    ...Array(2).fill({ status: 'cancelled', when: 'future' }),
  ].map((p) => ({ ...p }));
  // Variety in how bookings got to their status.
  const paths = {
    completedCounter: ['requested', 'offered', 'countered', 'offered2', 'confirmed', 'on_the_way', 'arrived', 'completed'],
    confirmedCounter: ['requested', 'offered', 'countered', 'offered2', 'confirmed'],
    cancelledConfirmed: ['requested', 'offered', 'confirmed', 'cancelled'],
    cancelledRequested: ['requested', 'cancelled'],
    declinedCounter: ['requested', 'offered', 'countered', 'declined'],
  };
  let nCompleted = 0, nCancelled = 0, nDeclined = 0, nConfirmed = 0;
  for (const p of plan) {
    if (p.status === 'completed') {
      nCompleted++;
      if (nCompleted % 5 === 0) p.path = paths.completedCounter;
      p.reviewed = nCompleted <= 40;
    }
    if (p.status === 'confirmed' && ++nConfirmed % 3 === 0) p.path = paths.confirmedCounter;
    if (p.status === 'cancelled') p.path = [paths.cancelledConfirmed, paths.cancelledRequested, undefined][nCancelled++ % 3];
    if (p.status === 'declined' && ++nDeclined === 2) p.path = paths.declinedCounter;
  }

  // Spread over artists (each gets 3-8) and clients.
  const busy = new Set();
  const artistOrder = [];
  while (artistOrder.length < plan.length) artistOrder.push(...rng.shuffle(artists));
  const bookings = rng.shuffle(plan).map((p, i) => {
    const artist = artistOrder[i];
    // Clients near the artist's areas are likelier to book her.
    const near = clients.filter((c) => artist.doc.areas.includes(c.city));
    const client = near.length && rng.chance(0.7) ? rng.pick(near) : rng.pick(clients);
    return buildBooking({ ...p, id: `seed_booking_${String(i + 1).padStart(3, '0')}`, artist, client }, rng, busy);
  });

  // ---- demo accounts (separate RNG stream: the base data stays identical)
  let demo = null;
  if (withDemo) {
    const drng = makeRng(RNG_SEED + 1);
    const demoArtist = buildArtist(DEMO_ARTIST, drng, true);
    const demoClient = { uid: 'seed_demo_client', name: 'Demo Client', city: 'Zamalek', lang: 'en', createdAt: dayAt(-120, 18) };
    const specs = [
      // demo client with seed artists
      { status: 'completed', when: 'past', reviewed: true, artist: artists[4], client: demoClient },
      { status: 'completed', when: 'past', reviewed: false, artist: artists[2], client: demoClient },
      { status: 'confirmed', when: 'future', artist: artists[13], client: demoClient },
      { status: 'offered', when: 'future', artist: artists[7], client: demoClient },
      { status: 'requested', when: 'future', artist: artists[9], client: demoClient },
      { status: 'cancelled', when: 'past', artist: artists[1], client: demoClient },
      // demo artist with seed clients
      { status: 'completed', when: 'past', reviewed: true, artist: demoArtist, client: clients[0] },
      { status: 'completed', when: 'past', reviewed: true, artist: demoArtist, client: clients[5] },
      { status: 'completed', when: 'past', reviewed: true, artist: demoArtist, client: clients[11] },
      { status: 'confirmed', when: 'future', artist: demoArtist, client: clients[3] },
      { status: 'requested', when: 'future', artist: demoArtist, client: clients[8] },
      { status: 'countered', when: 'future', artist: demoArtist, client: clients[14] },
      { status: 'declined', when: 'past', artist: demoArtist, client: clients[20] },
      // the two demo accounts together
      { status: 'requested', when: 'future', artist: demoArtist, client: demoClient },
    ];
    const dBookings = specs.map((s, i) => buildBooking({ ...s, id: `seed_demo_booking_${String(i + 1).padStart(2, '0')}` }, drng, busy));
    demo = { artist: demoArtist, client: demoClient, bookings: dBookings, rng: drng };
  }

  // ---- reviews, chats, ratings
  const all = [...bookings, ...(demo ? demo.bookings : [])];
  const reviews = [];
  const messages = {};
  // Base and demo bookings use separate streams, so --with-auth never
  // changes the base documents.
  const finish = (list, crng, isDemo) => {
    for (const b of list) {
      if (b.doc.status === 'completed' && b.reviewedWanted) reviews.push(buildReview(b, crng));
    }
    for (const b of list) {
      const active = !['completed', 'declined', 'cancelled'].includes(b.doc.status);
      if (isDemo || (active ? crng.chance(0.7) : crng.chance(0.2))) {
        messages[b.id] = buildChat(b, crng, active && crng.chance(0.5));
      }
    }
  };
  finish(bookings, makeRng(RNG_SEED + 2), false);
  if (demo) finish(demo.bookings, makeRng(RNG_SEED + 3), true);
  const allArtists = [...artists, ...(demo ? [demo.artist] : [])];
  for (const a of allArtists) {
    const mine = reviews.filter((r) => r.doc.artistId === a.uid && !r.doc.hidden);
    const avg = mine.length ? Math.round((mine.reduce((s, r) => s + r.doc.rating, 0) / mine.length) * 10) / 10 : 0;
    // Same rounding as onReviewWritten in functions/index.js.
    Object.assign(a.doc, { rating: avg, reviewCount: mine.length, ratingAvg: avg, ratingCount: mine.length });
    if (mine.length >= 2) {
      a.doc.reviewSummary = avg >= 4.5
        ? 'Clients praise long-lasting looks, punctuality and a calm, professional manner.'
        : 'Clients like the final looks; a few mention delays or details that differed from their request.';
    }
  }

  // ---- write list
  const writes = [];
  const allClients = [...clients, ...(demo ? [demo.client] : [])];
  allClients.forEach((c, i) => {
    writes.push({ kind: 'user', path: `users/${c.uid}`, data: userDoc('client', c.name, i + 1, c.city, c.createdAt) });
    writes.push({ kind: 'userMeta', path: `users/${c.uid}/private/meta`, data: metaDoc(emailFor(c.uid), c.lang) });
  });
  allArtists.forEach((a, i) => {
    writes.push({ kind: 'user', path: `users/${a.uid}`, data: userDoc('artist', a.personalName, 100 + i, a.home, a.createdAt) });
    writes.push({ kind: 'userMeta', path: `users/${a.uid}/private/meta`, data: metaDoc(emailFor(a.uid), 'en') });
    writes.push({ kind: 'artist', path: `artists/${a.uid}`, data: a.doc });
    // Exactly what artist_onboarding_screen.dart stores (plus the seed flag).
    writes.push({ kind: 'studio', path: `artists/${a.uid}/private/studio`, data: { location: new GEO(a.exact[0], a.exact[1]), updatedAt: a.doc.updatedAt, seed: true } });
  });
  for (const b of all) writes.push({ kind: 'booking', path: `bookings/${b.id}`, data: b.doc });
  for (const r of reviews) writes.push({ kind: 'review', path: `reviews/${r.id}`, data: r.doc });
  for (const [bid, msgs] of Object.entries(messages)) {
    for (const m of msgs) writes.push({ kind: 'message', path: `bookings/${bid}/messages/${m.id}`, data: m.doc });
  }
  return { writes, artists: allArtists, clients: allClients, bookings: all, reviews, messages, demo };
}

function emailFor(uid) {
  if (uid === 'seed_demo_artist') return 'demo.artist@gahza.test';
  if (uid === 'seed_demo_client') return 'demo.client@gahza.test';
  return `${uid.replace(/_/g, '.')}@gahza.test`;
}

// ============================================================ self-checks
function check(data) {
  const errors = [];
  const err = (m) => errors.push(m);
  const PUBLIC_USER = ['uid', 'name', 'role', 'phone', 'photoUrl', 'city', 'createdAt', 'updatedAt'];
  const statuses = ['requested', 'offered', 'countered', 'confirmed', 'on_the_way', 'arrived', 'completed', 'declined', 'cancelled'];
  const ids = new Set();
  for (const w of data.writes) {
    const id = w.path.split('/').pop();
    if (!id.startsWith('seed_') && !['meta', 'studio'].includes(id)) err(`id without seed_: ${w.path}`);
    if (!w.path.split('/').some((s) => s.startsWith('seed_'))) err(`path without seed_: ${w.path}`);
    if (ids.has(w.path)) err(`duplicate ${w.path}`);
    ids.add(w.path);
    if (w.kind === 'user' && Object.keys(w.data).some((k) => !PUBLIC_USER.includes(k))) err(`non-public key in ${w.path}`);
    if (w.kind === 'userMeta' && Object.keys(w.data).some((k) => !['email', 'fcmTokens', 'settings'].includes(k))) err(`bad meta ${w.path}`);
    if (!['user', 'userMeta'].includes(w.kind) && w.data.seed !== true) err(`missing seed flag ${w.path}`);
    if (w.kind === 'user' && !/^01[0125][0-9]{8}$/.test(w.data.phone)) err(`bad phone ${w.path}`);
  }
  for (const a of data.artists) {
    const d = a.doc;
    for (const ar of d.areas) if (!CAT.areas.includes(ar)) err(`${a.uid} unknown area ${ar}`);
    if (Object.keys(d.areaFees).sort().join() !== d.areas.slice().sort().join()) err(`${a.uid} areaFees != areas`);
    if (d.travelFee !== Math.min(...Object.values(d.areaFees))) err(`${a.uid} travelFee`);
    for (const g of [d.location, d.baseLocation]) if (round2(g.lat) !== g.lat || round2(g.lng) !== g.lng) err(`${a.uid} pin not rounded`);
    for (const s of d.services) {
      const keys = Object.keys(s).join();
      if (keys !== 'id,name,category,priceMin,priceMax,minutes,priceFrom,durationMin') err(`${a.uid} service keys ${keys}`);
      if (!CAT.services[s.id] && s.id !== s.name) err(`${a.uid} custom service id != name`);
      if (s.priceMax < s.priceMin) err(`${a.uid} price range ${s.id}`);
      if (s.id === 'bridal_makeup' && (s.priceMin < 3000 || s.priceMax > 12000)) err(`${a.uid} bridal price`);
      if (s.id === 'soiree_makeup' && (s.priceMin < 1000 || s.priceMax > 3000)) err(`${a.uid} soiree price`);
    }
    for (const o of d.occasions) if (!CAT.occasions.includes(o)) err(`${a.uid} occasion ${o}`);
    for (const t of d.styleTags) if (![...CAT.styleTags.makeup, ...CAT.styleTags.hair].includes(t)) err(`${a.uid} tag ${t}`);
    if (Object.values(d.areaFees).some((f) => f < 0 || f > 2500)) err(`${a.uid} fee range`);
    const rs = data.reviews.filter((r) => r.doc.artistId === a.uid);
    if (rs.length !== d.reviewCount) err(`${a.uid} reviewCount`);
  }
  for (const b of data.bookings) {
    const d = b.doc;
    if (!statuses.includes(d.status)) err(`${b.id} status`);
    if (!CAT.occasions.includes(d.occasionType)) err(`${b.id} occasion`);
    if (!d.artistId.startsWith('seed_') || !d.clientId.startsWith('seed_')) err(`${b.id} non-seed party`);
    const area = d.location.address.split(' · ')[0];
    if (!b.artist.doc.areas.includes(area)) err(`${b.id} area ${area}`);
    if (d.travelFee !== b.artist.doc.areaFees[area]) err(`${b.id} travelFee`);
    if (!d.people.length) err(`${b.id} no people`);
    const svcIds = new Set(b.artist.doc.services.map((s) => s.id));
    for (const p of d.people) {
      if (!CAT.roles.includes(p.role)) err(`${b.id} role ${p.role}`);
      if (!p.services.length || p.services.some((s) => !svcIds.has(s))) err(`${b.id} services ${p.services}`);
      if (!/^\d\d:\d\d$/.test(p.time)) err(`${b.id} time`);
    }
    for (const [k, v] of Object.entries(d.statusTimes)) {
      if (!statuses.includes(k)) err(`${b.id} statusTimes key ${k}`);
      if (+v.d > +NOW + 1) err(`${b.id} statusTimes.${k} in the future`);
    }
    if (!d.statusTimes[d.status]) err(`${b.id} no statusTimes for status`);
    if (+d.createdAt.d > +NOW) err(`${b.id} createdAt future`);
    if (b.artist.doc.blockedDates.includes(dayKey(d.date.d)) && !['completed', 'declined', 'cancelled'].includes(d.status)) err(`${b.id} on blocked day`);
    const offered = ['offered', 'confirmed', 'on_the_way', 'arrived', 'completed'].includes(d.status);
    if (offered && !(d.price > 0)) err(`${b.id} price`);
    if (offered && d.offers.at(-1).by !== 'artist') err(`${b.id} last offer`);
    if (offered && d.offers.at(-1).amount !== d.price + d.travelFee) err(`${b.id} price != last offer − travel`);
    if (d.status === 'countered' && (!(d.clientCounter > 0) || d.offers.at(-1).by !== 'client')) err(`${b.id} counter`);
    if (['confirmed', 'on_the_way', 'arrived', 'completed'].includes(d.status)) {
      if (!d.depositPaid || d.depositAmount !== Math.round((d.price + d.travelFee) * CAT.depositRate)) err(`${b.id} deposit`);
      if (!d.studioLocation) err(`${b.id} studioLocation`);
    }
    if (d.reviewed !== data.reviews.some((r) => r.id === b.id)) err(`${b.id} reviewed flag`);
    if (d.estimateMin > d.estimateMax) err(`${b.id} estimate`);
    if (d.clientMsgsBeforeReply > 3) err(`${b.id} msg limit`);
  }
  for (const r of data.reviews) {
    const b = data.bookings.find((x) => x.id === r.id);
    if (!b || b.doc.status !== 'completed') err(`review ${r.id} not on a completed booking`);
    if (b && (b.doc.artistId !== r.doc.artistId || b.doc.clientId !== r.doc.clientId)) err(`review ${r.id} parties`);
    if (!Number.isInteger(r.doc.rating) || r.doc.rating < 1 || r.doc.rating > 5) err(`review ${r.id} rating`);
    if (+r.doc.createdAt.d > +NOW) err(`review ${r.id} future`);
  }
  return errors;
}

// ============================================================ output
function counts(data) {
  const c = {};
  for (const w of data.writes) c[w.kind] = (c[w.kind] || 0) + 1;
  const byStatus = {};
  for (const b of data.bookings) byStatus[b.doc.status] = (byStatus[b.doc.status] || 0) + 1;
  return {
    artists: data.artists.length,
    clients: data.clients.length,
    bookings: data.bookings.length,
    reviews: data.reviews.length,
    chats: Object.keys(data.messages).length,
    messages: c.message || 0,
    documentsTotal: data.writes.length,
    bookingsByStatus: byStatus,
    writesByKind: c,
  };
}

function samples(data) {
  const pick = (kind, pred = () => true) => data.writes.find((w) => w.kind === kind && pred(w));
  return {
    'users (client)': pick('user', (w) => w.data.role === 'client'),
    'users (artist)': pick('user', (w) => w.data.role === 'artist'),
    'users/private/meta': pick('userMeta'),
    artist: pick('artist', (w) => w.data.services.some((s) => s.id === s.name)),
    'artist private/studio': pick('studio'),
    'booking (completed, countered on the way)': pick('booking', (w) => w.data.status === 'completed' && w.data.offers.length === 3 && w.data.lastMessage),
    'booking (countered)': pick('booking', (w) => w.data.status === 'countered'),
    review: pick('review'),
    message: pick('message'),
  };
}

// ============================================================ firestore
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
  fail('firebase-admin not found in functions/node_modules.\n' +
    '      Install the functions dependencies first:  npm ci --prefix functions');
}

function initAdmin(admin) {
  const opts = { projectId };
  // Live project: Application Default Credentials (gcloud auth application-default login).
  if (!EMULATOR) opts.credential = admin.app.applicationDefault();
  return admin.app.initializeApp(opts, 'seed');
}

function toFirestore(v, F) {
  if (v instanceof TS) return F.Timestamp.fromDate(v.d);
  if (v instanceof GEO) return new F.GeoPoint(v.lat, v.lng);
  if (Array.isArray(v)) return v.map((x) => toFirestore(x, F));
  if (v && typeof v === 'object') {
    const o = {};
    for (const [k, x] of Object.entries(v)) o[k] = toFirestore(x, F);
    return o;
  }
  return v;
}

async function ensureDemoAuth(auth, data) {
  const accounts = [
    { uid: 'seed_demo_artist', email: 'demo.artist@gahza.test', displayName: data.demo.artist.personalName },
    { uid: 'seed_demo_client', email: 'demo.client@gahza.test', displayName: data.demo.client.name },
  ];
  for (const a of accounts) {
    let byEmail = null;
    try { byEmail = await auth.getUserByEmail(a.email); } catch (e) { if (e.code !== 'auth/user-not-found') throw e; }
    if (byEmail && byEmail.uid !== a.uid) {
      console.warn(`  ! ${a.email} already belongs to uid ${byEmail.uid}; not touching it.`);
      continue;
    }
    const props = { email: a.email, password: DEMO_PASSWORD, displayName: a.displayName, emailVerified: true, disabled: false };
    try {
      await auth.updateUser(a.uid, props);
      console.log(`  auth: updated ${a.email}`);
    } catch (e) {
      if (e.code !== 'auth/user-not-found') throw e;
      await auth.createUser({ uid: a.uid, ...props });
      console.log(`  auth: created ${a.email}`);
    }
  }
}

async function write(data) {
  const admin = loadAdmin();
  const app = initAdmin(admin);
  const db = admin.firestore.getFirestore(app);
  console.log(`Target: ${EMULATOR ? `EMULATOR ${process.env.FIRESTORE_EMULATOR_HOST}` : 'LIVE'} project ${projectId}`);
  if (WITH_AUTH) await ensureDemoAuth(admin.auth.getAuth(app), data);
  const F = admin.firestore;
  for (let i = 0; i < data.writes.length; i += 400) {
    const batch = db.batch();
    for (const w of data.writes.slice(i, i + 400)) batch.set(db.doc(w.path), toFirestore(w.data, F));
    await batch.commit();
    console.log(`  wrote ${Math.min(i + 400, data.writes.length)}/${data.writes.length}`);
  }
  await app.delete();
}

// ============================================================ main
async function main() {
  const data = build({ withDemo: WITH_AUTH });
  const errors = check(data);
  if (errors.length) fail(`self-check failed:\n  - ${errors.join('\n  - ')}`);
  const summary = counts(data);

  if (flag('--dump')) {
    // Every document as JSON, no network (for diffing / inspection).
    console.log(JSON.stringify(data.writes.map((w) => ({ path: w.path, data: w.data })), null, 1));
    return;
  }
  if (DRY_RUN) {
    console.log(`DRY RUN (no network). Now = ${NOW.toISOString()}, seed = ${RNG_SEED}${WITH_AUTH ? ', with demo accounts' : ''}`);
    console.log('Self-check: OK');
    console.log(JSON.stringify(summary, null, 2));
    for (const [name, w] of Object.entries(samples(data))) {
      if (!w) continue;
      console.log(`\n--- sample ${name}: ${w.path}`);
      console.log(JSON.stringify(w.data, null, 2));
    }
    return;
  }
  if (!EMULATOR && !YES) {
    console.log(JSON.stringify(summary, null, 2));
    console.log(`\nThis would write ${data.writes.length} documents to the LIVE project ${projectId}.`);
    console.log('Re-run with --yes to do it (or --dry-run to inspect samples).');
    return;
  }
  await write(data);
  console.log('Done.');
  console.log(JSON.stringify(summary, null, 2));
  if (WITH_AUTH) console.log(`Demo logins: demo.artist@gahza.test / demo.client@gahza.test, password ${DEMO_PASSWORD}`);
}

main().catch((e) => {
  console.error(e && e.stack ? e.stack : e);
  process.exit(1);
});
