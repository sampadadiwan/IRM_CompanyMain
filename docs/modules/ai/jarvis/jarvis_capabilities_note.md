# Jarvis: capabilities note for review (Dec 20, 2026)

**To:** Fable. **Ask:** review what Jarvis can do from the chair of a **fund manager (FM)**, a **CFO** and an **operations head
(Ops)** at a multi-fund manager (Indian AIF Category II plus a USD feeder), and say how to make it better.

## 1. What Jarvis is

A voice and typed assistant for GP users. It looks things up **as the signed-in user** through the same tools as `/mcp`, speaks
a short answer and draws tables, charts and key numbers from what the server looked up (the model never supplies a figure). It
reads only. The one exception is drafting reminders into the Agent Outbox, where a person approves with a passkey.

## 2. What it can do

| Capability | Example |
|---|---|
| Ask out loud or type, on any page (Alt+J), with a "This page" limit | "Who hasn't paid on this call?" |
| List and compare records: funds, ratios, NAVs, units, events, deadlines, calls, commitments, remittances, distributions, fees, side letters, investors, KYCs, portfolio companies, investments, holdings, cashflows, conversions, FX rates, KPIs, valuations, cap table, deals, tasks, deleted documents | "Holdings of Fund I at cost and FMV" |
| Tables, comparisons, charts, stat tiles; a row's name opens the record | "Compare revenue, March against June" |
| Allocation run troubleshooting | "Why is this entry missing from the run?" |
| Brief me: overdue calls, expired KYCs, large payments, new documents (each switched on by the firm) | "Brief me since my last update" |
| Deep answers from fixed checklists: notice not received, remittance status or amount, allocation run, fee | "Why did they not get the notice?" |
| Reviews with checked figures and PDF (call, fund, distribution, investor and others; confirm coverage in `jarvis_reviews_design.md`) | "Review Call 4" |
| "How do I ..." answered from the user guides | "How do I reissue a call notice?" |
| Draft and propose reminders (Outbox) | "Draft reminders for Call 7" |
| IC deck from the sitting's answers; full-screen stage mode | "Put these in an IC deck" |
| Open a record it looked up, ring part of a page | "Open Call 4" |
| Firm house rules (amount style, decimals, preferences); activity log with what was heard, said and read | Settings › Jarvis |

### New on Dec 20 (in the working tree; tests running, not yet committed)

- Lists filter by fund: investors, KYCs, side letters, portfolio companies (others already did).
- Lists filter by any field the model can search, the same on the record it belongs to (`investor_category`), and the firm's
  "Show in filter" custom fields. Personal data is blocked by name.
- KYCs also filter on CKYC / KRA status, due / uncalled, and called / collected amounts.

## 3. Known limits

- **No cash or bank data** in CapHive, so no liquidity answer.
- **No carry waterfall state** (hurdle, catch-up, accrued carry) and **no NAV bridge**.
- **No single "fees and expenses" figure**: call fees and ledger entries are separate sources.
- The account-entry ledger is deliberately not on Jarvis.
- Jarvis **changes nothing**: no approvals, edits, imports or sends.
- Extra filters only filter; they cannot sort, total or group.
- Table links: not on comparisons, charts or tiles; related columns (a row's call or fund) do not link.
- Limits: 15-minute sessions, 150 lookups a session, 20 deep runs a user a day.
- The Dec 19 CFO review's "totals in cents" problem is fixed (checked by the review below).
- **Lists stop at 500 rows without saying so** (improvement 1 below).
- It is a staging feature, off for every firm until CapHive switches it on.

## 4. What we asked the reviewer

Judge by one question: **would this person act on the answer without checking it, and would they come back tomorrow?**

1. For each of FM, CFO and Ops: the 10 questions or jobs they have in a normal week or quarter-end. Mark each answered well,
   answered with a risk, or not possible, and say why from the code.
2. Where a confident answer could be **wrong** (totals, currencies, filters silently narrower or wider than asked, spoken against
   screen).
3. What is missing that would matter most: proactive help, cross-record checks, follow-ups, exports, actions worth adding with
   an approval step.
4. A ranked top 10 of improvements, each with: who it helps, what they would say or see, rough size (days), data needed, risk.
   Separate what today's data can support from what needs new data.

**Do not repeat** `jarvis_cfo_review.md` (Dec 19): check what of it is now fixed or still open, then go further, above all for
FM and Ops, which it did not cover.

## 5. Where to look

- `docs/modules/ai/jarvis/`: `jarvis_features_overview.md`, `jarvis_cfo_review.md`, `jarvis_reviews_design.md`, `jarvis_business_test_note.md`
- `docs/user_guides/jarvis_voice_user_guide.md`
- `app/packs/ai/jarvis/config/` (tools, instruction, playbooks, router)
- `app/packs/ai/mcp_server/ontology/` and `services/mcp_model_filters.rb`

## 6. Improvements, ranked (from Fable's review, Dec 20)

None of these is built yet. Sizes are Fable's estimates. Detail, the 10 questions each for FM, CFO and Ops, and code
references are in `jarvis_capabilities_review.md`.

**Fix first: a wrong number is possible today.** A list lookup returns at most 500 rows and does not say there are more.
Jarvis then counts and totals only the rows it got. With 612 unpaid remittances it would answer "500", with the total of those
500. The same happens when it asks for fewer rows and then quotes a total.

### What today's data supports

| # | Improvement | Helps | What they would see or hear | Days |
|---|---|---|---|---|
| 1 | Say when a list is cut off, give the true count, never total a cut list | All | "612 unpaid, showing the first 500" | 1 |
| 2 | Split commitment, remittance and payment totals by fund currency (today INR and USD can be added together) | CFO | "₹310 crore in INR funds and $12 million in the feeder" | 1–2 |
| 3 | "Outstanding" worked out by CapHive, not the AI; money received but not verified shown apart | CFO, Ops | "₹4.2 crore outstanding; 3 paid but not yet verified" | 1–2 |
| 4 | Ops lookups on Jarvis: approvals, side letter obligations, imports, bounced emails | Ops | "Two approvals wait on you" | 2–3 |
| 5 | Which portfolio companies have not sent KPIs | FM | "Four companies have not sent this quarter's numbers" | 2 |
| 6 | Brief me also covers deadlines, obligations, approvals, late and red KPIs | FM, Ops | A morning card for the week ahead | 3 |
| 7 | A "pre-close check" across records | Ops | "Before Call 7: 2 expired KYCs, 1 bounced email" | 4–5 |
| 8 | Download a shown table to Excel | All | A Download button on the table | 1 |
| 9 | Holdings money spoken like other money; "This page" uses the new fund filter | FM | Jarvis says the value instead of "on screen" | 1 |

### Needs new data or a product decision

| # | Improvement | Helps | Days | Needs |
|---|---|---|---|---|
| 10 | NAV bridge, then carry / waterfall, then cash | CFO, FM | 10+ each | A period statement, waterfall state, a bank or cash record |

### Also raised

- Custom fields are blocked for personal data by their name only; one called `guardian_name` would be filterable.
