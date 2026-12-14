# QuickBooks Online setup (a portfolio company's books into KPIs)

CapHive reads a portfolio company's QuickBooks Online company each day — the chart of accounts and the Profit and Loss
and Balance Sheet by month for the last three closed months — and sends the figures of the accounts mapped to KPIs
through the KPI import as **unapproved** KPIs. It never writes to QuickBooks.

Design: `openspec/changes/accounting-connectors/` (decisions A1–A3, A7).

## 1. Connect

On the portfolio company's page: **Misc › Connect QuickBooks Online**.

| Way | Who | What happens |
|---|---|---|
| Send a connect link | A company admin types the founder's or CFO's email | They get an email, sign in to Intuit, pick the company and allow CapHive. No CapHive account is needed; the link works once, for 7 days |
| Connect it yourself | An admin who can sign in to the company's QuickBooks | Connect QuickBooks Online › Intuit's sign-in › allow |
| Try a simulated connection | Anyone allowed to use simulators | A simulated company with six accounts and four months of figures |

Intuit names the company on its return (its *realmId*). CapHive accepts only a number there and checks, with the new
token, that it can read that company before it saves anything. A company already connected to another portfolio
company of the firm is refused ("That QuickBooks company is already connected to …").

The region needs CapHive's Intuit app first (`post_deploy_steps/accounting-connectors.md`); until then the card says
"Not set up in this region" and only the simulated connection is offered.

## 2. Map accounts to KPIs

The connection's **Mapping** tab lists the accounts after the first fetch (**Sync now**).

| QuickBooks AccountType | Suggested KPI |
|---|---|
| Income, Other Income | Revenue |
| Cost of Goods Sold | COGS |
| Expense, Other Expense | Operating expenses |
| Bank | Cash (the month-end balance, from the Balance Sheet) |

**Add standard KPIs** creates Revenue, COGS, Gross profit, Operating expenses, Net profit and Cash on a company that
lacks them. **Suggest** proposes; nothing is saved until **Confirm**. Several accounts on one KPI are added up;
an account can be **Ignored**. Sub-accounts are listed by their full name and are their own accounts.

## 3. What arrives

- One KPI import per day with changes, named "QuickBooks Online · <company> · Aug–Oct 2026". Unchanged figures are not
  sent again. The current month is never read.
- An approved figure is never changed; a later correction waits beside it as unapproved.
- The connection's **Activity** tab shows each fetch and links to its import.

## 4. When something goes wrong

| Activity says | Meaning | What to do |
|---|---|---|
| QuickBooks Online refused CapHive's access | The company removed CapHive in QuickBooks, or the authorisation lapsed (Intuit's refresh tokens last about 100 days unused) | **Reconnect** (sign in to the same company) |
| Completed after 2 attempts | Intuit throttled a call; CapHive waited and retried | Nothing |
| QuickBooks refused it: … | Intuit's own message | Check the company in QuickBooks; tell support if it repeats |
