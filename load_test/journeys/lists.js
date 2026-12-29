import http from 'k6/http';
import { check } from 'k6';
import { BASE_URL, visit, think } from '../lib/session.js';

// The heavy lists, each with a filter its model supports. Ransack drops a condition it does not know without
// an error, so a new entry here must be checked to really narrow the list.
const LISTS = [
  { screen: 'capital_commitments', filter: 'q[committed_amount_gt]=1000000' },
  { screen: 'capital_remittances', filter: 'q[status_eq]=Pending' },
  { screen: 'capital_calls', filter: 'q[name_cont]=Call' },
  { screen: 'capital_distributions', filter: 'q[title_cont]=Distribution' },
  { screen: 'capital_distribution_payments', filter: 'q[completed_eq]=true' },
  { screen: 'account_entries', filter: 'q[cumulative_eq]=false' },
  { screen: 'investors', filter: 'q[investor_name_cont]=a' },
  { screen: 'investor_kycs', filter: 'q[verified_eq]=true' },
  { screen: 'portfolio_investments', filter: 'q[quantity_gt]=0' },
  { screen: 'documents', filter: 'q[name_cont]=a' },
];

const TERMS = ['Fund', 'Capital', 'Trust', 'Bharat', 'Call'];

const pick = (list) => list[Math.floor(Math.random() * list.length)];

// Smoke takes every list; a loaded run takes two per loop so loops stay short
function chosen() {
  if (__ENV.PROFILE === 'smoke' || !__ENV.PROFILE) return LISTS;
  return [pick(LISTS), pick(LISTS)];
}

// What a user does on a list: open it, search, filter, sort, page through
export function searchFilterSort(wait) {
  chosen().forEach(({ screen, filter }) => {
    const list = visit(`/${screen}`, screen).doc;
    think(wait);
    visit(`/${screen}?search%5Bvalue%5D=${pick(TERMS)}`, `${screen} search`);
    think(wait);
    visit(`/${screen}?${encodeURI(filter)}`, `${screen} filter`);
    think(wait);
    visit(`/${screen}?q%5Bs%5D=created_at+desc&per_page=50`, `${screen} sort`);
    think(wait);
    // The list's own "page 2" link, present only when there is a second page
    const next = list.find('a[href]').toArray().map((a) => a.attr('href'))
      .find((href) => href.startsWith(`/${screen}?`) && /[?&]page=2\b/.test(href));
    if (next) visit(next, `${screen} page 2`);
    think(wait);
  });
}

export function exports(wait) {
  chosen().forEach(({ screen }) => {
    const res = http.get(`${BASE_URL}/${screen}.xlsx`, {
      tags: { name: `${screen} export` }, responseType: 'none', timeout: '180s',
    });
    check(res, {
      // A refused export redirects to an HTML page with status 200
      // 204: the export was queued as a background job (account entries)
      'page ok': (r) => r.status === 204 || (r.status === 200 && String(r.headers['Content-Type']).includes('spreadsheet')),
    }, { name: `${screen} export` });
    think(wait);
  });
}
