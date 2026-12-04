// The pocket orchard harvest ledger
// Turn a season of picking records into a market report.

const harvests = [
  { day: "2026-08-19", tree: "Discovery", kg: 8.4, bruised: 0.6 },
  { day: "2026-08-23", tree: "Discovery", kg: 6.1, bruised: 0.4 },
  { day: "2026-09-02", tree: "Conference", kg: 5.8, bruised: 0.2 },
  { day: "2026-09-05", tree: "Victoria", kg: 9.2, bruised: 1.4 },
  { day: "2026-09-09", tree: "Victoria", kg: 4.8, bruised: 0.3 },
  { day: "2026-09-14", tree: "Conference", kg: 7.6, bruised: 0.5 },
  { day: "2026-09-20", tree: "James Grieve", kg: 11.2, bruised: 0.8 },
  { day: "2026-09-25", tree: "James Grieve", kg: 6.3, bruised: 0.6 },
];

const kilograms = new Intl.NumberFormat("en", {
  style: "unit",
  unit: "kilogram",
  maximumFractionDigits: 1,
});

function summarize(records) {
  const byTree = new Map();
  for (const { day, tree, kg, bruised } of records) {
    if (!Number.isFinite(kg) || bruised < 0 || bruised > kg) {
      throw new RangeError(`Invalid picking weight for ${tree} on ${day}`);
    }

    const row = byTree.get(tree) ?? {
      tree,
      picks: 0,
      total: 0,
      market: 0,
      kitchen: 0,
      dates: [],
    };

    row.picks += 1;
    row.total += kg;
    row.market += kg - bruised;
    row.kitchen += bruised;
    row.dates.push(day);
    byTree.set(tree, row);
  }
  return [...byTree.values()].sort((a, b) => b.market - a.market);
}

function packCrates(kg, capacity = 4) {
  const full = Math.floor(kg / capacity);
  return { full, loose: kg - full * capacity };
}

function marketReport(records) {
  const lines = ["POCKET ORCHARD", "Autumn picking report", ""];
  for (const tree of summarize(records)) {
    const crates = packCrates(tree.market);
    const [first, ...rest] = [...tree.dates].sort();
    const last = rest.at(-1) ?? first;

    lines.push(
      tree.tree,
      `  Picking window   ${first} to ${last}`,
      `  Fresh fruit      ${kilograms.format(tree.market)}`,
      `  For the kitchen  ${kilograms.format(tree.kitchen)}`,
      `  Packed           ${crates.full} crates + ${kilograms.format(crates.loose)}`,
      "",
    );
  }
  return lines.join("\n");
}

console.log(marketReport(harvests));
