import { visit, open, visitAll, think } from '../lib/session.js';

// An LP looking at their own money and papers
export function investor(wait) {
  visit('/entities/dashboard', 'lp dashboard');
  think(wait);
  ['capital_commitments', 'capital_remittances', 'documents'].forEach((screen) => open(visit(`/${screen}`, `lp ${screen}`).doc, screen, wait, 'lp '));
  visitAll(['funds', 'capital_distribution_payments', 'investor_kycs'], wait, 'lp ');
}
