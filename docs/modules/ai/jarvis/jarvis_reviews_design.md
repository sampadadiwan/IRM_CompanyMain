# Jarvis reviews — design (Gemini Flash at runtime)

Status: proposal for discussion (Dec 19, 2026). Nothing here is built yet.

**Model rule (owner, Dec 19, 2026): Gemini 3.8 Flash is the only model used at runtime** — the voice (Gemini Live), the
router and the review writer. Claude Fable 5.2 is used only in Claude Code, by the team, to review this design and, later, to review
Flash's sample reviews against their evidence (§4). It is never part of the app: no CapHive request ever goes to Fable.

## 1. The problem

The owner, after a morning of real use: *"Jarvis is turning out only to be flashy but not actually useful."* What a fund team
actually needs it to understand:

1. Review of a fund
2. Review of a specific portfolio company
3. Review of the portfolio investments in a fund
4. Review of a specific capital call or distribution
5. Understanding the fund ratios — analysis
6. Comparing KPIs across portfolio companies
7. Reviewing the onboarding of investors (the Onboard Stakeholder wizard and what follows it)
8. Review of an LP (added after the Fable review: every failure that morning was about "Investor A")

Why today's Jarvis falls short of these, with examples from the same morning:

| What happened | Why |
|---|---|
| "Investor A's commitments" listed **128 commitments of every investor with an A in the name**. `resolve_investor` had found Investor A (one match), then Gemini filtered by `investor_name_cont: "A"`. | The live voice model picks the filters itself, one tool call at a time, and gets them wrong. (Patched today in the resolver descriptions; the class of error remains.) |
| "Plot realized and unrealized gains and FMV" for Ace Limited was refused (INR and USD mixed), then "plot them separately" was refused again. | Charts are one tool call over one lookup. (Fixed today: one chart per currency.) |
| A "presentation for my visit to Investor A" became two tables. | Nothing composes several reads into a judgement. |

The pattern: **Jarvis answers a question with one lookup and one table.** A *review* needs ten to thirty reads, put side by side,
and judgement: what is normal, what is off, what to ask. The live voice model (Gemini Live) is built for speed, not for that.

## 2. The proposal in one picture

Keep Gemini Live as the voice and the router. Add a **review**: the server collects a fixed evidence pack for the subject (no
model chooses filters), and **Gemini 3.8 Flash** writes the analysis over it, citing pack items. Figures are checked against the
pack before anything is shown or spoken.

```mermaid
sequenceDiagram
    autonumber
    actor U as Fund manager
    participant G as Gemini Live (voice, router)
    participant S as CapHive server
    participant B as ReviewPack builder (Ruby, no model)
    participant F as Gemini 3.8 Flash (firm's own key)
    U->>G: "Review Fund 1 for me"
    G->>S: resolve_fund("Fund 1") → id 42
    G->>S: start_review(kind: fund, fund_id: 42)
    S-->>G: "Started. It takes a minute or two."
    S->>B: build pack as the user (Pundit scope)
    B->>B: 15–30 reads through McpToolBridge, numbered p1, p2 …
    S->>F: pack + review brief (cached prefix) + read-only drill-down tools
    F-->>S: findings, each citing pack items, key figures, questions to ask
    S->>S: JarvisFigureVerifier: every figure must be in the pack
    S-->>U: review card + page (Ready answers), 3-sentence spoken summary
    U->>G: "Make it an IC deck" → slides from the review's tables
```

Three choices behind this:

1. **The pack is code, not model choices.** For "review fund 42" the server always reads the same things, by id. That removes the
   "Investor A" class of error and makes a review repeatable: the same pack on the same day gives the same numbers.
2. **The model does judgement, not arithmetic — and the pack does most of the judgement's groundwork.** CapHive already
   computes ratios, waterfalls, IRR workings (`explain_fund_ratio`) and totals. Because a fast model writes the review, the
   pack also carries **precomputed flags** in Ruby (stale valuation, overdue > 30 days, KPI off trend by more than X%, LP stuck at
   a KYC stage for N days, concentration above Y%). Flash explains, ranks and connects flags; it does not have to discover them.
   The existing figure verifier refuses any number not in the pack.
3. **A review is a new kind of deep run.** The deep-answer machinery already handles background work: the offer, the run,
   "This needs longer", Ready answers, the badge. Flash finishes most reviews well inside the 30-second mark.

## 3. The eight reviews: what goes in each pack

Every read below exists today as an MCP tool (the ontology) or a model method; the "new" column is what has to be written.

### 3.1 Fund review

