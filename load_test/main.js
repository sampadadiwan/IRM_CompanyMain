import http from 'k6/http';
import exec from 'k6/execution';
import { PROFILES } from './profiles.js';
import { signIn, think } from './lib/session.js';
import {
  fundTeamBrowsing, fundOperations, accounting, portfolio, investorRelations, dealsAndSecondaries, compliance,
} from './journeys/fund_team.js';
import { investor } from './journeys/investor.js';
import { admin } from './journeys/admin.js';
import { searchFilterSort, exports } from './journeys/lists.js';
import { writes, jobs, documentGeneration } from './journeys/writes.js';

const profile = PROFILES[__ENV.PROFILE || 'smoke'];
const users = JSON.parse(open(__ENV.USERS_FILE)).users;

// Weight of each journey: its part of the profile's users (design section 6)
const MIX = [
  { share: 20, persona: 'fund_team', run: fundTeamBrowsing },
  { share: 15, persona: 'large_firm', run: fundOperations },
  { share: 10, persona: 'large_firm', run: accounting },
  { share: 10, persona: 'fund_team', run: portfolio },
  { share: 7, persona: 'fund_team', run: investorRelations },
  { share: 4, persona: 'fund_team', run: dealsAndSecondaries },
  { share: 2, persona: 'fund_team', run: compliance },
  { share: 27, persona: 'investor', run: investor },
  { share: 5, persona: 'fund_team', run: admin },
  { share: 20, persona: 'large_firm', run: searchFilterSort },
  { share: 5, persona: 'large_firm', run: exports },
  { share: 5, persona: 'fund_team', run: writes },
  { share: 3, persona: 'fund_team', run: jobs },
  { share: 2, persona: 'fund_team', run: documentGeneration },
];

const TOTAL = MIX.reduce((sum, journey) => sum + journey.share, 0);

// One scenario per journey, so each keeps its own signed-in session. A lone smoke VU walks through all of them once.
const smoke = profile.vus === 1;
const scenarios = smoke
  ? { all: { executor: 'per-vu-iterations', vus: 1, iterations: 1, maxDuration: profile.duration, exec: 'all' } }
  : Object.fromEntries(MIX.map((journey, i) => [`journey_${i}`, {
    executor: 'constant-vus',
    vus: Math.max(1, Math.round((profile.vus * journey.share) / TOTAL)),
    duration: profile.duration,
    exec: 'one',
    env: { JOURNEY: String(i) },
  }]));

export const options = {
  scenarios,
  // Keep cookies between iterations: a user signs in once, not on every loop
  noCookiesReset: true,
  // Without the url tag, record IDs do not create thousands of Prometheus series
  systemTags: ['status', 'method', 'name', 'check', 'scenario', 'expected_response'],
  // ('by' is set by the answered_by counter, not a system tag)
  summaryTrendStats: ['avg', 'p(50)', 'p(95)', 'p(99)', 'max'],
  thresholds: {
    http_req_failed: ['rate<0.01'],
    checks: ['rate>0.99'],
  },
};

function usersFor(persona) {
  const found = users.filter((u) => u.persona === persona);
  if (!found.length) throw new Error(`the users file has no ${persona} user`);
  return found;
}

// Per-VU memory: who this VU is signed in as
let signedInAs = null;

function as(persona) {
  if (signedInAs === persona) return;
  const list = usersFor(persona);
  // Stagger first sign-ins: deployed servers allow 10 sign-ins per 30 seconds from one address
  if (signedInAs === null && !__ENV.BASE_URL.startsWith('http://127.0.0.1')) think([(exec.vu.idInTest - 1) * 4, (exec.vu.idInTest - 1) * 4]);
  signIn(list[(exec.vu.idInTest - 1) % list.length]);
  signedInAs = persona;
}

export function one() {
  const journey = MIX[Number(__ENV.JOURNEY)];
  as(journey.persona);
  journey.run(profile.thinkSeconds);
}

// Smoke: every journey in turn, signing out in between by clearing cookies
export function all() {
  MIX.forEach((journey) => {
    if (signedInAs !== journey.persona) {
      http.cookieJar().clear(__ENV.BASE_URL);
      signedInAs = null;
    }
    as(journey.persona);
    journey.run(profile.thinkSeconds);
  });
}

// Screen-by-screen timings: k6's own summary groups every request together
export function handleSummary(data) {
  return { [`${__ENV.OUT}/summary.json`]: JSON.stringify(data) };
}
