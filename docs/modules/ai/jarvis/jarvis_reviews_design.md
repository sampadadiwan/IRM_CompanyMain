# Jarvis reviews — design (Gemini Flash at runtime)

Status: proposal for discussion (Dec 19, 2026). Phase 1 (the capital call review) is built; see "Phase 1 business rules" at the end. The other phases are not.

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

## Phase 1 business rules (capital call review, built Dec 19, 2026)

Worked examples for what was built. H = happy path, E = edge case, X = error case. Each row except E10 is a scenario in
`features/ai/jarvis/jarvis_review.feature` (the writer is mocked; the tool-call endpoint, the pack, the run job, the checks and the
page are real). Example data: call "Call 4" of Fund II, due 10 days ago, approved; Arora (called 4,500,000, paid 0), Bhatt
(3,000,000 paid, not verified), Chopra (2,000,000 paid and verified, notice not sent), Desai (1,500,000 called, 500,000 paid, verified).

**What was built, in one flow.** "Review Call 4" → Gemini Live finds the call's id (`list_capital_calls`) and calls `start_review`
(`kind`, `id`) → the server loads the call through the user's Pundit scope → a `JarvisDeepRun` with profile `review` and model
`gemini-3.8-flash` is queued (same daily limit, one-at-a-time rule and switches as a deep answer) → `JarvisReviewPack::CapitalCall` reads
`diagnose_capital_call`, `list_capital_remittances` (a count and up to 500 rows), and `explain_remittance_amount` /
`explain_remittance_fees` for the few odd rows, all through `McpToolBridge` as the user, and works out every figure in Ruby →
`JarvisReviewWriter` makes one Flash call with no tools → `JarvisReviewVerifier` checks every finding against the facts it cites →
the card (Ready answers, Turbo broadcast, `/jarvis_deep_runs/:id`) shows sections, each finding with its cited facts, questions and
next steps. Why: the model explains and ranks; it never finds, filters or adds up.

**Facts and flags of the capital call pack.** Facts (`f1`…): amount called, collected (verified payments only), approved, due date;
the step the call waits on; remittances in the call and read; investors who paid nothing, still due from them, days past the due date;
investors with payments recorded but not verified, and the amount; investors who paid less, or more, than called; investors
fully paid and verified; remittances with the status Overdue; investors whose notice is not sent; the percentage most investors are
called and how many differ; fee share outliers; and each named investor's amount. Flags (`g1`…, severity and section):

| Flag | Severity | Section |
|---|---|---|
| Paid nothing, due date passed | high (low when not yet due) | Payments |
| Payment recorded, not verified (status still Pending) | medium | Payments |
| Paid less than called / paid more than called | medium | Payments |
| Remittances marked Overdue | medium | Payments |
| Notice not sent (after due date and approved: high; approved: medium; not approved: low) | high / medium / low | Notices |
| Due date passed and the call is not approved | high | Where the call stands |
| The call's own findings (the step it waits on, firm approval rules; a rule that blocks approval) | medium (high when it blocks) | Where the call stands |
| Investors called a different percentage from most (needs 3+ rows, not for an Upload call) | medium | Amounts and fees |
| Fee share far from the typical (needs 3+ fee rows); some remittances carry fees and others none | medium / low | Amounts and fees |
| Only N of M remittances were read | low | Payments |
| No remittances exist | medium | Payments |

| # | Case | Rule |
|---|---|---|
| H1 | Late, unverified, short and unnotified investors | Each gets its own flag; every finding is verified; the model is told only "Review started" and no figure |
| H2 | Counts and totals | Worked out in Ruby from the rows: paid nothing 1, recorded not verified 1 (3,000,000), days past due 10; "paid but not verified" is never counted as "not paid" |
| H3 | Spoken line | At most 3 sentences; every figure equals a fact cited by a verified finding |
| H4 | The page | Sections, flags with severity, each finding with its facts, questions to ask, next steps; dates via `l(...)` |
| H5 | A clean section | The writer says "Nothing flagged." (the one finding that needs no fact) |
| E1 | A finding with a wrong number ("2 of 4" for 1 of 4) | Kept, marked "Not checked" (`number_mismatch`), never spoken; the spoken line falls back to "Here's the review of <call>." |
| E2 | A finding that cites a fact id that does not exist | Marked not checked (`unknown_fact`); the other findings stay verified |
| E3 | A finding that cites nothing | Marked not checked (`no_citation`) |
| E4 | A figure that belongs to a fact the finding does not cite | Not accepted (`number_mismatch`): the check is against the cited facts, not any number in the pack |
| E5 | "45 lakh" or "45,00,000" for 4,500,000 | Equal after normalising grouping and crore / lakh / million words; a scale word allows the rounding it implies (half the last digit written) |
| E6 | The writer recommends an investment move | Marked not checked (`recommendation`) |
| E7 | The writer's text contains HTML | Shown as text (ERB escapes it); never marked html_safe |
| E8 | The reply is not JSON | The run fails with `model_error`; nothing is shown as a review |
| E9 | More remittances than the review reads | A fact says "N of M" and a low flag says only N were read; no total covers rows that were not read |
| E10 | Remittances in more than one currency | Totals are left out (no flag claims a sum); per-investor amounts are not added across currencies |
| E11 | Plain wording on an unapproved call | a check reports "Approval rule: capital_call_notices_not_generated"; the call is not approved and no notice was sent | Meera reviews the call | the flag reads "Approval rule: Call notices have not been generated" (the rule key is dropped); the notice flag names nobody, since the names would only repeat the "paid nothing" list (owner review, Dec 19, 2026) | jarvis_review.feature |
| E12 | Readable figures and plain words | the first real Flash review showed "USD 5585744.78", "2025-03-30", "stored_only: …" and a message cut mid-word | the pack is handed to the writer | each fact carries a display form ("USD 5,585,744.78", "March 30, 2025") the writer must copy, while the verifier still checks against the raw value; explanation modes are words ("Stored before the working was kept"); a long tool message is cut at a sentence (owner review, Dec 19, 2026) | jarvis_review.feature |
| X1 | A firm pinned to Claude | Still `gemini-3.8-flash`; the writer is asked once, with no tools |
| X2 | No Gemini key (even with Claude and GPT keys) | "Reviews need the firm's Gemini key."; no run is created |
| X3 | The model declines | The run fails with `refused`; no retry on another model |
| X4 | Another firm's call, or one the user cannot see | "I can't find that capital call in your account."; no run, no model call |
| X5 | An id that does not exist | The same words |
| X6 | A capital distribution | "Reviews of capital distributions are not built yet."; no run |
| X7 | Daily limit or a run already going | The deep answer limit's own words; no model call |

