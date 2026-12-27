# Private Debt PRD v0.1, compared with this change

Source: *CapHive: Private Debt Module, Product Requirements Document v0.1 (discussion draft)*, received 26/12/2026.

**In short:** the approach is the same. Fifteen items were added to this change, six are handled differently, and ten are left for later, and the AI agents are built last.

## Already the same

| PRD | Here |
|---|---|
| Extend `PortfolioInvestment`; don't build a separate system | D1 |
| AI proposes, code calculates, a person approves | D3, D8, D11 |
| Partial, late and combined payments; tax withheld; PIK isn't cash | Cards ② and ③ |
| A late payment never moves its due date | `original_on` |
| Interest earned is separate from overdue interest | Due, received, earned |
| A breach isn't automatically a default | D8 |

## Added from the PRD

| # | Item | Phase |
|---|---|---|
| 1 | The first approved schedule is kept, and shown against the latest | 1 |
| 2 | Interest rate cap, beside the floor | 1 |
| 3 | Grace days: delay the reminder, never the due date | 1 |
| 4 | Terms name their agreement, clause and page | 1 |
| 5 | Receipts uploaded together, refusing duplicates | 2 |
| 6 | Income by month: earned, cash received and overdue | 2 |
| 7 | Principal and interest receivable roll-forward | 2 |
| 8 | Lateness bands of 1–30, 31–60, 61–90 and over 90 days | 2 |
| 9 | Terms drafted from an uploaded term sheet, with page references | 3 |
| 10 | Early warnings, and how much room is left | 4 |
| 11 | "Can't be tested" as its own result, never a pass | 4 |
| 12 | Document and yes/no promises, not only ratios | 4 |
| 13 | Limits that change on a date | 4 |
| 14 | Waivers with an end date, and corrected results that keep the old one | 4 |
| 15 | Loan report by month, quarter or year | 5 |

## Done differently

| Topic | PRD | Here | Why |
|---|---|---|---|
| Navigation | A Private Debt menu with nine areas | Portfolio › Loans, with five views | Loans are portfolio holdings; one place to start each day |
| Expected cashflows | Tagged records beside actual ones | Their own table, `loan_dues` | Existing totals would count expected money as received (D4) |
| Income recognised | Monthly | At each period close, monthly or quarterly per fund; income is still shown by month | Fits how each fund reports |
| Covenant setup | Under KPIs | On the loan, filled in from the borrower's KPIs | A promise belongs to a loan. The KPI supplies the figure |
| Approval | Nobody approves their own work | Anyone with the Approver role can approve, including the person who prepared it | Decided on 26/12/2026; the page still names who prepared and who approved |
| Tranches | Tranches within a facility | One loan per tranche, totalled by borrower | Each tranche has its own terms, value and lateness |

## Built last

| Item | How |
|---|---|
| All eleven AI agents: setup, receipt matching, collections, forecast and income, treasury, and six for covenants | As support agents, the framework CapHive's other agents use, with its steps, reports, schedules and switches (tasks.md, section 8). They propose; code calculates; a person approves |

## Left for later

| Item | Why not now |
|---|---|
| Fund cash planning: rolling balance, minimum cash, scenarios | A product of its own, covering calls, expenses and distributions |
| Bank statement, email and administrator feeds; unidentified receipts | Needs sources chosen. Typed and uploaded receipts come first |
| Borrower portal and requests | Opens CapHive to a new kind of user; needs its own security design |
| Combined and conditional covenants | "Dividend only if…" rules need a rule builder |
| Watching news or filings for events | Needs data sources |
| Covenant template library | After a few real loans show what repeats |
| Cash sweep, call protection, equity kicker | Recorded, not calculated |
| Payment dates moved for bank holidays | Needs a holiday calendar per country. An uploaded payment list works meanwhile |
| Co-borrowers and guarantors as records | Text for now |
| Signed compliance certificates | After covenants are live |

## Decisions the PRD also leaves open

Income policy, who approves what, the pilot fund, and where bank data comes from.
