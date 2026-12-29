// How many virtual users, and for how long (docs/engineering/load_test_design.md section 7).
// stress and soak are not built yet.
export const PROFILES = {
  // Every journey once; duration is only the upper limit
  smoke: { vus: 1, duration: '15m', thinkSeconds: [0.2, 0.5] },
  baseline: { vus: 13, duration: '10m', thinkSeconds: [3, 10] },
  load: { vus: 50, duration: '10m', thinkSeconds: [1, 3] },
};
