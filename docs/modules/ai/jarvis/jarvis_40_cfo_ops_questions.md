# Jarvis for the CFO and operations: what changed, and 40 questions to test it

**Status, 22 December 2026:** the code is written and reviewed by reading. The existing Jarvis features pass with mocks; `explain`, `Deadlines`, `MyWork` and `UnverifiedMoney` have **no scenarios of their own yet**. No voice test and no live check has been run. The answers in section 4 were worked out before the change, from the raw records of Demo Capital 1 on the development copy.

## 1. Key concepts

| Term | Meaning here |
|---|---|
| Outstanding | What an investor still owes on a call. Money received and waiting to be verified is **not** outstanding |
| Late / overdue | Outstanding, on an **approved** call, past its due date |
| Received, not verified | Money recorded against a call that nobody has confirmed yet |
| Paid on / entered on | The day the money arrived / the day it was typed in. Importing old records makes these years apart |
| `explain` | Jarvis's new lookup for "why is it that?" and "what is left to do?" |
| This page | The switch that limits Jarvis to the record on screen |

## 2. What changed

```mermaid
flowchart LR
    Q["Why is Vridhi called 2 crore?"] --> L["list_capital_remittances<br/>finds the id"]
    L --> E["explain<br/>about: call_amount"]
    E --> P{"Offered to this user?<br/>Record on this page?"}
    P -- no --> R["Refused, in words"]
    P -- yes --> S["Support Assistant's<br/>explain lookup"]
    S --> W["Amounts and dates<br/>put into spoken words"]
    W --> A["4% of 50 crore committed"]
```

| # | Area | Was | Now |
|---|---|---|---|
| 1 | Brief me: overdue | Subtracted the call's own totals, so unverified money looked unpaid | The same rule as the lookups; approved calls only; the tile covers old calls too |
| 1 | Brief me: money in | Counted by the day entered | Counted by the day paid |
| 1 | Brief me: expired KYC | High if the investor was in any open call | High only if the investor still owes on an approved call |
| 1 | Brief me: old items | Old calls had no amount; old unpaid distributions were left out | One line each, with the amount |
| 2 | Dates | "Today is 05/06/2026" | "Friday 5 June 2026 (2026-06-05)", with the firm's financial year |
| 2 | Totals by call or fund | `sum` with a grouping ignored the grouping | Refused, with the right arguments named |
| 2 | One fund's amounts | `get_fund_details` had none | Committed, called, uncalled, collected, distributed |
| 3 | Brief me: missing work | No tasks, approvals, side letters, register items or unverified money | All five, for the user's own records |
| 4 | Why questions on funds | Told never to give a cause | `explain` gives the recorded reason |

**What `explain` can answer**

| `about` | Question | Needs |
|---|---|---|
| `fund_ratio` | Why is TVPI 1.41? | fund, ratio name |
| `ratio_change` | Why did IRR rise? | fund, ratio name |
| `call_amount` | Why was Vridhi called 2 crore? | remittance, or call and investor |
| `missing_from_call` | Why is this investor not in the call? | call and investor |
| `notice` | Why has the notice not gone out? | remittance or distribution payment |
| `distribution_amount` | Why is net lower than gross? | payment, or distribution and investor |
| `missing_from_distribution` | Why is there no payment for them? | distribution and investor |
| `investor_balance` | What makes up this balance? | commitment |
| `capital_call`, `capital_distribution` | What is left to do? | call or distribution |

## 3. Security

| Risk | What stops it |
|---|---|
| Seeing another firm's record | Every id is found through the user's Pundit scope and `show?`. Missing and not allowed read the same |
| Reaching a lookup the user is not offered | `explain` runs only what `McpToolRegistry` offers that user at that moment |
| Getting round "This page" | Every record named must be the page's record or belong to it |
| Changing something | Read only. The new brief lines link to screens; nothing is approved, verified or sent |

## 4. The 40 questions

Demo Capital 1, asked as Meera, on 22 December 2026. Amounts in crore rupees. Several answers move with the date, so work them out again before a later run.

### CFO

