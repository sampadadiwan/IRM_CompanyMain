# Zoho Books setup (a portfolio company's books into KPIs)

CapHive reads a portfolio company's Zoho Books organisation each day — the chart of accounts and, for each of the last
three closed months, the profit and loss and the month-end balance sheet — and sends the figures of the accounts mapped
to KPIs through the KPI import as **unapproved** KPIs. It only asks Zoho for read access (settings, accountant and
reports) and never writes to Zoho Books.

Design: `openspec/changes/accounting-connectors/` (decisions A4–A7).

## 1. Connect

On the portfolio company's page: **Misc › Connect Zoho Books** — send the founder a connect link, connect it yourself,
or try a simulated connection (as for Xero).

- **Any data centre.** CapHive's Zoho client is registered in India (`accounts.zoho.in`) with multi-DC on. A founder
  whose Zoho account is in the US, EU, Australia, Japan, Canada, Saudi Arabia or the UK is sent to their own data centre;
  Zoho tells CapHive which one, and CapHive talks only to Zoho's own servers for it.
- **Organisations.** If the sign-in sees several organisations, the founder (or admin) picks one. An organisation
  already connected to another portfolio company of the firm is refused.

Until the region has CapHive's Zoho client (`post_deploy_steps/accounting-connectors.md`) the card says "Not set up in
this region" and only the simulated connection is offered.

## 2. Map accounts to KPIs

After the first **Sync now**, the **Mapping** tab lists the chart of accounts.

| Zoho account type | Suggested KPI |
|---|---|
| income, other_income | Revenue |
| cost_of_goods_sold | COGS |
| expense, other_expense | Operating expenses |
| bank, cash | Cash (month-end balance) |

**Add standard KPIs**, **Suggest**, **Confirm**, **Ignore** work as for Xero.

## 3. What arrives

One KPI import per day with changes ("Zoho Books · <company> · Aug–Oct 2026"), accrual basis, closed months only.
Approved figures are never changed; corrections wait as unapproved.

## 4. When something goes wrong

| Activity says | Meaning | What to do |
|---|---|---|
| Zoho Books refused CapHive's access | CapHive was removed in Zoho (Accounts › Connected apps), or the renewal no longer works | **Reconnect** |
| Completed after 2 attempts | Zoho's per-minute limit; CapHive waited and retried | Nothing |
| Zoho Books refused it: … | Zoho's own message (for example the organisation was deleted) | Check the organisation in Zoho Books |
