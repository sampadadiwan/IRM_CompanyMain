import { visit, open, visitAll, visitLedgerScreens, think } from '../lib/session.js';

// Everyday browsing: dashboard, funds, one fund and that fund's lists
export function fundTeamBrowsing(wait) {
  visit('/entities/dashboard', 'dashboard');
  think(wait);
  const fund = open(visit('/funds', 'funds').doc, 'funds', wait);
  if (fund) {
    const id = fund.path.split('/')[2];
    ['capital_commitments', 'capital_calls', 'capital_distributions', 'fund_units', 'fund_ratios'].forEach((screen) => {
      visit(`/${screen}?fund_id=${id}`, `fund ${screen}`);
      think(wait);
    });
  }
}

// Money in and out: each list, then one of its records
export function fundOperations(wait) {
  ['capital_commitments', 'capital_calls', 'capital_remittances', 'capital_distributions', 'capital_distribution_payments']
    .forEach((screen) => open(visit(`/${screen}`, screen).doc, screen, wait));
}

// The books: the screens that read the most data
export function accounting(wait) {
  visitAll(['account_entries', 'fund_formulas', 'fund_ratios', 'exchange_rates'], wait);
  visitLedgerScreens(visit('/funds', 'funds').doc, wait);
}

export function portfolio(wait) {
  ['portfolio_investments', 'aggregate_portfolio_investments', 'kpi_reports', 'investment_instruments', 'valuations']
    .forEach((screen) => open(visit(`/${screen}`, screen).doc, screen, wait));
  visitAll(['kpis', 'fund_scenarios'], wait);
}

export function investorRelations(wait) {
  ['investors', 'investor_kycs', 'documents'].forEach((screen) => open(visit(`/${screen}`, screen).doc, screen, wait));
  visitAll(['folders', 'investor_accesses', 'investor_notices', 'side_letters'], wait);
}

export function dealsAndSecondaries(wait) {
  ['deals', 'secondary_sales', 'investment_opportunities'].forEach((screen) => open(visit(`/${screen}`, screen).doc, screen, wait));
  visitAll(['offers', 'interests', 'expression_of_interests'], wait);
}

export function compliance(wait) {
  visitAll(['compliance', 'compliance/duties', 'compliance/register', 'compliance/requests'], wait);
}