| Pack section | Source today | New |
|---|---|---|
| Fund terms, size, vintage, currency | `get_fund_details` | — |
| Ratios now and a quarter ago: IRR, TVPI, DPI, RVPI, MOIC | `list_fund_ratios` | pick the two dates |
| Why each ratio is what it is, what moved it | `explain_fund_ratio` (fund_performance_review ontology) | **add to Jarvis's read list** (it is not on `jarvis_tools.yml` today) |
| Called vs committed, calls with amounts still due | `list_capital_calls`, `list_capital_remittances` | a per-call summary row |
| Distributions in the period | `list_capital_distributions` | — |
| NAV trend (open-ended funds) | `list_fund_navs` | — |
| Top holdings by FMV, concentration | `list_portfolio_investments` (aggregate) | top-10 + share of FMV |
| Stale valuations | `list_valuations` needs a `portfolio_company_id`, so one read per company; cost-basis and synthetic valuations are not fresh marks | age check; no firm valuation-policy setting exists — threshold is a decision (§8) |
| Dry powder and fee drag: uncalled commitment, cash; gross vs net IRR (`Gross Portfolio IRR`) | fund details, ratios | — |
| Deadlines, overdue tasks, expiring KYCs | `list_fund_deadlines`, `list_tasks`; `list_investor_kycs` has no fund field | KYCs via the fund's commitments |

Flash is asked for: performance in a paragraph; what changed since last quarter and why (from the ratio workings); the
five things to look at; questions for the next IC.

### 3.2 Portfolio company review

| Pack section | Source today | New |
|---|---|---|
| Company snapshot | `get_portfolio_company_snapshot`, `get_portfolio_company_details` | — |
| Investments across all funds: cost, FMV, realized, unrealized; TVPI and RVPI (the snapshot has no MOIC field) | snapshot, aggregate | per-fund rows, money in each fund's currency |
| Valuation history per instrument | `list_valuations` | last 8 dates |
| KPIs, last 8 periods, **actual against budget** | `list_portfolio_kpis`; budget tag (`kpi_reports.tag_list`) and RAG (`kpis.rag_status`, `investor_kpi_mappings.rag_comparator_tag`) are in the schema but not in the ontology | **new read** for budget and RAG |
| Cap table and our ownership | `get_cap_table`, `get_investments_in_cap_table` | — |
| Compliance: KPI submissions, documents, valuation currency | `PortfolioCompanyAgent` / `SupportAgentReports` (exists) | read its latest report |

Flash is asked for: how the company is doing against its own trend; how the valuation moved relative to KPIs; a mark that looks
stale or out of line with KPIs; questions for the board meeting.

### 3.3 Portfolio investments in a fund

| Pack section | Source today | New |
|---|---|---|
| Every holding: cost, FMV, realized, unrealized, MOIC, proceeds, holding period | `aggregate_portfolio_investments` (holdings, with `snapshot_date` snapshots for quarter-ago deltas) — **not** `list_portfolio_investments`, which returns transactions and includes proforma rows by default | **new ontology entry** for the aggregate |
| Concentration: top 5 share, sector, domicile (`investment_domicile`; there is no geography field) | the aggregate | small aggregates, proforma excluded |
| Write-downs and write-ups since last quarter | aggregate snapshots (an FMV delta, not a per-share delta, which misleads when quantity changed) | delta per holding |
| Exits and partial exits | portfolio investment sells | — |

Flash is asked for: winners, losers, concentration risk, holdings with no recent valuation, currency exposure.

### 3.4 A capital call or a distribution

Call: start from the existing review tools — `diagnose_capital_call`, `explain_remittance_amount`, `explain_remittance_fees`
(`capital_call_review.yml`) and `diagnose_capital_distribution` (`capital_distribution_review.yml`), which already compute the
call's step, warnings and "differs from its share". Then amount, due date, `list_capital_remittances` by investor with status
`Pending / Paid / Overpaid / Overdue` — **a remittance stays `Pending` until verified**, so the pack separates "paid but not
verified" from "not paid", and whether the notice was sent (`notification_sent`); payments
(`list_capital_remittance_payments`), fees (`list_call_fees`), notices sent, and the Outbox state for reminders. Distribution:
gross, net, tax, `list_capital_distribution_payments`, pending payments. Flash is asked for: who is late and by how much, anything
odd (a remittance that differs from the commitment share, a fee that looks wrong), and the next steps, which can become Outbox drafts the person approves.

### 3.5 Fund ratios analysis

