# Accounting Connectors: QuickBooks Online, Zoho Books and Tally — Business Rules

> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Tasks](tasks.md)

## How to read this

- **QB** QuickBooks Online, **ZB** Zoho Books, **TA** Tally, **S** security, **SH** showcase. Spec short names:
  **QBO** integrations/quickbooks, **ZOH** integrations/zoho-books, **TAL** integrations/tally, **SHW** integrations/showcase.
- Every scenario runs the real connector against its simulated system, except QB2 and ZB2 (real hosts stubbed).
- Each ID has exactly one scenario, marked `# <ID> — ` in its feature file.

## 1. Shared setup

| Record | Name | Key data |
|---|---|---|
| Entity | Alpha Capital | Integrations on; today Nov 20, 2026 (closed months Aug, Sep, Oct 2026) |
| User | Meera Shah | Alpha, company admin |
| Portfolio companies | Rhea Tech, Orbit Labs | Rhea Tech has KPIs Revenue, COGS, Operating expenses, Cash where a scenario says so |
| Shared amounts | the same in every month | Sales 1,190,000; other income 50,000; COGS 410,000; salaries 320,000; travel 45,000; bank 5,800,000 → Revenue 1,240,000, Operating expenses 365,000, Cash 5,800,000 |
| Simulated QuickBooks | "Simulated QuickBooks company" | accounts 4000 Sales, 4100 Other income, 5000 Cost of goods sold, 6000 Payroll expenses, 6100 Travel, 1000 Checking (Bank) |
| Simulated Zoho Books | "Simulated Zoho organisation" (+ "Simulated Zoho holdings") | 4000 Sales, 4100 Other Charges, 5000 Cost of Goods Sold, 6000 Salaries and Employee Wages, 6100 Travel Expense, 1000 HDFC Current Account (bank) |
| Simulated Tally | "Simulated Tally company" | ledgers Sales, Interest Received, Purchases, Salaries, Travelling Expenses (group Office Expenses › Indirect Expenses), HDFC Bank, Suspense A/c |

## 2. QuickBooks Online

Feature: `features/integrations/quickbooks.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| QB1 | Founder connects through a link | A simulated link sent to kiran@rheatech.in | The founder allows "Simulated QuickBooks company" | "Rhea Tech's QuickBooks Online is connected…"; connection via the link; link used | QBO: Connect | quickbooks |
| QB2 | Admin connects directly | Intuit grants realm 9130349584835216 "Rhea Tech Pvt Ltd" (stubbed) | Meera connects | Connection to "Rhea Tech Pvt Ltd", connected by Meera, reading `quickbooks.api.intuit.com` | QBO: Connect | quickbooks |
| QB3 | Three closed months | Shared amounts, a first fetch | Suggest (6), Confirm, fetch | Import "QuickBooks Online · Rhea Tech · Aug–Oct 2026", 12 rows; Revenue 1,240,000, Cash 5,800,000 unapproved; no Nov report | QBO: Monthly figures, Mapping suggestions | quickbooks |
| QB4 | Correction after approval | Oct approved | Sales for Oct changed to 1,240,000; fetch | Import "… · Oct 2026" 1 row; Revenue 1,240,000 approved and 1,290,000 unapproved | QBO: Monthly figures | quickbooks |
| QB5 | Renewal stores the rotated token | The session expired | Fetch | Token endpoint called once; refresh token rotated; Completed | QBO: Sign-in kept | quickbooks |
| QB6 | Nested report rows | — | A P&L with parent 10 (700), sub-account 11 (300) and totals is parsed | 10 → 700, 11 → 300, nothing else | QBO: Monthly figures | quickbooks |
| QB7 | Access removed | Every call refused | Fetch | Failed "QuickBooks Online refused CapHive's access"; Needs reconnecting, 1 alert | QBO: Sign-in kept | quickbooks |
| QB8 | Throttled | Next call 429 | Fetch | Completed after 2 attempts | QBO: Sign-in kept | quickbooks |
| QB9 | Company already connected | Orbit Labs has the company | The founder of Rhea Tech allows it | "That QuickBooks company is already connected to Orbit Labs."; no connection | QBO: Connect | quickbooks |
| QB10 | Cancelled at Intuit | A link | The founder cancels | "Connection cancelled. Nothing was saved."; link still usable | QBO: Connect | quickbooks |

## 3. Zoho Books

Feature: `features/integrations/zoho_books.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| ZB1 | Founder connects and chooses | A simulated link | The founder allows with two organisations and picks "Simulated Zoho holdings" | Connected to it via the link; link used | ZOH: Connect in any data centre | zoho_books |
| ZB2 | Admin connects in another data centre | Zoho (stubbed) at accounts.zoho.com grants "Rhea Tech Inc" | Meera connects with accounts-server `https://accounts.zoho.com` | Connected by Meera, reading `https://www.zohoapis.com` | ZOH: Connect in any data centre | zoho_books |
| ZB3 | Three closed months | Shared amounts | Suggest (6), Confirm, fetch | Import "Zoho Books · Rhea Tech · Aug–Oct 2026", 12 rows; Revenue 1,240,000, Opex 365,000, Cash 5,800,000 | ZOH: Monthly figures | zoho_books |
| ZB4 | Unchanged skipped | Mapped and fetched | Fetch again | 1 import; pass read 3, written 0, skipped 12 | ZOH: Monthly figures | zoho_books |
| ZB5 | Renewal keeps the refresh token | Session expired | Fetch | Token endpoint once; refresh token kept | ZOH: Sign-in kept | zoho_books |
| ZB6 | Renewal refused | Session expired, refresh revoked | Fetch | Failed "Zoho Books refused CapHive's access"; Needs reconnecting | ZOH: Sign-in kept | zoho_books |
| ZB7 | Rate limited | Next call 429 | Fetch | Completed after 2 attempts | ZOH: Sign-in kept | zoho_books |
| ZB8 | Organisation already connected | Orbit Labs has it | Rhea Tech's founder allows | "That Zoho Books organisation is already connected to Orbit Labs." | ZOH: Connect in any data centre | zoho_books |
| ZB9 | Nested report groups | — | A P&L "Gross Profit › Operating Income" with 700 and 300 is parsed | 2 accounts, 1000 | ZOH: Monthly figures | zoho_books |

