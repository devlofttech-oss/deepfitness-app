// Run with: node --test functions/tools/import-exercises.test.js
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const { displayNames, sentence } = require("./import-exercises");

test("names are sentence case", () => {
  assert.equal(sentence("dumbbell hammer curl"), "Dumbbell hammer curl");
  assert.equal(sentence("  "), "");
});

test("a name used once is left alone", () => {
  const names = displayNames([{ id: "1", name: "plank", sourceSet: "100workouts" }]);
  assert.equal(names.get("1"), "Plank");
});

test("a repeated name keeps the plain form for the grey-shirt model", () => {
  const names = displayNames([
    { id: "1281", name: "dumbbell hammer curl", sourceSet: "100femalegym" },
    { id: "0149", name: "dumbbell hammer curl", sourceSet: "200workouts" },
    { id: "0016", name: "dumbbell hammer curl", sourceSet: "100gymworkouts" },
  ]);
  assert.equal(names.get("0016"), "Dumbbell hammer curl");
  assert.equal(names.get("1281"), "Dumbbell hammer curl (female)");
  assert.equal(names.get("0149"), "Dumbbell hammer curl (muscular)");
});

test("the same model twice is numbered inside the brackets", () => {
  const names = displayNames([
    { id: "a", name: "lat pulldown", sourceSet: "100femalegym" },
    { id: "b", name: "lat pulldown", sourceSet: "200femalegym" },
    { id: "c", name: "pull up", sourceSet: "100gymworkouts" },
    { id: "d", name: "pull up", sourceSet: "100workouts" },
  ]);
  // Only female versions exist, so one of them takes the plain name.
  assert.deepEqual(
    [names.get("a"), names.get("b")].sort(),
    ["Lat pulldown", "Lat pulldown (female)"],
  );
  assert.equal(names.get("c"), "Pull up");
  assert.equal(names.get("d"), "Pull up (2)");
});

test("every one of a large set gets a distinct name", () => {
  const entries = [];
  for (let i = 0; i < 5; i++) {
    entries.push({ id: `f${i}`, name: "squat", sourceSet: "200femalegym" });
    entries.push({ id: `m${i}`, name: "squat", sourceSet: "130malegym" });
  }
  entries.push({ id: "x", name: "squat (female)", sourceSet: "100workouts" });
  const names = displayNames(entries);
  const values = [...names.values()].map((n) => n.toLowerCase());
  assert.equal(names.size, entries.length);
  assert.equal(new Set(values).size, entries.length);
});
