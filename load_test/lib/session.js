import http from 'k6/http';
import { check, fail, sleep } from 'k6';
import { parseHTML } from 'k6/html';
import { Counter } from 'k6/metrics';

// Which program drew each response, from irm-rs's X-Answered-By header (rust or rails)
const answered = new Counter('answered_by');

export const BASE_URL = __ENV.BASE_URL;

// The only places this test may run against. Production is deliberately absent.
// :8002 is irm-rs in front of the local server
const ALLOWED = ['http://127.0.0.1:3002', 'http://127.0.0.1:8002', 'https://dev.altconnects.com'];
if (!ALLOWED.includes(BASE_URL)) {
  throw new Error(`BASE_URL must be one of ${ALLOWED.join(', ')}, got ${BASE_URL}`);
}

// A page that came back is not enough: a signed-out or refused request also returns 200 after a redirect
function healthy(res) {
  return res.status === 200 && !res.url.includes('/users/sign_in') && !String(res.body).includes('Access Denied');
}

export function signIn(user) {
  const form = http.get(`${BASE_URL}/users/sign_in`, { tags: { name: 'sign_in_form' } });
  const token = parseHTML(form.body).find('input[name=authenticity_token]').first().attr('value');
  if (!token) fail(`no CSRF token on the sign-in page (status ${form.status})`);

  const res = http.post(
    `${BASE_URL}/users/sign_in`,
    { authenticity_token: token, 'user[email]': user.email, 'user[password]': user.password },
    { tags: { name: 'sign_in' } },
  );
  if (!check(res, { 'signed in': (r) => r.status === 200 && !r.url.includes('/users/sign_in') })) {
    fail(`sign-in failed for a ${user.persona} user (status ${res.status})`);
  }
}

// Turns a link or attribute on a page into a URL on the target, or null if it points elsewhere
function local(path) {
  if (!path) return null;
  if (path.startsWith('/')) return `${BASE_URL}${path}`;
  return path.startsWith(BASE_URL) ? path : null;
}

// What a browser sends for a page. Without it Rails takes the first format an action lists, which for capital calls
// is the Excel file.
const BROWSER_ACCEPT = 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8';

function get(url, name, headers = {}) {
  const res = http.get(url, { tags: { name }, headers: Object.assign({ Accept: BROWSER_ACCEPT }, headers) });
  check(res, { 'page ok': healthy }, { name });
  if (res.headers['X-Answered-By']) answered.add(1, { by: res.headers['X-Answered-By'], name });
  return res;
}

// One screen view, as the browser makes it: the page, then its lazy turbo frames, then each grid's JSON rows.
// Returns the parsed HTML (doc) so a journey can pick a record, and the response (page) so it can submit a form.
export function visit(path, name) {
  const page = get(`${BASE_URL}${path}`, name);
  const doc = parseHTML(String(page.body));
  const pages = [doc];

  // Lazy frames (dashboard panels, tabs)
  doc.find('turbo-frame[src]').toArray().forEach((frame) => {
    const url = local(frame.attr('src'));
    if (!url) return;
    const res = get(url, `${name} frame:${String(frame.attr('id')).replace(/\d+/g, 'N')}`, { 'Turbo-Frame': frame.attr('id') });
    pages.push(parseHTML(String(res.body)));
  });

  // Grid rows: base_ag_grid.js fetches the table's data-source
  pages.forEach((part) => {
    part.find('[data-source]').toArray().forEach((table) => {
      const url = local(table.attr('data-source'));
      if (url && url.includes('.json')) get(url, `${name} json`, { Accept: 'application/json' });
    });
  });

  return { doc, page: { res: page, doc, parts: pages } };
}

export function think([min, max]) {
  sleep(min + Math.random() * (max - min));
}

// Up to `count` record links of a resource on a list page, in page order
export function recordLinks(doc, resource, count) {
  const pattern = new RegExp(`^/${resource}/\\d+(\\?|$)`);
  const links = doc.find('a[href]').toArray().map((a) => a.attr('href')).filter((href) => pattern.test(href));
  return [...new Set(links.map((href) => href.split('?')[0]))].slice(0, count);
}

// A random record link such as /funds/12 on the page, or null when the page lists none
function pickLink(doc, resource) {
  const pattern = new RegExp(`^/${resource}/\\d+(\\?|$)`);
  const links = doc.find('a[href]').toArray().map((a) => a.attr('href')).filter((href) => pattern.test(href));
  return links.length ? links[Math.floor(Math.random() * links.length)] : null;
}

// Pauses on a list, then opens one of its records. IDs never go into the metric name, so records group per screen.
export function open(doc, resource, wait, prefix = '') {
  think(wait);
  const path = pickLink(doc, resource);
  if (!path) return null;
  const record = visit(path, `${prefix}${resource} record`);
  think(wait);
  return { path: path.split('?')[0], doc: record.doc, page: record.page };
}

export function visitAll(screens, wait, prefix = '') {
  screens.forEach((screen) => {
    visit(`/${screen}`, `${prefix}${screen}`);
    think(wait);
  });
}

// Visits each fund's ledger screens, but only where the fund's own page links to them: not every fund has the ledger on
export function visitLedgerScreens(fundsList, wait) {
  const funds = fundsList.find('a[href]').toArray().map((a) => a.attr('href')).filter((href) => /^\/funds\/\d+(\?|$)/.test(href));
  const seen = {};
  [...new Set(funds)].slice(0, 4).forEach((path) => {
    const links = visit(path, 'funds record').doc.find('a[href]').toArray().map((a) => a.attr('href'));
    ['fund_ledger_journals', 'financial_statements'].forEach((screen) => {
      const link = links.find((href) => href && href.startsWith(`/${screen}?`));
      if (link && !seen[screen]) {
        seen[screen] = true;
        visit(link, screen);
        think(wait);
      }
    });
  });
}