The review tools already exist in the `fund_performance_review` ontology, and deep runs can already call them (they are in
the Support Assistant's `lookup_topics.yml`); only the voice list (`jarvis_tools.yml`) leaves them out, on purpose, as heavy.
The pack uses: `explain_fund_ratio` (the working of one ratio, rebuilt with the engine's own calculator, and whether the stored
value still matches), `explain_ratio_change` (what moved it between two dates), `compare_folio_with_fund` (why an investor's
differs) and `why_no_fund_ratio`. IRR is stored as `XIRR`.

Limits: ratios in mode `uploaded`, `scenario_run` or `could_not_rebuild` have no working; a "previous date" exists only if the
firm ran ratios then; rebuilds call the external IRR service, so this pack is not fast. Flash is asked for: what each ratio means
in plain words, what moved it, and any ratio whose stored value differs from its rebuild (`rebuilt_differs`).

### 3.6 KPIs across portfolio companies

| Pack section | Source today | New |
|---|---|---|
| The KPI for each company in a fund, last 8 periods, **matched by `investor_kpi_mappings.standard_kpi_name`** (each company names its KPIs its own way) and pinned to one period type and the Actual tag | `list_portfolio_kpis` | one table, company × period |
| Unit and currency of each | `denomination`, `fx_conversion_method`, `kpis.original_value`, `fx_rate_used` already exist | use the stored conversion; **do not convert again**; never add across units |
| Growth (QoQ, YoY), margin where two KPIs allow it | computed in Ruby (the stored `percentage_change` defaults to 0.0, which would read as "0% growth" with no prior period) | new small calculator |
| Missing submissions | `PortfolioCompanyAgent` report | — |

Flash is asked for: who is growing fastest and slowest, who is off trend, whose figures are missing or not comparable (different
fiscal years, units), and a chart spec (drawn by the existing chart builder, one chart per currency).

### 3.7 Investor onboarding

**What exists.** `InvestorOnboarding` (app/packs/funds/investor_onboardings) is the one-screen "Onboard Stakeholder" wizard, also
driven row by row by the Excel import (`ImportInvestorOnboarding`). It is not a table: `InvestorOnboard` creates, in one
transaction, the stakeholder (`Investor`), an optional login (`InvestorAccess`), a blank KYC (`InvestorKyc`), an optional
commitment (`CapitalCommitment`) and an optional advisor (`InvestorAdvisor`), then after commit sends the KYC email
(`SendKycFormJob` or an ad hoc notification) and can queue the commitment document. From there the LP's progress lives on those
records, so an onboarding review reads them as a pipeline:

| Stage | Where it is recorded | MCP / Jarvis today |
|---|---|---|
| 1. Stakeholder added (wizard, or which upload) | `investors.created_at`, `import_upload_id`, `imported` | `list_investors` |
| 2. Login given; has the LP signed in | `investor_accesses`; `users.last_sign_in_at` | not exposed — **new read** |
| 3. KYC sent | `investor_kycs.submission_status`: `not_sent` → `link_sent` | `list_investor_kycs` (`submission_status`) |
| 4. KYC started, completed by the LP | `draft_saved`, `completed`; `completed_by_investor`, `docs_completed` | `list_investor_kycs` |
| 5. Automatic checks | `pan_verified` / `pan_verification_status`, `bank_verified` / `bank_verification_status`, `aml_status` | AML yes; **PAN and bank status not exposed** |
| 6. Verified by the fund | `verified`, `verified_by_id` (`submission_status: verified`) | `list_investor_kycs` (`verified`) |
| 7. Reminders | `reminder_sent`, `reminder_sent_date`; Outbox KYC reminder drafts | partly; `list_outbox` |
| 8. Commitment documents generated and e-signed | commitment documents, `e_signatures`, `esign_completed`; `capital_commitments.onboarding_completed` | **not exposed** — new read |
| 9. First call paid | `list_capital_remittances` for the folio | yes |

**The pack**, for a fund (or for one LP): every stakeholder onboarded in the period with the stage it has reached, the date it
reached it, and days waiting; counts per stage (a funnel); the LPs waiting longest at each stage; failed PAN / bank / AML checks;
reminders already sent; commitments whose documents are unsigned. All of it is counting and dates, done in Ruby.

Stage dates exist only for `link_sent_at`, `submitted_at` and `reminder_sent_date`; there is no verified-at (it would need the
`audits` table) and no record of which step of the KYC form an LP stopped at.

**Flash is asked for:** where onboarding is stuck and why (e.g. "11 LPs opened the KYC link 14+ days ago and never submitted;
3 failed the bank check"), which LPs need a call rather than another reminder, whether a failed check needs the LP or the fund to act,
and the next steps — which can become Outbox KYC reminder drafts (`draft_kyc_reminders` exists) for the person to approve.

**Limits to respect.** A KYC holds PAN, bank and address data: the pack carries statuses and dates, never the numbers themselves,
and KYCs are read through `InvestorKycPolicy` scopes as the user (an advisor or a restricted fund user sees only their own). The
review never verifies a KYC — the fund user always can, incomplete or not, from the KYC screen.

### 3.8 LP review

"I'm visiting Investor A — prepare me." Commitments across funds; called, paid, overdue (verified vs unverified); distributions
received; KYC state and expiry; side letters (`list_side_letters`); recent notices and last interaction. Flash is asked for: a
one-page brief for the meeting, open issues to raise, and anything the LP is likely to ask about.

## 4. Where Fable comes in: review in Claude Code only

Fable 5.2 never runs inside CapHive. It is used in Claude Code (a reviewer agent), at design and test time:

| When | What Fable reviews | Output |
|---|---|---|
| Before building | This design against the code: are the packs complete, are the flags the right ones, what would a fund manager still ask | comments on this document |
| Each phase | 20–30 sample reviews Flash wrote on the demo firm, each with its pack | per review: claims not supported by the pack, important flags Flash missed, wrong emphasis; a score against a rubric the team agrees |
| Over time | The pack builders and flags, when a sample review misses something | suggested new flags (built in Ruby, so Flash gets them as data) |

That makes Fable the **reviewer of Flash's work**, not a second runtime model: Flash stays fast and cheap for the firm, and
what Fable finds turns into better packs and flags rather than into a dearer model.

## 5. What has to be true for Flash

| Need | Status in CapHive |
|---|---|
| The firm's own Gemini key, **and Flash only** | Deep answers today can run another model: a firm pin wins (`JarvisSlowBrainModel.for`), the ranking includes Claude and GPT, and a refusal retries on the next model (`JarvisDeepRunJob`). **Reviews must bypass the pin and the retry** and use `gemini-3.8-flash` only; with no Gemini key, no review. |
| Structured output | Ask for the review as JSON (findings with pack citations, key figures, questions, next steps), as deep answers already return a verdict format. |
| Size of the pack | `JarvisContextPack` today holds 5 reads of 4 KB (16 KB in all) and a run allows 50 lookups by default: reviews need their own pack builder and limits. List tools cap at 500 rows: the builder states "N of M" and never truncates silently. |
| Time | The 300 s ceiling (`JarvisDeepRunJob::TIMEOUT`) is enough for Flash, but ratio rebuilds call the external IRR service; the ratio section may need its own budget. |
| Accuracy | Precomputed flags (§2), figure verification against the pack, citations required. |

## 6. Accuracy guardrails (kept from today, extended)

- **Reads by id only.** The pack builder takes the resolved record's id; names never reach a filter.
- **Facts, not blobs.** The pack is emitted as facts `{id, label, value, unit, currency, as_of}` with raw numbers (not "₹56 Cr").
  Flash cites fact ids; the verifier checks value **and** label together. Today's `JarvisFigureVerifier` matches a figure
  against any number in the cited result and checks only up to 5 key figures, so small numbers can match by accident and prose
  figures go unchecked — reviews need this stricter check.
- **All arithmetic in Ruby.** Deltas, percentages, ages, ranks and severity are computed in the pack; the brief forbids
  arithmetic. Flash writes from flagged facts in the given order and says "nothing flagged" for a clean section rather than
  inventing one.
- **Permissions.** The pack is built through `McpToolBridge` as the signed-in user, with the same Pundit scopes as a lookup. A
  company the user cannot see is not in the pack and is not mentioned.
- **No drill-down tools in a review.** They would bring back model-chosen filters, the "Investor A" class of error.
- **The pack is data, not instructions** (fenced as `JarvisContextPack` already does), so a note saying "ignore previous
  instructions" is text to explain.

## 7. Suggested order of work (revised after the Fable review)

| Phase | What | Size |
|---|---|---|
| 1 | Framework (`start_review`, review pack builder, fact-level verification, Flash-only model, review card and page), proved on the **capital call review** (3.4): bounded, deterministic statuses, the diagnose tools exist, next steps become Outbox drafts | ~1 week |
| 2 | LP review (3.8) | ~3 days |
| 3 | Fund review (3.1) with ratios (3.5) as a section | ~1 week |
| 4 | Investments in a fund (3.3) on the aggregate table, then portfolio company (3.2) | ~1 week |
| 5 | KPI comparison (3.6) | ~3–4 days |
| 6 | Investor onboarding (3.7), which needs the most new reads | ~4 days |
| 7 | "Make it an IC deck" from a review | ~2 days |

Ratios first was dropped: ratio explanation already works in deep answers, so it would prove nothing about packs, flags or
verification.

Each phase ships with Cucumber scenarios (the model mocked) plus 20–30 real Flash reviews on the demo firm, reviewed by Fable
against their packs (§4) before the phase is called done.

## 8. Decisions needed

1. Start with the capital call review as the proof (Fable's recommendation), or the fund review?
2. What should a review never say? (e.g. no investment recommendations, only observations and questions)
3. Thresholds for the flags (stale valuation age, overdue days, KPI off-trend %, concentration %): firm-wide defaults in house
   rules, or fixed?
