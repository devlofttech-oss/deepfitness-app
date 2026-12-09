/**
 * Seeds `config/gym` and `config/faq` for the Deep Fitness member app.
 *
 * Usage:
 *   node functions/tools/seed-gym-config.js --emulator --dry-run
 *   node functions/tools/seed-gym-config.js --emulator
 */

"use strict";

const admin = require("firebase-admin");

const PROJECT_ID = "deepfitess-app";

const GYM_INFO = {
  name: "Deep Fitness",
  headline: "Deep Fitness Mysore",
  address: "Saraswathipuram, Mysuru 570009",
  lat: 12.3016,
  lng: 76.6335,
  mapsUrl:
    "https://www.google.com/maps/search/?api=1&query=Deep+Fitness+Saraswathipuram+Mysuru+570009",
  phone: "+91 821 000 0000",
  whatsapp: "+91 821 000 0000",
  holidayHours: "7:00 AM – 11:00 AM",
  hours: [
    {
      day: "Monday – Friday",
      time: "5:00 AM – 10:00 PM",
      days: [1, 2, 3, 4, 5],
      openMinutes: 300,
      closeMinutes: 1320,
      isHoliday: false,
    },
    {
      day: "Saturday",
      time: "6:00 AM – 9:00 PM",
      days: [6],
      openMinutes: 360,
      closeMinutes: 1260,
      isHoliday: false,
    },
    {
      day: "Sunday",
      time: "7:00 AM – 1:00 PM",
      days: [7],
      openMinutes: 420,
      closeMinutes: 780,
      isHoliday: false,
    },
    {
      day: "Public holidays",
      time: "7:00 AM – 11:00 AM",
      days: [],
      openMinutes: 420,
      closeMinutes: 660,
      isHoliday: true,
    },
  ],
};

const FAQ_ITEMS = [
  {
    order: 1,
    question: "How do I book a group class?",
    answer:
      "Open Classes, pick the day, then tap the session. One tap books you. If it is full you join the waitlist and move up automatically when someone cancels.",
  },
  {
    order: 2,
    question: "What happens if I cancel a booking?",
    answer:
      "Cancel any time before the class starts. Your slot is released straight away and the first person on the waitlist is moved in and notified.",
  },
  {
    order: 3,
    question: "Why can I not book anything?",
    answer:
      "Booking locks when a membership lapses. Renew at the front desk and it unlocks within a minute.",
  },
  {
    order: 4,
    question: "My trainer has not assigned a plan",
    answer:
      "Plans are built and assigned by your trainer. Message them from your profile if nothing has appeared after your induction.",
  },
  {
    order: 5,
    question: "Can I use the app without the gym?",
    answer:
      "Yes. On-demand class videos are free to every member, and you can log weight and photos from anywhere.",
  },
  {
    order: 6,
    question: "How is my BMI worked out?",
    answer:
      "From the height and weight on your profile. Update either one in edit profile and it recalculates immediately.",
  },
];

function parseArgs(argv) {
  return {
    emulator: argv.includes("--emulator"),
    dryRun: argv.includes("--dry-run"),
  };
}

function initDb(useEmulator) {
  if (useEmulator && !process.env.FIRESTORE_EMULATOR_HOST) {
    process.env.FIRESTORE_EMULATOR_HOST = "127.0.0.1:8080";
  }
  if (!admin.apps.length) {
    admin.initializeApp({ projectId: PROJECT_ID });
  }
  return admin.firestore();
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  if (opts.dryRun) {
    console.log("[dry-run] Would write config/gym and config/faq:");
    console.log(JSON.stringify({ gym: GYM_INFO, faq: { items: FAQ_ITEMS } }, null, 2));
    return;
  }

  const db = initDb(opts.emulator);
  const ts = admin.firestore.FieldValue.serverTimestamp();
  const batch = db.batch();

  batch.set(
    db.collection("config").doc("gym"),
    { ...GYM_INFO, updatedAt: ts },
    { merge: true }
  );
  batch.set(
    db.collection("config").doc("faq"),
    { items: FAQ_ITEMS, updatedAt: ts },
    { merge: true }
  );

  await batch.commit();
  console.log(
    `Seeded config/gym (${GYM_INFO.hours.length} hours entries) and config/faq (${FAQ_ITEMS.length} FAQs).`
  );
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
