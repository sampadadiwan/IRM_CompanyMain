# Post-deploy steps — debt-fund-management

Loans for closed-ended debt funds. It ships dark behind two switches: the firm permission `enable_debt_funds` (CapHive
support), then **Loans** on each fund (`enable_loans`, set by the firm in the fund's **Features**). Both are off
everywhere, so no firm sees a change until support switches the first one on. The one exception to check is
`loan-ratio-label` below. Design: `openspec/changes/debt-fund-management/design.md` (Post-deploy steps); user guide:
`docs/user_guides/managing_loans_user_guide.md`.

What the deploy does by itself:

- **Migrations** (seven, `20261226100000` to `20261230100000`): new tables for loans, receipts, credit decisions,
  period closes, the fund's own borrowing and loans described in words. They run with the deploy; no backfill.
- **Schedule:** adds one job, `LoanDailyJob`, on the `low` queue. India: 01:30 UTC (07:00 IST). US: 11:00 UTC
  (07:00 Eastern in summer, 06:00 in winter). It skips every firm without the permission or without loans.

India and the US are independent environments: run each `production` step separately in each, and never copy a value,
firm or result between them.

**To turn it off:** for one fund, switch off **Loans** in its **Features**; for a whole firm, untick
**Enable Debt Funds** at `/admin/entities`. The screens and the morning email stop. Loans, and the purchases, sales and
income they made, are kept, and those entries stay locked until it is switched back on. Don't roll the migrations back
once a firm has loans: that would delete them.

## all

### migrations-and-schedule — Check the migrations and the morning job
```
bin/rails runner 'puts ActiveRecord::Base.connection_pool.migration_context.needs_migration? ? "PENDING" : "migrated"'
bin/rails runner 'job = Sidekiq::Cron::Job.find("LoanDailyJob"); puts job ? "#{job.cron} #{job.status}" : "MISSING"'
```
Read only. Done when the first prints `migrated`, and the second prints `30 1 * * * enabled` in India or
`0 11 * * * enabled` in the US.

### debt-funds-off-check — Confirm debt funds are off for every firm
```
bin/rails runner 'puts Entity.where_permissions("enable_debt_funds").count'
```
Read only. Done when it prints 0. A firm already switched on in this environment on purpose is fine: note its id.

### loan-ratio-label — Look for existing ratios already called "Loan ratio"
Fund ratios whose label is exactly **Loan ratio** are now hidden from investors, advisors, relationship managers and
generated documents, for every firm, whether or not it uses loans. Check that none existed before:
```
bin/rails runner 'puts FundRatio.where(label: DebtRatioDefinitions::LABEL).unscope(:order).group(:entity_id, :fund_id).count.inspect'
```
Read only. Run it before any firm is switched on, since switching on creates such ratios. Done when it prints `{}`.
Otherwise don't change anything: send the entity and fund ids to the product owner, who agrees a new label with that
firm.

### guide-faqs — Refresh the user guide FAQs
```
bin/rails guide_faqs:import_markdown REFRESH=1
bin/rails guide_search:reindex
```
Done when the FAQ Manager lists "How do I turn on loans for a debt fund (private credit fund)?", or skipped with the
reason.

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/debt-fund-management/qa-checklist.md` on the staging build and record the sign-off. Done when its
sign-off table is filled.

## production_in

### enable-pilot-firm-in — Switch on loans for the India pilot firm
When product names an India pilot firm, and after `loan-ratio-label` is done here:

1. `/admin/entities` › the firm › Edit › Permissions › tick **Enable Debt Funds**, for that firm only.
2. Ask the firm to edit its closed-ended debt fund, go to **Features** and switch on **Loans**.
3. Check that someone at the firm has the **Approver** role and edit access to the fund (otherwise nothing can be
   approved), and that staff are tagged **FundOps** or **FundAccounting** (otherwise nobody gets the morning summary).

Done when the fund shows **Portfolio ▾ → Loans**. Skip with a reason until an India pilot firm is named.

### loan-setup-agent-in — Set up the Loan Setup agent for the India pilot firm
After `enable-pilot-firm-in`, and only if the firm agrees that loan descriptions and term sheets go to its AI provider:

1. `/admin/entities` › the firm › Edit › Support agents › tick **Loan Setup Agent**.
2. Ask the firm's company admin to open **Company menu → Agents** and click **Setup All Agents**. It adds **Loan Setup**,
   switched off, and is safe to run again.
3. The admin then opens **Loan Setup**, clicks **Edit**, checks the AI model, switches on **Enabled** and saves.

Done when **Describe in words** shows on the **Terms** step of **Add loan**, and Security Events lists "Loan agent
switched on". Skip with a reason if the firm doesn't want it.

### loan-agents-in — Set up the other loan agents for the India pilot firm
After `enable-pilot-firm-in`, for each agent the firm wants, and only if it agrees that what the agent reads goes to its AI
provider (bank texts without amounts, a loan's document, or the review's figures):

1. `/admin/entities` › the firm › Edit › Support agents › tick **Loan Receipts Agent**, **Loan Covenants Agent** or
   **Loan Review Agent**.
2. Ask the firm's company admin to open **Company menu → Agents** and click **Setup All Agents**. It adds the three,
   switched off, and is safe to run again.
3. The admin opens each one, clicks **Edit**, checks the AI model, switches on **Enabled** and saves. For **Loan Review**,
   the admin also switches on the weekly run on the **Schedule** tab (Mondays 07:00 India time).

Done when **Dues** shows **Read bank statement**, a loan's **Credit** tab shows **Read a document**, and **Run Now** on
**Loan Review** puts a **Review of** link on the loans **Overview**. Skip with a reason if the firm doesn't want them.

## production_us

### enable-pilot-firm-us — Switch on loans for the US pilot firm
When product names a US pilot firm, and after `loan-ratio-label` is done here:

1. On the US site, `/admin/entities` › the firm › Edit › Permissions › tick **Enable Debt Funds**, for that firm only.
2. Ask the firm to edit its closed-ended debt fund, go to **Features** and switch on **Loans**.
3. Check that someone at the firm has the **Approver** role and edit access to the fund (otherwise nothing can be
   approved), and that staff are tagged **FundOps** or **FundAccounting** (otherwise nobody gets the morning summary).

Done when the fund shows **Portfolio ▾ → Loans**. Skip with a reason until a US pilot firm is named.

### loan-setup-agent-us — Set up the Loan Setup agent for the US pilot firm
After `enable-pilot-firm-us`, and only if the firm agrees that loan descriptions and term sheets go to its AI provider:

1. `/admin/entities` › the firm › Edit › Support agents › tick **Loan Setup Agent**.
2. Ask the firm's company admin to open **Company menu → Agents** and click **Setup All Agents**. It adds **Loan Setup**,
   switched off, and is safe to run again.
3. The admin then opens **Loan Setup**, clicks **Edit**, checks the AI model, switches on **Enabled** and saves.

Done when **Describe in words** shows on the **Terms** step of **Add loan**, and Security Events lists "Loan agent
switched on". Skip with a reason if the firm doesn't want it.

### loan-agents-us — Set up the other loan agents for the US pilot firm
After `enable-pilot-firm-us`, for each agent the firm wants, and only if it agrees that what the agent reads goes to its AI
provider (bank texts without amounts, a loan's document, or the review's figures):

1. `/admin/entities` › the firm › Edit › Support agents › tick **Loan Receipts Agent**, **Loan Covenants Agent** or
   **Loan Review Agent**.
2. Ask the firm's company admin to open **Company menu → Agents** and click **Setup All Agents**. It adds the three,
   switched off, and is safe to run again.
3. The admin opens each one, clicks **Edit**, checks the AI model, switches on **Enabled** and saves. For **Loan Review**,
   the admin also switches on the weekly run on the **Schedule** tab (Mondays 07:00 India time; choose a US time zone).

Done when **Dues** shows **Read bank statement**, a loan's **Credit** tab shows **Read a document**, and **Run Now** on
**Loan Review** puts a **Review of** link on the loans **Overview**. Skip with a reason if the firm doesn't want them.