**Where Flash-only is enforced.** `JarvisSlowBrainModel.for(entity, profile: :review)` returns `gemini-3.8-flash` when the firm has a
Gemini key and `nil` otherwise: no pin, no ranking. It is asked when the run starts, again when the job runs, and
`JarvisReviewWriter` passes the constant itself to `LlmService.ruby_llm_chat`. `next_after` returns `nil` for a review, and the review
path never calls it: a declined review fails. The model id is a constant in Ruby, not in `config/jarvis_models.yml`, because it is a
rule rather than a setting.

**The verification rule.** A finding is verified when it cites at least one fact, every cited id exists, it does not recommend an
investment move, and every figure and date in it equals one of the cited facts (or a number in a cited fact's label, such as "Investor
101", or in the review's own subject, such as "Call 4"). Figures are read as people write them: Indian or international grouping,
crore, lakh, million and billion words, percentages, spelled-out numbers from two to twenty. Questions and next steps cite nothing, so
each figure in them must equal a fact of the pack. Not built in phase 1: capital distributions, per-remittance payment reads
(`list_capital_remittance_payments`), Outbox drafts from the next steps, thresholds as a house rule (the 10-unit settled tolerance, the
7-day "due soon" and the 25% fee spread are constants).


## Portfolio review business rules (fund portfolio and portfolio company, built Dec 19, 2026)

Prefix PORT. H = happy path, E = edge, X = error. Every row is a scenario in `features/ai/jarvis/jarvis_review_portfolio.feature`
(writer mocked; tool-call endpoint, pack, run job and checks are real). Example data: Fund II (INR) holds Acme Robotics (FMV 60,000,000 of
92,000,000 held), Bolt Foods (cost 15,000,000, FMV 20,000,000, last valued 200 days ago), Cirrus Pay (cost 30,000,000, FMV 12,000,000, valued 30 days ago), Fern Labs (cost 8,000,000, no valuation, FMV zero), Delta Labs (written off, 10,000,000 invested) and Echo Mobility (exited at 8,000,000 on 12,000,000 invested).

**Flow.** "Review the portfolio of Fund II" → `list_funds` gives the id → `start_review` kind `fund_portfolio`. "Review Acme Robotics" →
`list_portfolio_companies` → kind `portfolio_company`. The pack (`JarvisReviewPack::FundPortfolio`, `::PortfolioCompany`) reads
`list_portfolio_holdings` (counts and sums are SQL aggregates over the whole fund; only named lists are capped, largest first, "N of M"), `list_portfolio_investments` (the valuation each held purchase was priced from: valuation_id, date, source), and for a company `list_valuations`, also `list_stock_conversions`,
`list_portfolio_cashflows` (tag Actual, 12 months) and `list_portfolio_kpis`, as the user through `McpToolBridge`. Why: a fund's
holdings are in one currency so they add up in Ruby; a company's positions are in each fund's own currency and are never added.

**Fund portfolio flags** (sections: Holdings and value, Concentration, Losses and exits, Valuations).

| Id | Rule | Severity |
|---|---|---|
| PORT-F1 | One company is 25% or more of the portfolio's FMV (40% or more: high). Said as "of what the fund holds", not of NAV | medium / high |
| PORT-F2 | The five largest are 70% or more of the portfolio's FMV | medium |
| PORT-F3 | One sector holds 50% or more (needs two recorded sectors). Positions with no sector are not a sector: 50% or more of FMV with none is a data-gap flag | medium / low |
| PORT-F4 | Held positions priced in a currency other than the fund's: count and FMV share | low |
| PORT-F5 | Positions written off (nothing left, no proceeds, not converted), counted per position so a written-off CCPS counts although the equity is held: count, cost, share of everything invested (10% or more: high), all from SQL | medium / high |
| PORT-F6 | Sales below cost, full exits and part-sales of positions still held: count, realised loss | medium |
| PORT-F7 | Valued held companies worth less than the cost of what is still held, named with their multiple (a company with no value is PORT-F10, not here) | medium |
| PORT-F8 | Held positions with a valuation but a fair market value of zero although cost remains | medium |
| PORT-F9 | Positions converted into another instrument | low |
| PORT-F10 | Held companies with no valuation on record are carried at zero: one flag, ranked by cost, share by cost. Only on evidence from the holding's own purchases; a failed read is "could not be read" (low) | high / low |
| PORT-F11 | Held companies priced by a valuation (valuation_id, per instrument; oldest instrument governs) over 6 months old: days, source, share of FMV (25% or more: high) | medium / high |
| PORT-F12 | Total FMV below total cost | medium |
| PORT-F13 | The held list is capped (500 largest by FMV): totals and shares use SQL over all; the capped checks say "N of M". Purchases checked for valuation: "N of M" | low |
| PORT-F14 | Category I/II (25%) or III (10%) investee limit, SEBI AIF Regulations: company cost against committed capital, stated as a screen, only when the fund's category is stored | medium |
| PORT-F15 | A feeder fund holding at most one company: concentration, sector and currency checks and valuation ages are skipped, a low flag points to the master | low |

**Portfolio company flags** (sections: Our position, Valuation, Income and conversions, Reporting (KPIs)).

| Id | Rule | Severity |
|---|---|---|
| PORT-C1 | Several funds in several currencies: amounts shown per fund, never added | low |
| PORT-C2 | A fund's holding is worth less than invested (per fund, own currency) or at zero FMV; a holding with no valuation is only PORT-C4 | medium |
| PORT-C3 | A fund wrote the company off / fully exited at a loss | high / medium |
| PORT-C4 | The valuation that prices a held instrument (valuation_id) older than 6 months; an instrument with none is carried at zero | medium / high |
| PORT-C5 | An instrument's manual mark moved 20% or more since the previous manual mark of the same instrument (market and cost rows are not compared), with both values in the instrument's currency | medium / low |
| PORT-C6 | Non-convertible debt held (CCD, OCD, CCPS excluded: no cash coupon) but no Actual income in 12 months | medium |
| PORT-C7 | Conversions: count, latest; a conversion into another company (merger) | low / medium |
| PORT-C8 | Latest KPI report older than its period allows (Month 45, Quarter 120, Half Year 210, Year 400 days; over a year: high); no KPI in 12 months; KPIs switched off or closed to the user is a low "not checked", not "no KPIs" | medium / high / low |
| PORT-C9 | KPIs the firm's own RAG rule rates red in the latest report | medium |
| PORT-C10 | A KPI moved 20% or more: against its better-direction (medium), with it or direction not set (low, "direction not set"); percentage KPIs in points; across zero "turned negative/positive" with no percent. KPI facts keep currency ("currency not recorded" when unknown) | medium / low |

| # | Case | Rule |
|---|---|---|
| PORT-H1 | Which company is too big a share of the fund? | Acme 60,000,000 / 92,000,000 = 65.2%: high; every finding verified |
| PORT-H2 | Totals | FMV and cost of held positions, companies held, share per top company are Ruby numbers |
| PORT-H3 to H6 | Written off, exits at a loss, held below cost, valuations missing or stale | one flag each, named, with counts and shares as facts |
| PORT-H7 | A fund with nothing wrong | the sections say "Nothing flagged." |
| PORT-E1 | A fund with no positions | one medium flag, no totals |
| PORT-E2 | One company, an INR and a USD fund | facts per fund in its own currency; a low flag says they are never added |
| PORT-H9 to H15 | Carried at zero said once; a failed read is not a missing valuation; a fresh mark on another instrument or a cost row does not hide a stale one; written-off CCPS beside held equity; SEBI screen; untagged sectors; feeder fund | as the table |
| PORT-C-scenarios | valuation age (own mark) and move (same source), no valuation, market row not a move, KPIs off, written off, debt without income, KPI overdue, red, zero crossing | as the table |
| PORT-X1 | The writer changes 65.2% to 56.2% | the finding is "not checked" (number_mismatch) |
| PORT-X2 | Another firm's fund or company | "I can't find that fund portfolio / portfolio company in your account.", no run, writer not asked |

Not built (deferred, each needs data the packs cannot read yet): reconciliation of holdings to the ledger/NAV, write-downs since last quarter (needs period snapshots), the age of the FX rate behind foreign FMV (the holding keeps the rate, not its date), unfunded commitments to companies, an income check in the fund review, Cat II listed/unlisted and overseas limits, related-party flags, KPI staleness at fund level (one read over all held companies, risks the row cap), a merger *into* a company, and a share of NAV. Rule numbers above are fixed so they can
be cited; thresholds are constants in the packs, not house rules yet (design §8, question 3).
