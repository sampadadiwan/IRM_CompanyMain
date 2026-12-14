# Portfolio Company Accounting Integrations (Xero, QuickBooks Online, Zoho Books, Tally)

A portfolio company can connect its own accounting system (Xero, QuickBooks Online, Zoho Books or Tally) so that its monthly figures reach your firm as unapproved KPIs, without the founder filling in a reporting form.

> **Where to find it:** Sidebar → [**Stakeholders → View Stakeholders**](/investors) → open a stakeholder whose category is **Portfolio Company** → **Misc** → **Connect Xero** (or **Connect QuickBooks Online**, **Connect Zoho Books**, **Connect Tally**). To send links to many companies at once, open Company menu (the house icon at the top right) → [**Integrations**](/integration_connections) → the system's card → **Portfolio companies**. You need the company admin role, and CapHive support must have switched Integrations and that system on for your firm.

## Contents

1. [How it works](#how-it-works)
2. [Before you start](#before-you-start)
3. [Connecting a company](#connecting-a-company)
4. [Sending connect links to many companies](#sending-connect-links-to-many-companies)
5. [What the founder sees](#what-the-founder-sees)
6. [Mapping accounts to KPIs](#mapping-accounts-to-kpis)
7. [Which months arrive, and when](#which-months-arrive-and-when)
8. [Approving the figures](#approving-the-figures)
9. [Tally: uploading the export](#tally-uploading-the-export)
10. [When access is lost](#when-access-is-lost)
11. [Frequently Asked Questions](#frequently-asked-questions)
12. [Related Guides](#related-guides)

## How it works

1. You connect a portfolio company's accounting system: either you sign in to it yourself, or you send the company's founder or CFO a **connect link** by email. The founder needs no CapHive account.
2. CapHive reads the company's chart of accounts. Each account appears on the connection's **Mapping** tab.
3. You map each account to one of the company's KPIs (for example, every income account to **Revenue**). Several accounts on one KPI are added together.
4. Every day CapHive reads the last three closed months, adds up each KPI's accounts and sends the figures through the KPI import as **unapproved** KPIs. Tally works the same way, but from an export the company uploads instead of a daily read.
5. You review and approve the figures on the company's KPI reports, exactly as for an uploaded KPI workbook.

CapHive only reads. It never changes anything in the company's books.

| System | How it connects | How often figures arrive | The company's books are called |
|---|---|---|---|
| Xero | Sign in to Xero, then choose the organisation | Daily | Organisation |
| QuickBooks Online | Sign in to Intuit and pick the company | Daily | Company |
| Zoho Books | Sign in to Zoho, then choose the organisation | Daily | Organisation |
| Tally | No sign-in: name the company as it appears in Tally, then upload Tally's XML export | Each time an export is uploaded | Company |

## Before you start

- **Integrations is switched on for your firm**, and the system is ticked for your firm. CapHive support does both. If a system's card on the Integrations page says **Not enabled for your firm**, click **Ask to enable**. If it says **Not set up in this region**, CapHive hasn't registered that system for your region yet.
- **You are a company admin.** The **Connect …** items on the company's **Misc** menu are shown only to company admins of a firm with Integrations on.
- **The stakeholder's category is Portfolio Company.** Other stakeholders have no **Connect …** items.
- **The company has KPIs** to map to. The Mapping tab's **Add standard KPIs** button creates a standard set (Revenue, COGS, Gross profit, Operating expenses, Net profit and Cash) if the company lacks them.
- **You are signed in as yourself.** Connections can't be made, and connect links can't be sent, while CapHive support is signed in as you.

## Connecting a company

Open the portfolio company and choose **Misc** → **Connect Xero** (or the system you want). A dialog opens, titled "Connect *company*'s Xero". If the company already has a connection, the dialog shows it with its health and an **Open** link.

The dialog offers two ways:

- **Send the company a connect link.** Type the founder's or CFO's email and click **Send link**. You see "Connect link sent to … (valid until …)". The link works once, for 7 days.
- **Or connect it yourself.** If you can sign in to the company's books, click **Connect Xero**. Sign in and allow access. If your sign-in can see several organisations, CapHive asks "Which organisation is *company*?": pick one and click **Connect**. You land on the new connection's page with "Xero connected to *organisation*". The connection is named "Xero · *company*".

For Tally, **Or connect it yourself** asks for the company's name exactly as it appears in Tally (Gateway of Tally › company name). Click **Connect Tally**, then upload the export on the connection page (see [Tally: uploading the export](#tally-uploading-the-export)).

One organisation can feed only one portfolio company in your firm. If you try to connect it to a second company you see "That Xero organisation is already connected to *company*."

## Sending connect links to many companies

Company menu → [**Integrations**](/integration_connections) → the system's card → **Portfolio companies** opens "*System* · portfolio companies": every portfolio company, with its status.

| Status | Meaning |
|---|---|
| **Connected** | The company has a live connection to this system |
| **Link opened** | A link was sent and the founder opened it, but hasn't finished connecting |
| **Link sent** | A link was sent and not opened yet |
| **Link expired** | The last link passed its 7 days unused |
| **Not sent** | No link was ever sent |

Click a count at the top to show only those companies. Tick the companies to send to, type each founder's email and click **Send links to selected**. You can send at most 100 at a time, and a new link replaces the company's earlier one. The message says how many were sent, and lists any company that is already connected or has no valid email. Use the system buttons at the top right to switch between systems.

## What the founder sees

The founder receives an email titled "*Your firm* asks *company* to connect Xero". It explains that CapHive only reads monthly profit and loss and bank balances and never changes the books, and gives the date the link expires. For Tally, the email says the link opens a page to upload Tally's export instead.

Opening the link shows a page with a **Connect Xero** button. The founder signs in to their system, allows access and, if they can see several organisations, picks theirs. They see "*company*'s Xero is connected. You can close this page." On your side the connection appears on the company, with **Connected by** set to the admin who sent the link.

If the founder clicks **Cancel** on the system's consent page they see "Connection cancelled. Nothing was saved. You can open the link again to connect." Once the link has been used, or after 7 days, opening it shows "This link has expired. Ask *your firm* for a new one."

## Mapping accounts to KPIs

Open the connection (from the company's **Misc** → **Connect …** dialog → **Open**, or from Integrations → **Connections**) and go to the **Mapping** tab. The accounts appear after the first fetch: click **Sync now** if the list is empty.

- The cards at the top count **Mapped**, **Not mapped** and **Ignored** accounts.
- **Add standard KPIs** adds the standard KPIs the company doesn't have yet. It is shown only while some are missing.
- **Suggest** proposes a KPI for each Not mapped account from its type in the accounting system (income accounts → Revenue, cost of sales → COGS, expenses → Operating expenses, bank accounts → Cash). Untick any that are wrong and click **Confirm selected**. Nothing is saved until you confirm.
- Each row's dropdown maps one account to a KPI, sets it to **Ignore**, or sets it back to **Not mapped**.
- **Copy mapping from…** fills this connection's Not mapped accounts from another connection of the same system in your firm. Accounts are paired by account code, or by name when either has no code, and each KPI by its name on this company. Accounts already mapped or ignored here are left alone. It appears only when another connection of the same system has a mapping.
- The filter above the table shows **All**, **Mapped**, **Not mapped** or **Ignored**.

Bank accounts are read as their month-end balance. Other accounts are read as the month's amount. New accounts created in the accounting system arrive as **Not mapped** and are not counted until you map them.

## Which months arrive, and when

- **Xero, QuickBooks Online and Zoho Books:** once a day CapHive reads the last **three closed months**. The current month is never read, because its figures are still moving. **Sync now** on the connection page reads them at once.
- **Tally:** nothing is read on a schedule. Each upload brings in every closed month in the export (at most the latest 12). **Sync now** applies the latest upload again, for example after you change the mapping.
- Each fetch that has something new creates one KPI import, named for example "Xero · *company* · Aug–Oct 2026". The connection's **Activity** tab shows each fetch, with a **View import** link.
- A figure that equals what CapHive already holds is not sent again, so a day with no change in the books creates no import.

## Approving the figures

Figures arrive as **unapproved** monthly KPIs (tagged Actual) on the company's KPI reports: open the company → **Kpis** → **Kpis**. Approve them as you would after a workbook upload; see the [KPI guide](../kpi_upload_user_guide).

- An **unapproved** value is updated in place when the books change.
- An **approved** value is never changed. If the books later show a different figure, the new figure waits beside the approved one as an unapproved value, for you to approve or reject.
- Dashboards and growth figures use approved values only.

## Tally: uploading the export

TallyPrime keeps the books on the company's own computer, so there is no sign-in. On the connection page, the **Upload Tally's export** card takes the two files Tally writes:

1. In TallyPrime, open the company and press **Alt+E** (Export) › **Masters**. Format: **XML (Data Interchange)**.
2. Press **Alt+E** › **Transactions** › **Day Book**. Set the period from the date the books begin to the last closed month. Format: **XML (Data Interchange)**.
3. Choose both files and click **Upload**.

You see "Export received (2 files). Activity shows the result; new ledgers appear on the Mapping tab." Tally ledgers are suggested by their group (Sales Accounts → Revenue, Purchase Accounts → COGS, Indirect Expenses → Operating expenses, Bank Accounts → Cash). A founder sent a Tally connect link gets the same steps on the link page and uploads there.

An upload is refused, with a message saying why, when the files are not a Tally XML export, when there are more than 3 files or a file is 20 MB or more, when Masters or the Day Book is missing, when the export has only this month's vouchers, or when the export is for a different Tally company than the one connected.

## When access is lost

If the company removes CapHive in its accounting system, or the system stops accepting CapHive's sign-in, the next fetch fails with "Xero refused CapHive's access" (or the system's name). The connection's health becomes **Needs reconnecting**, the page shows a red banner with a **Reconnect** button, and each company admin of your firm receives one email: "Action required: reconnect *your firm*'s Xero connection".

If fetches keep failing for other reasons for 24 hours, the health becomes **Sync failing** and each company admin receives one email: "*Your firm*'s Xero connection is failing". The next successful fetch clears it. Pausing, resuming and disconnecting work as for every connection: see [Integrations](integrations_user_guide).

## Frequently Asked Questions

### Navigation and getting there

**Where do I connect a portfolio company's Xero, QuickBooks or Zoho Books?**
Open the portfolio company from Sidebar → [**Stakeholders → View Stakeholders**](/investors), then choose **Misc** → **Connect Xero** (or **Connect QuickBooks Online**, **Connect Zoho Books**, **Connect Tally**). A dialog offers to send the company a connect link or to connect it yourself.

**Why don't I see Connect Xero on the company's Misc menu?**
The items appear only on a stakeholder whose category is **Portfolio Company**, and only to a company admin of a firm where CapHive support has switched Integrations on. Check the stakeholder's category and your role, or ask CapHive support.

**Where is the list of all portfolio companies and their connection status?**
Company menu (the house icon at the top right) → [**Integrations**](/integration_connections) → the system's card on **Available systems** → **Portfolio companies**. It lists every portfolio company as **Connected**, **Link opened**, **Link sent**, **Link expired** or **Not sent**.

**Where is a company's accounting connection after it is connected?**
Open the company → **Misc** → **Connect Xero** → **Open**, or Company menu → [**Integrations**](/integration_connections) → **Connections** tab. The connection is named "Xero · *company*" and has **Mapping** and **Activity** tabs.

**Where do the imported figures show up?**
On the company's KPI reports: open the company → **Kpis** → **Kpis**. Each fetch also creates a KPI import, linked from the connection's **Activity** tab with **View import**.

### Creating, updating and managing accounting connections

**How do I send a founder a link to connect their company's books?**
Open the company → **Misc** → **Connect Xero**, type the founder's or CFO's email under **Send the company a connect link** and click **Send link**. The link works once, for 7 days, and the founder needs no CapHive account.

**How do I send connect links to many portfolio companies at once?**
Company menu → [**Integrations**](/integration_connections) → the system's card → **Portfolio companies**. Tick the companies, type each founder's email and click **Send links to selected**. Up to 100 links go at a time.

**How do I connect a company's Xero myself, without a link?**
In the **Connect Xero** dialog, under **Or connect it yourself**, click **Connect Xero**, sign in and allow access. If your sign-in sees several organisations, pick the company's and click **Connect**.

**How do I connect a portfolio company that uses Tally?**
Open the company → **Misc** → **Connect Tally**, type the company's name exactly as it appears in Tally and click **Connect Tally**. Then upload Tally's Masters and Day Book XML export on the connection page, or send the founder a link so they upload it.

**How do I map the company's accounts to KPIs?**
On the connection's **Mapping** tab, click **Suggest**, untick wrong suggestions and click **Confirm selected**. Map the rest with each row's dropdown. Several accounts mapped to one KPI are added together.

**What does Add standard KPIs do?**
It adds whichever of Revenue, COGS, Gross profit, Operating expenses, Net profit and Cash the company doesn't have yet, so the accounts have KPIs to map to. Gross profit and Net profit are worked out from the others. The button is shown only while some are missing.

**How do I copy one company's account mapping to another company?**
On the new connection's **Mapping** tab, choose the other connection under **Copy mapping from…** and click **Copy**. Only Not mapped accounts are filled, paired by account code or by name, and each KPI by its name on this company.

**How do I stop an account from counting towards a KPI?**
On the **Mapping** tab, set the account's dropdown to **Ignore**. The next fetch leaves it out. Set it to **Not mapped** to put it back in the list of accounts to decide on.

**How do I fetch the figures now instead of waiting for the daily fetch?**
Click **Sync now** on the connection page. For Tally, **Sync now** applies the latest uploaded export again, which is useful after changing the mapping.

**How do I upload a new Tally export?**
On the Tally connection's page, use the **Upload Tally's export** card: choose the Masters and Day Book XML files and click **Upload**. Each upload is one entry on the **Activity** tab.

**How do I reconnect after the company's system refused access?**
Click **Reconnect** in the red banner on the connection page, sign in and allow the same organisation. You see "Xero reconnected" and fetches start again. Signing in with a login that can't see that organisation changes nothing.

### Why use accounting integrations

**Why connect a portfolio company's accounting system instead of collecting KPI workbooks?**
The figures come straight from the company's books every day, so the founder doesn't fill in a reporting form and you don't wait for one. You still review and approve every figure before it counts.

**Why does CapHive ask the founder to connect rather than asking for their password?**
The founder signs in to their own system and allows read access. CapHive never sees their password, it can only read reports and the chart of accounts, and the founder can remove it in their system at any time.

**Why do I need to map accounts to KPIs?**
Every company's chart of accounts is different. The mapping says which accounts make up each KPI, so Revenue, COGS and the others mean the same thing across your portfolio.

**Why are the imported figures unapproved?**
So that nothing from a company's books reaches dashboards or reports until someone at your firm has checked it. It works exactly like a KPI workbook upload.

### What happens when I …

**What happens when I send a connect link?**
The email goes to the address you typed, titled "*Your firm* asks *company* to connect Xero". If your firm's entity setting **Sandbox** is on, it goes to the firm's sandbox addresses instead. The link works once, for 7 days, and sending a new one replaces the earlier link.

**What happens when the founder connects through the link?**
They sign in, allow access and pick their organisation, then see "*company*'s Xero is connected. You can close this page." The connection appears on the company with **Connected by** set to the admin who sent the link, and the first fetch brings in the accounts.

**What happens when the founder cancels on the consent page?**
They see "Connection cancelled. Nothing was saved. You can open the link again to connect." The link still works until it is used or expires.

**What happens every day after a company is connected?**
CapHive reads the last three closed months, refreshes the list of accounts on the Mapping tab and sends each mapped KPI's monthly total through the KPI import as unapproved values. A day with no change creates no import. Tally is read only when an export is uploaded.

**What happens to an approved KPI when the company changes its books?**
The approved value is never changed. The new figure waits beside it as an unapproved value, for you to approve or reject. An unapproved value is simply updated.

**What happens when the company adds a new account in its books?**
It appears on the **Mapping** tab as **Not mapped**, with its latest month's amount. It doesn't count towards any KPI until you map it.

**What happens when the company removes CapHive from its accounting system?**
The next fetch fails with "Xero refused CapHive's access". The health becomes **Needs reconnecting** and each company admin of your firm gets one email, "Action required: reconnect *your firm*'s Xero connection". Nothing is fetched until someone clicks **Reconnect**.

**What happens when I disconnect a company's accounting connection?**
CapHive asks the system to revoke its access, deletes what it stored and stops fetching. KPIs already imported, and the connection's Activity history, are kept. You can connect again at any time.

**What happens when I upload a Tally export?**
CapHive checks the files and reads every closed month in them (at most the latest 12). The ledgers appear on the **Mapping** tab, the mapped KPIs go through the KPI import as unapproved values, and the **Activity** tab shows the result.

### Troubleshooting and edge cases

**Why is the Mapping tab empty?**
The accounts arrive with the first fetch. Click **Sync now** and open the tab again. For Tally, the ledgers appear after the first export upload.

**Why did no figures arrive although the company is connected?**
Only mapped accounts are sent. Map the accounts on the **Mapping** tab, then click **Sync now**. Also check the company has KPIs: **Add standard KPIs** creates them.

**Why don't I see this month's figures?**
The current month is never read, because its figures are still changing. A month arrives on the first fetch after it closes.

**Why does it say "That Xero organisation is already connected to …"?**
One organisation can feed only one portfolio company in your firm. Disconnect it from the other company first, or connect the right organisation.

**Why does the Xero card say Not enabled for your firm?**
CapHive switches each system on per firm. Click **Ask to enable** on the card, or ask CapHive support. Until then no real connection can be made.

**Why does the card say Not set up in this region?**
CapHive hasn't registered that accounting system for your region's servers yet. Ask CapHive support.

**Why does it say "Connections can't be made while CapHive support is signed in as you"?**
Connecting and sending connect links need you to be signed in yourself, not through CapHive support's sign-in-as. Sign in directly and try again.

**Why does the founder see "This link has expired"?**
A connect link works once and for 7 days. Send a new one from the company's **Misc** → **Connect Xero** dialog or from the **Portfolio companies** page.

**Why was the Tally upload refused?**
The message says why: the files aren't a Tally XML export, there are more than 3 files or one is 20 MB or more, Masters or the Day Book is missing, the export has only this month's vouchers, or it is for a different Tally company than the one connected.

**Why does Activity say "Reconnect Xero: no one to run the import as"?**
The KPI import runs as the user who made the connection, and that user is no longer active. Click **Reconnect** as a current company admin.

**Why does Activity show Skipped "Xero API limit low"?**
Xero allows each organisation a fixed number of calls a day. When less than a tenth is left, CapHive skips the fetch and tries again the next day.

**Why does a copied mapping say some accounts were not copied?**
Those accounts' KPIs don't exist on this company by the same name. Add the KPIs (for example with **Add standard KPIs**) and copy again, or map those accounts by hand.

## Related Guides

- [Integrations](integrations_user_guide) — the Integrations page, health, Activity, pause and disconnect for every connection
- [Xero fund books](fund_books_xero_user_guide) — connecting a fund's own books to Xero, both ways
- [KPI management and workbook upload](../kpi_upload_user_guide) — KPI reports, staging and approving figures
- [KPI parent and child mapping](../kpi_parent_child_mapping_user_guide) — how KPIs relate across levels
- [Portfolio investments](../portfolio_investments_user_guide) — the portfolio companies these figures belong to
- [Stakeholders](../investors_user_guide) — the stakeholder page and its Misc menu