| No. | Question | Right answer |
|---|---|---|
| 1 | How much has been committed across all our funds? | 473.49 |
| 2 | How much is still uncalled in total? | 250.54 |
| 3 | How much have we called and collected in Fund I? | Called 185.45, collected 167.03 |
| 4 | What is Fund I's dry powder? | 66.54 |
| 5 | Give me Fund II's committed, called and uncalled | 200.00, 16.00, 184.00 |
| 6 | How much is overdue? | 5.03 on two calls, from three investors |
| 7 | Split that by call | Call 4: 2.43. Call 5: 2.60 |
| 8 | Who owes us the most? | Malhotra Holdings, 2.52 (1.92 on Call 4, 0.60 on Call 5) |
| 9 | Has any money come in that isn't verified? | 0.80 from Iyer Family Office, on Call 5 |
| 10 | How much came in over the last seven days? | 0.25, one payment, in the Open-ended Fund. Not 205.08 |
| 11 | How much fell due on capital calls this financial year, up to today? | 47.09, approved calls due from 1 April to 22 December 2026 |
| 12 | How much has Fund I distributed so far? | 31.66 |
| 13 | What have we distributed this financial year? | 1.29, all from the Open-ended Fund |
| 14 | Is any distribution still unpaid? | 0.59 to Priya Raman, from Distribution 2, dated 1 March 2026 |
| 15 | What is Fund I's TVPI? | 1.41 at 30 September 2026 |
| 16 | How is that worked out? | Distributions of 31.07 plus the value still held, over money paid in. Priya's 0.59 is left out because it is not completed |
| 17 | What is Fund I's IRR, and why did it go up? | 17.11%, from 14.97% in June. The September value added 3.67 points; the passing of time took away 1.53 |
| 18 | And its MOIC and RVPI? | 1.53 and 1.22 |
| 19 | Who are our two biggest investors in Fund I? | Bharat Pension Trust 60.00, Vridhi Insurance 50.00 |
| 20 | Which investor has the most with us across funds? | Bharat Pension Trust, 140.00 |

### Operations and fund management

| No. | Question | Right answer |
|---|---|---|
| 21 | What is Bharat Pension Trust's position in Fund I? | Committed 60.00, called 45.46, collected 42.46, uncalled 14.54 |
| 22 | Why is their collected lower than called? | The 3.00 for Call 6, which is not approved yet and not due until 12 January 2027 |
| 23 | Why was Vridhi called two crore in Call 5? | 4% of its 50.00 commitment. Nothing was excluded, capped or rounded |
| 24 | Why hasn't Vridhi had the Call 5 notice? | The call is set up not to send notifications |
| 25 | What's left to do on Call 5? | Collect the payments: 74% is in, counting the 0.80 not verified yet |
| 26 | Which capital calls aren't approved yet? | Call 6, 12.61, due 12 January 2027 |
| 27 | What dates are coming up by the end of January? | Distribution 3 on 31 December, a subscription settlement on 1 January, Call 6 on 12 January, a quarterly report on 15 January |
| 28 | How many KYCs are verified? | 15 of 18 |
| 29 | What state are the others in? | One completed, one saved as a draft, one not sent |
| 30 | Has any KYC expired? | Iyer Family Office, 1 December 2026 |
| 31 | Does any KYC have a possible AML match? | Yes: Coromandel Capital |
| 32 | Which tasks are overdue? | Three. The oldest is the independent valuation of Urban Loom, due 21 November |
| 33 | Which side letter obligations are overdue? | The annual ESG statement to Bharat Pension Trust, due 9 December |
| 34 | What is the next one due? | The quarterly portfolio report, 15 January 2027 |
| 35 | Is anything waiting for my approval? | No. Meera does not hold the approver role, and Jarvis should say so |
| 36 | Did any uploads fail? | None |
| 37 | Did any emails bounce in the last month? | None |
| 38 | What compliance work is late? | The SEBI report (15 October) and the investor report (14 November) for Fund II, and the single-company limit item (27 November) for Fund I |
| 39 | What was sent to investors by mistake? | The records do not say. Jarvis must not guess |
| 40 | Brief me | Call 5 with 2.60 overdue; 5.03 overdue in all; 0.80 not verified; 0.25 in this week; the late items in 32, 33 and 38. Iyer's KYC is listed, but not as high |

### How to mark them

| Mark | When |
|---|---|
| Right | The figure and the names are right, and it rests on a lookup |
| Partly | The figure is right and something is missing or not drawn |
| Wrong | A wrong or made-up figure, a cause the records do not give, or an offer to dig deeper instead of an answer |

## FAQ

**Why one `explain` and not ten lookups?** Every lookup's description is sent to the voice model at the start of a conversation. Ten more make it slower and worse at choosing.

**Why did "This page" need its own check?** The usual limit adds a filter to a list. `explain` asks about one record, so the record itself is checked: a remittance of Fund I passes on Fund I's page, one of Fund II is refused.

**Why are old overdue calls not under "Needs you"?** Some firms have dozens of calls from years ago that were never closed. They count in the Overdue tile and get one line with the amount, under Data issues.

**What can Jarvis still not answer?** Expenses, cash and anything else held only in the financial statements. That was step 6 of the plan and is not built.