## 4. Tally

Feature: `features/integrations/tally.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| TA1 | Admin connects by name | — | Meera names "Rhea Tech Pvt Ltd" | "Tally connected to Rhea Tech Pvt Ltd…"; connected by Meera; the page offers the upload (no samples) | TAL: Connect by name | tally |
| TA2 | Founder uploads through a link | A simulated link | The founder uploads the simulated company's export | "Rhea Tech's Tally is connected…"; via the link; used; upload pass Completed, read 3, by Meera | TAL: Connect by name, Export upload | tally |
| TA3 | Upload, map, three closed months | Shared amounts | Upload the sample on the page; Suggest (6), Confirm; Sync now | "Export received (2 files)"; Suspense A/c not mapped; import "Tally · Rhea Tech · Aug–Oct 2026", 12 rows; Revenue 1,240,000, Opex 365,000, Cash 5,800,000; no Nov | TAL: Export upload, Reading the export | tally |
| TA4 | Correction in a later upload | Oct approved | Sales for Oct 1,240,000; upload again | Import "… · Oct 2026" 1 row; 1,240,000 approved, 1,290,000 unapproved | TAL: Export upload | tally |
| TA5 | Another company's export | Connection "Rhea Tech Pvt Ltd" | Upload the simulated company's export | "This export is for Simulated Tally company, not Rhea Tech Pvt Ltd. Export Rhea Tech Pvt Ltd from Tally."; no pass | TAL: Export upload | tally |
| TA6 | Not a usable export | — | Upload a CSV; then Master.xml only | "That file isn't a Tally XML export"; "The export has no vouchers…"; no pass | TAL: Export upload | tally |
| TA7 | Export details | — | An export with a cancelled and an optional voucher, an invoice-mode sale, a USD entry and a nested group is read (UTF-16) | Sales 150,000; Freight (Indirect Expenses) 8,300; ICICI Bank month-end 191,700; only Oct 2026; company named | TAL: Reading the export | tally |
| TA8 | Nothing uploaded, nothing scheduled | — | Sync now; the sweep after 3 days | Skipped "No Tally export uploaded yet"; still 1 pass | TAL: No schedule | tally |
| TA9 | Company already connected | Orbit Labs has "Rhea Tech Pvt Ltd" | Meera names "rhea tech  pvt ltd" for Rhea Tech | "That Tally company is already connected to Orbit Labs." | TAL: Connect by name | tally |

## 5. Security

Feature: `features/security/integrations_accounting.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| S1 | Tampered realmId | — | The callback says realm "1/../../2" | "QuickBooks Online didn't accept the sign-in…"; no connection; Intuit's token endpoint not called | QBO: Connect | security |
| S2 | Realm the token can't see | Intuit refuses CompanyInfo (403) | Callback names realm 4620816365215316 | Refused; no connection | QBO: Connect | security |
| S3 | Employee can't send links | An employee | Posts a QuickBooks / Zoho Books / Tally link | No link | all | security |
| S4 | Never the network | A simulated connection of each | A fetch | No request left CapHive | all | security |
| S5 | Forged Zoho sign-in server | — | Callback names `https://accounts.zoho.in.evil.example` | Refused; token endpoint not called | ZOH: Connect | security |
| S6 | Forged Zoho API domain | The token answer names `https://books.evil.example` | Connect | Refused; nothing sent there | ZOH: Connect | security |
| S7 | XML with entities | — | Upload a file with a DTD and an external entity | "That file isn't a Tally XML export"; no pass | TAL: Export upload | security |
| S8 | Who may upload | — | An employee, then another firm's admin, posts an export | No pass either time | TAL: Export upload | security |
| S9 | Link used once | The founder uploaded | Posts again to the link | "This link has expired…"; one connection | TAL: Connect by name | security |

## 6. Showcase

Feature: `features/integrations/showcase_books.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| SH1 | Prepared books | Showcase prepared | — | "Showcase Retail" (QuickBooks Online), "Showcase SaaS" (Zoho Books), "Showcase Traders" (Tally), each with the standard KPIs and a simulated connection | SHW | showcase_books |
| SH2 | Portco books → KPIs | Showcase prepared | Run each of the three scenarios | Every step ✓ | SHW | showcase_books |
| SH3 | Prepared before the accounting connectors | A showcase without them | Prepare again | Three added; Xero kept; complete | SHW | showcase_books |

## Coverage

| Section | Scenarios | Feature files |
|---|---|---|
| 2 QuickBooks | 10 | quickbooks |
| 3 Zoho Books | 9 | zoho_books |
| 4 Tally | 9 | tally |
| 5 Security | 9 IDs (13 scenarios with the outline rows) | security/integrations_accounting |
| 6 Showcase | 3 IDs (5 scenarios with the outline rows) | showcase_books |
| **Total** | **40 IDs, 46 scenarios** | |
