import http from 'k6/http';
import { check } from 'k6';
import { BASE_URL, visit, open, recordLinks, think } from '../lib/session.js';

// Writes go through the app's own forms, so CSRF, validations and callbacks all run. They sign in as the demo
// firm only, which is in sandbox mode with no integrations.

const today = () => new Date().toISOString().slice(0, 10);
const daysAgo = (days) => new Date(Date.now() - days * 86400000).toISOString().slice(0, 10);

// Posts the first form matching selector with its own fields plus the given ones; false when the page has no such form
function submit(page, selector, fields, name) {
  // The page and its lazy panels: some buttons live in a panel
  const form = page.parts.map((part) => part.find(selector).first()).find((found) => found.size());
  if (!form) {
    check(null, { 'form found': () => false }, { name });
    return false;
  }
  const data = Object.assign(form.serializeObject(), fields);
  // A browser sends nothing for an empty drop-down; the app treats a blank template_id as a real one
  if (!data.template_id) delete data.template_id;
  const res = http.post(`${BASE_URL}${form.attr('action').replace(BASE_URL, '')}`, data, { tags: { name }, timeout: '120s' });
  const body = String(res.body);
  check(res, {
    // A refused save comes back as the form again, or as a redirect to the home page with the reason
    'saved': (r) => r.status === 200 && r.url !== `${BASE_URL}/` && !body.includes('Access Denied') && !body.includes('prohibited this'),
  }, { name });
  return true;
}

export function writes(wait) {
  submit(visit('/tasks/new', 'task form').page, 'form#task_form', { 'task[details]': `Load test ${Date.now()}` }, 'task save');
  think(wait);
  // A note belongs to a record, so it is added from an investor's page
  const investor = open(visit('/investors', 'investors').doc, 'investors', wait);
  // The "New Note" link is in the investor's lazy Notes panel
  const panel = investor && visit(`/notes?owner_id=${investor.path.split('/')[2]}&owner_type=Investor`, 'investor notes');
  const link = panel && panel.doc.find('a[href^="/notes/new?"]').first().attr('href');
  if (link) {
    submit(visit(link, 'note form').page, 'form[action="/notes"]', { 'note[details]': `Load test ${Date.now()}` }, 'note save');
    think(wait);
  }
}

// Each of these queues a background job; the worker's timings are on the Sidekiq panels
export function jobs(wait) {
  const fund = open(visit('/funds', 'funds').doc, 'funds', wait);
  if (fund) {
    const ratios = visit(`${fund.path}/generate_fund_ratios`, 'ratios form').page;
    submit(ratios, `form[action^="${fund.path}/generate_fund_ratios"]`, { end_date: today() }, 'ratios job');
    think(wait);
    const allocate = visit(`${fund.path}/allocate_form`, 'allocation form').page;
    submit(allocate, `form[action="${fund.path}/allocate"]`,
      // The "replace the period's entries?" popup, ticked
      { start_date: daysAgo(90), end_date: today(), confirm_replace_entries: '1' }, 'allocation job');
    think(wait);
  }
  const call = open(visit('/capital_calls', 'capital_calls').doc, 'capital_calls', wait);
  if (call && call.doc.find('#capital_call_generate_remittances_btn').size()) {
    submit(call.page, `form[action="${call.path}/generate_remittances"]`, {}, 'remittances job');
  }
}

// Word templates filled in and converted to PDF, one journey per seeded template type
export function documentGeneration(wait) {
  // Contribution agreement and investor statements, from a commitment whose KYC allows them
  const commitments = recordLinks(visit('/capital_commitments', 'capital_commitments').doc, 'capital_commitments', 8);
  let agreement = false;
  let statements = false;
  commitments.forEach((path) => {
    if (agreement && statements) return;
    const record = visit(path, 'capital_commitments record').page;
    const button = `form[action^="${path}/generate_documentation"]`;
    if (!agreement && record.doc.find(button).size()) {
      agreement = submit(record, button, {}, 'agreement document');
      think(wait);
    }
    if (!statements) {
      const form = visit(`${path}/generate_soa_form`, 'statement form').page;
      // Every statement template the fund has
      const templates = form.doc.find('select[name=template_id] option').toArray().map((o) => o.attr('value')).filter(Boolean);
      templates.forEach((id) => {
        submit(form, `form[action="${path}/generate_soa"]`, { start_date: daysAgo(90), end_date: today(), template_id: id }, 'statement document');
        think(wait);
      });
      statements = templates.length > 0;
    }
  });

  // Drawdown notices: one investor's from a remittance, or a whole call's while it is unapproved
  const remittance = open(visit('/capital_remittances', 'capital_remittances').doc, 'capital_remittances', wait);
  if (remittance && remittance.page.parts.some((part) => part.find(`form[action^="${remittance.path}/generate_docs"]`).size())) {
    submit(remittance.page, `form[action^="${remittance.path}/generate_docs"]`, {}, 'drawdown notice');
  }
  // Only an unapproved call offers the button
  const calls = recordLinks(visit('/capital_calls?q%5Bapproved_eq%5D=false', 'unapproved calls').doc, 'capital_calls', 3);
  calls.some((path) => {
    const call = visit(path, 'capital_calls record').page;
    const button = `form[action^="${path}/generate_docs"]`;
    return call.doc.find(button).size() > 0 && submit(call, button, {}, 'call drawdown notices');
  });
}
