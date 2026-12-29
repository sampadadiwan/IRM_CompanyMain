# Reasons beside KPI figures, and due dates with reminders

Status, Dec 21, 2026: **part 2 (due dates and reminders) is built. Part 1 (asking for the reason) was left out by decision** and stays here as a proposal.

**What was built differs from the proposal in these points**

| Point | As built | Why |
|---|---|---|
| Columns | Two: `kpi_reports.due_on` and `entity_settings.kpi_days_to_report` (1 to 365, blank = no due dates) | |
| A company's own number of days | The custom field `kpi_days_to_report` on the company. "60" and "60 days" both work, 0 is ignored | No new column on investors |
| When the date is fixed | When the report is created, or first asked for if the setting came later | A firm can switch it on with reports already open |
| Shortest time to answer | 7 days from being asked, or from being reopened | A request for an old period would be late on the day it was sent |
| Late | Asked for, no figures in, past the due date. Figures waiting for approval are not late | The company has done its part. A report sent back for correction is owed again until a figure is written after that day (`kpi_reports.reopened_at`), though it still holds the old ones |
| Asked again too soon | A reminder is not drafted, and a waiting one is withdrawn, within 2 days of the last one | Two people chasing the same company |
| Nobody to email | Named as skipped. If contacts are removed after drafting, the send fails and says so | It used to be able to say "sent" |

## In short

| | Today | After |
|---|---|---|
| Why did EBITDA fall? | Jarvis gives the figures and says no reason is recorded. In the demo firm, 1 KPI in 956 has a note | The company is asked for one line when a figure moves a lot. Jarvis quotes it, as the company's words |
| Who is late? | Only "asked 67 days ago". No due date is stored | "SkillSprout was due on 14 November and is 37 days late" |
| Chase them | A person presses Send Reminder on each report | "Shall I draft the reminders?" The drafts wait in the Outbox for approval, like payment and KYC reminders |

## Key concepts

| Term | Meaning |
|---|---|
| Reason | One line the company writes about one KPI for one period. Stored in `kpis.notes`, which exists and which Jarvis already reads |
| Big move | A KPI that moved more than a set percent since the last period, or changed sign |
| Days to report | How long after the period ends the figures are due. Set per firm, with an exception per company |
| Due date | Period end + days to report. Fixed on the report when it is created, so a later change of the setting does not rewrite the past |
| Outbox | The list of drafts Jarvis has written. Nothing leaves until a person approves with a passkey |

## Part 1: ask for the reason

```mermaid
flowchart LR
  A[Company uploads workbook] --> B[Workbook is checked, as today]
  B --> C{Any big moves?}
  C -- no --> F[Submit]
  C -- yes --> D["Step 5 lists them, one line each"]
  D --> F
  F --> E[Import writes each line to kpis.notes]
  E --> G[KPI grid shows it, Jarvis quotes it]
```

| Key change | Where |
|---|---|
| Work out big moves from the checked workbook and the last approved figures | New `KpiBigMoves` service. One query for the earlier figures |
| Show them in Step 5, above Notes: KPI, last period, this period, change, a text box | `kpi_reports/_form.html.erb` |
| Keep the lines until the import has made the KPIs, then copy them over | `kpi_reports.json_fields`, then `ImportKpiWorkbookJob` |
| Firm setting: percent that counts as a big move (20 to start), and whether a reason is required | Entity settings, two new fields |

Recommended: **asked for, never required**, at the start. A required box gets "n/a".

## Part 2: due dates and chasing

```mermaid
flowchart LR
  S[Days to report: firm, or company] --> R[Report created with due_on]
  R --> L[Lookup says late, and by how many days]
  L --> J["Jarvis: three companies are late. Draft the reminders?"]
  J --> O[Drafts in the Outbox]
  O --> P[Person approves with passkey]
  P --> M[Existing KPI reminder email]
```

| Key change | Where |
|---|---|
| `due_on` on KPI reports | New column. Reports already asked for before the setting was switched on stay empty and are never called late |
| Days to report, on the firm and on the company | A firm setting, and a custom field on the company. IC notes often say 45 days |
| Late and days late in the answers | `list_kpi_reports`, `companies_needing_attention` |
| New kind of draft, "KPI report reminder" | `AgentOutboxKinds`, plus one Jarvis tool to draft them |

## Worked examples

| ID | Case | Result |
|---|---|---|
| H1 | Tandoor's EBITDA goes from 0.31 to -0.13 | Listed, because the sign changed. "Lease costs at 4 new outlets" is saved and Jarvis quotes it |
| H2 | SkillSprout, quarter to 30 Sep, 45 days | Due 14 Nov. On 21 Dec it is 37 days late |
| H3 | Two companies late, user says "yes" | One batch of two drafts. Nothing sent until approved |
| E1 | First report ever | Nothing to compare with, so nothing is asked |
| E2 | Report sent in between draft and approval | The draft is withdrawn, as for a paid call |
| E3 | Report created before this change | No due date. "Asked 67 days ago", as today |
| X1 | An investor asks who is late | Refused, as today |

## Security

| Topic | Rule |
|---|---|
| Who sees reasons | Whoever can see the KPI (`KpiPolicy`). No new access |
| Company user on a link without a login | Writes reasons only for the report the link is for, only for KPIs in its own workbook |
| Text from the company | Shown escaped. Jarvis treats it as something to quote, never as an instruction |
| Sending | Only `AgentOutboxSendJob`, after a passkey. Who may approve: `KpiReportPolicy#send_portco_notification?`, today's rule |

## Notifications

| When | Who | How |
|---|---|---|
| Reminder approved | The company's KPI contacts | The existing `KpiReportNotifier` email. **No mailer is changed** |
| Report becomes late | Nobody by email | Shown in the grid and by Jarvis only |

## Not chosen

| Idea | Why not |
|---|---|
| Let AI guess the reason | A guess read out as a fact is worse than "not recorded" |
| Read due dates out of the IC note | Wording differs in each firm. One number is simpler and can be checked |
| Automatic reminders when late | `kpi_reminder_frequency` and the Portfolio Company Agent already send on a schedule. This adds the person's choice |

## Order of work

1. Part 2 first: it is smaller, and useful from the day it is switched on. **Done.**
2. Part 1, if it is wanted later: it is only useful from the first quarter submitted after it goes live.
3. Screen mock-ups of Step 5 and the settings come before any code.
