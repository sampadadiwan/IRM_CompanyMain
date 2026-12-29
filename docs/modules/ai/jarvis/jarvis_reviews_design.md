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

## Distribution review business rules (journey: review a capital distribution; prefix DIST)

Built as `JarvisReviewPack::CapitalDistribution` (kind `capital_distribution`), scenarios in `features/ai/jarvis/jarvis_review_distribution.feature`
(writer mocked). H = happy, E = edge, X = error. Example: "Distribution 3" of Fund II, dated 10 days ago, approved; Arora (gross 1,000,000, net 900,000,
10%, not completed, no notice), Bhatt (2,000,000 / 1,800,000, 20%, completed, notified), Chopra (3,000,000 / 2,700,000, 30%, completed, notified),
Desai (4,000,000 / 3,600,000, 40%, not completed, notified). Stored gross 10,000,000, net 9,000,000.

Sections: Where the distribution stands, Amounts and totals, Payments, Notices and units. Reads, all as the user through `McpToolBridge`:
`diagnose_capital_distribution`, `list_capital_distribution_payments` (a count and up to 500 rows), `explain_distribution_payment`,
`why_no_distribution_payment`, `why_no_units_redeemed`; the distribution's own gross, net, carry and fee come from the record found through the
user's Pundit scope, and the fund's commitments through the same scope.

| Id | Rule | Severity | Scenario |
|---|---|---|---|
| DIST-H1 | Payments not marked completed: "N of M", the net still to be marked paid, days past the distribution date, the largest named. High on an approved distribution whose date has passed, medium before the date, low when not approved | high / medium / low | not marked completed |
| DIST-H2 | Notice not sent to N of M completed payments. Counted only for completed payments of an approved distribution, not imported (`manual_generation`), whose commitment is not `skip_doc_gen`; when `send_notification_on_complete` is off it says so (low) instead of flagging. Names only when some, not all, were missed | high past the date / medium / low when not approved | notices |
| DIST-H3 | Gross is higher than net: the gap, "taken off between gross and net (tax, expenses, reinvestment)", with the distribution's fee beside it (carry or fee booked as expense/tax-type fees can be inside the gap; `carry_cents` is a legacy field and is not shown). Gross and net are never added. Net above gross is high | low | reconcile |
| DIST-H4 | The diagnosis "Totals" finding (`payment_totals_drift`: Income, FVR, Reinvestment against the payments, who edited which figure and when) is kept with its figures at medium. Separately, the stored gross/net against the payments added up (both are roll-ups of the payments) is only an "app totals out of sync" note, low. Only over a fully read list | medium / low | gross equals payments |
| DIST-H5 | Commitments of the fund that existed before the distribution with no payment row, "N of M commitments", the app's reason for the first 3. Not for evergreen settlements or a partly read list | high approved / medium | LPs with no payment |
| DIST-H6 | A payment whose Income or Face value for redemption (the parts set from the percentage) is more than 0.5% from the median amount per percentage times its percentage: paid, by share, and `explain_distribution_payment` for the first 3 ("3 of N explained"). Gross is not tested (folio fees and unit classes legitimately move it). Not for Upload distributions, not under 3 payments | medium | pro-rata share |
| DIST-H7 | Nothing wrong: sections say "Nothing flagged." | none | clean |
| DIST-E1 | Date passed and not approved: high; its notices and unfinished payments drop to low because nothing can go out | high / low | approved |
| DIST-E7 | An imported distribution (`manual_generation`) is exempt from the not-approved and notice flags | n/a | imported |
| DIST-E8 | The missing-LP check skips Upload and non-generated distributions and uses the commitment date (not created_at) as cut-off; "net not yet marked paid" is the record's distribution amount less its completed amount | n/a | missing LP |
| DIST-E2 | More than 500 payments: "Only N of M payments were read" (low); no reconciliation, missing-LP or share check over the partial list | low | capped |
| DIST-E3 | No payments at all | high if approved, else medium | no payments |
| DIST-E4 | A finding with a wrong figure is "not checked" (shared verifier) | n/a | wrong number |
| DIST-E5 | Units: for up to 10 completed payments of a distribution that carries a face value for redemption, `why_no_units_redeemed`; payments with reasons (not "the fund has no unit types") are one finding. Not covered by a scenario (needs unit types, prices and the unit engine) | medium | none |
| DIST-E6 | Negative net payable; a stated TDS/withholding is only what `explain_distribution_payment` says about gross vs net for the odd payments (no tax column is read) | high | none |
| DIST-X1 | Another firm's, or an unknown, distribution reads as "I can't find that capital distribution in your account." and nothing starts | n/a | another firm; unknown id (jarvis_review.feature X6) |

Not built: Outbox drafts from the next steps, a per-investor TDS table, a comparison with the previous distribution.


## LP review business rules (kind `investor`, design §3.8; rule ids LP-*)

"I'm meeting Arora Holdings: prepare me." `start_review` with `kind: investor` and the investor's id (from `list_investors`) →
`JarvisReviewPack::Investor` reads, as the user: the investor through `Pundit.policy_scope(Investor)` plus `show?` (another firm's
reads as missing), the investor's folios (commitments) through the CapitalCommitment scope, `list_capital_remittances` and
`list_capital_distribution_payments` through `McpToolBridge` filtered to those folios, the investor's KYCs through the InvestorKyc scope
(status and dates only; PAN, bank and address columns are never selected), and `explain_commitment_balance` for the largest 5 folios.
Everything is worked out in Ruby; Flash only writes. Sections: Commitments, Late payments, Notices, Distributions, KYC and onboarding,
Folio currency and balances.

**Definitions.** *Late* = a balance above 10 still owed on a call whose due date has passed, whatever the status word says (a
remittance only reads "Overdue" once verified, so unpaid or paid-but-unverified ones are late and still Pending). *Paid late* = settled
with a payment date after the call's due date. *Repeated lateness* = late or paid late on two or more distinct calls. *Position* is
per fund currency: CapitalCommitment money is in the FUND's currency; a folio held in another currency (`folio_currency`) is flagged
and its `folio_committed_amount` is quoted next to the fund-currency figure, each in its own currency. Money is never added across
currencies.

| Flag | Severity | Section |
|---|---|---|
| Position: committed, called, collected (verified only), uncalled, distributed, one set per fund currency | low | Commitments |
| A folio called for more than committed | medium | Commitments |
| Past due with a balance owed: count, per-currency amount, longest wait, each named call's days late and amount | high | Late payments |
| Late on 2+ calls (still owed plus paid after due date), each named call's days | high | Late payments |
| Payment recorded but not verified | medium | Late payments |
| Call notice not sent on an approved call (high when that remittance is also late) | medium / high | Notices |
| Distribution payments pending (high when past the payment date); completed payments, per currency | medium / high; low | Distributions |
| KYC expired (days since); expiring within 60 days (days until); not verified; folio with no KYC linked | high; medium | KYC and onboarding |
| Onboarding incomplete on a folio | medium | KYC and onboarding |
| Folio currency differs from the fund's | low | Folio currency and balances |
| Stored called/collected differ from the remittances' sums (`matches_commitment_record` false) | medium | Folio currency and balances |
| Only N of M read (commitments, remittances, distribution payments) | low | each section |
| A list could not be read | high / medium | Late payments / Distributions |
| No commitments in any fund the user can see | medium | Commitments |

Example (Arora Holdings: Fund II in INR with Calls 3, 4, 5; Fund III in USD with a folio held in INR): Call 4 due 40 days ago and Call 5
due 10 days ago are unpaid (INR 4,500,000 and 3,000,000 owed); Call 3 was paid 10 days after its due date; so "late on 3 calls". The
Call 4 notice was never sent although the call is approved; one distribution of INR 250,000 is pending 15 days past its payment date;
one KYC expired 20 days ago and another expires in 30 days; Fund III's folio has no KYC linked.

| # | Case | Rule |
|---|---|---|
| LP-H1 | Which calls is the LP late on, by how many days, how much? | high flag; facts: count, per-currency owed, longest wait, days late and amount per named call |
| LP-H2 | Which LPs are late on more than one call? | one flag when late or paid-late calls are 2 or more; each named call carries a days fact |
| LP-H3 | Per-currency position | facts per fund currency; no fact adds currencies |
| LP-H4 | Which call notices were not sent? | approved calls only; high when the remittance is also late |
| LP-H5 | What was paid, what is pending? | completed and pending net amounts per currency; pending past its payment date is high |
| LP-H6 | KYC expired or expiring, folios without KYC, onboarding | status and dates only; no PAN, bank or address in facts or text |
| LP-H7 | The page | sections, severity, facts under each finding |
| LP-H8 | A tidy LP | each clean section says "Nothing flagged." |
| LP-E1 | Folio currency differs from the fund's | both figures, each in its own currency |
| LP-E2 | A wrong number from the writer | kept, "Not checked" (number_mismatch) |
| LP-E3 | More remittances than the review reads | "N of M" flag and fact; no total claims rows not read |
| LP-E4 | No commitments | one medium flag; the run still completes |
| LP-E5 | Spoken line | verified figures only |
| LP-X1 | Remittances cannot be read | a high flag says nothing about late payments or notices was checked; never a clean report |
| LP-X2 | Another firm's investor, or an id that does not exist | "I can't find that investor in your account."; no run, no model call |
| LP-X3 | Flash only | one writer call on `gemini-3.8-flash`, no tools |

Not built: side letters and obligations, last interaction and recent notices (design §3.8), expected capital account balance beyond
the stored-versus-remittances check, thresholds as a house rule (10 tolerance, 60-day KYC window and the 5 balance reads are constants).
The shared line `JarvisReviewPack::NOT_YET` still says "only capital calls" and should be reworded when the branches merge.

**LP review, CFO-review fixes.** Why: the first build quoted counters that count unapproved calls and unpaid money, and flagged the LP for the fund's own gaps. Rules now:

- LP-F1 *Called and uncalled* come from the remittances of APPROVED calls (summed in SQL), fees excluded and noted; *collected* includes fee payments, so called minus collected is not what is owed. Over-called has a tolerance and counts approved calls only.
- LP-F2 *Distributed* is net of completed payments (SQL); the commitment counter is shown separately, labelled "gross allocated, including pending".
- LP-F3 Folios are ranked within each currency; the balance check reads folios round-robin across currencies. The remittance read keeps the newest rows (sorted newest first) and a cap is a medium "N of M" flag.
- LP-F4 *Late* needs an approved call whose notice went out (or a manually generated call). A past-due balance on a draft call is not flagged; on an approved call with no notice sent it is a notice flag that says the investor cannot be called late. Notice flags cover only calls still owing or due within 90 days. The 10 tolerance is applied in the folio currency for foreign-currency folios.
- LP-F5 KYC flags cover only KYCs linked to folios, worded "N of M linked KYCs"; replaced KYCs are ignored.
- LP-F6 Distribution payments are pending only under an APPROVED distribution; others are a low housekeeping flag.
- LP-F7 New checks: overpaid remittances (medium), pending approved distribution while past-due balances are owed (netting, medium).
- Deferred (need new data or sources): units allotted against verified money, late-payment interest and default (`arrear_amount` is not in the tool output), bounced notices, FEMA/FATCA/TDS, side letters and last interaction, commitment amendments and transfers.
- The voice instruction forbids advice on the investor's default, excusal, transfer or commitment.
## Investor onboarding review (kind `fund_onboarding`, built Dec 19, 2026)
Rule ids ONB-*. H = happy path, E = edge case, X = error case. Each row is a scenario in `features/ai/jarvis/jarvis_review_onboarding.feature`
(writer mocked). The CFO's question is "who is blocking the close of this fund, and what do I chase?". The id is the fund's;
`JarvisReviewPack::FundOnboarding` reads the fund, its commitments, the KYCs they point to and the commitments' e-signature documents, all
through the user's Pundit scopes and only the named columns (never PAN, bank or address). An investor-role user is not offered the commitment
and KYC tools, so the fund reads as missing for them. Example: Fund II, six LPs, as in the feature's Background.
| Id | Case | Rule |
| H1 | Commitments whose onboarding is not completed (only when the fund maintains the tick: some commitment has it set) | One flag with the count "N of M", the longest wait (days since the commitment date, or its creation date), the committed amount and its share of the fund's commitments, and each named LP's own days as a fact. High when the longest wait is over 30 days, else medium |
| H2 | A commitment with no KYC linked (`investor_kyc_id` empty) | High: there is nothing to verify, whatever else is true |
| H3 | KYCs not verified | Split by whose move it is. `submission_status` completed (submitted, waiting for the fund) is the fund's to verify; link sent or draft saved is the investor's. Medium when the oldest waited over 14 days, else low. KYCs with required documents missing (`docs_completed` false) get their own medium flag |
| H4 | AML not cleared | `aml_status` present and not `no_match` (a possible match) is high; a KYC with no AML result at all is low |
| H5 | Documents not signed | Read from the commitment's Documents (`sent_for_esign`, `esign_status` in `Document::ESIGN_ACTIVE_STATUSES`), aged from `sent_for_esign_date`; the commitment's own `esign_required/completed` columns are never written by the app and are not read. High when any request has been out over 30 days, else medium. Committed amount unsigned is a fact |
| H6 | Who has more than one thing open | Each commitment collects its blockers (no KYC, KYC unverified, KYC documents missing, AML, KYC expired, documents unsigned; the manual onboarding tick is not counted). Investors with two or more are the chase list, worst first, with their committed amount |
| E5 | No commitment of the fund has `onboarding_completed` | The field is not maintained: one low note, no per-investor flag, and `:onboarding` never counts toward the chase list |
| E6 | A commitment points to a KYC the user's scope hides | Counted and said (medium), not treated as no KYC and not skipped silently |
| E7 | A commitment with no document at all | Low housekeeping: no agreement generated or sent |
| E8 | Approved-call money from an investor not cleared (no KYC, unverified, expired, AML not clear) | High; called (approved calls only, SQL) and collected (verified) are facts |
| E1 | Nothing outstanding | No flags; each section says "Nothing flagged." |
| E2 | KYC expired, or expiring within 60 days | Expired is high (days since expiry as a fact), expiring is medium (days until) |
| E3 | Stuck on the same step | A KYC in link sent or draft saved more than 14 days after `link_sent_at`; the flag says how many were already reminded (`reminder_sent`). High when every one was reminded (a reminder has not worked, a call is needed), else medium |
| E4 | More investors than the named list holds | All the fund's commitments are read (narrow columns); only the named list is capped (6), "and N others" with the count as a fact |
| X1 | Another firm's fund, or an unknown id | "I can't find that fund onboarding in your account."; no run, no model call |
| X2 | A wrong count in the writer's reply | The finding is shown "not checked" (`number_mismatch`); the others stay verified |
| X3 | A document whose e-signature request failed, expired, was cancelled or voided | High: it must be sent again. Ignored when a completed document of the same name exists or a newer request is out |
**Other changes (CFO review).** A `not_sent` KYC is the fund's move with its own bucket, aged from the commitment date. A verified KYC with no AML result is medium (compliance gap); `(a possible match)` only for `potential_match`. Missing KYC documents count as a blocker on unverified KYCs and are a separate low flag on verified ones. Ages are never negative. Read failure is a medium "could not be read", not high.
**Deferred.** Readiness by `fund_close`, SEBI AIF minimum commitment, KYC-entity vs commitment-investor mismatch, FEMA/FATCA checks, feeder-vehicle labelling.
**Limits.** There is no verified-at date, so a verified KYC's age is not known; waiting time for a submitted KYC is `submitted_at`. PAN and
bank check statuses are not read (not exposed to the user's tools). The thresholds (30 days, 14 days, 60 days) are constants.
Nothing is verified, sent or changed by the review; "chase" is the CFO's call.
## Fund review (journey FUND, built Dec 19, 2026)
`JarvisReviewPack::Fund` (kind `fund`, sections: Capital position, Performance, Calls and collections, Portfolio, Deadlines). Reads as the
user and by id: the fund's own totals (committed, called, collected, distributed; uncalled = committed less called, in Ruby),
`list_fund_ratios` (latest, then the one before each ratio), `explain_ratio_change` (at most 3 moved ratios), `why_no_fund_ratio` (at most 4
missing), `list_capital_calls` (due date before today, count + up to 100), `list_portfolio_holdings` (count + up to 500),
`list_fund_deadlines` (default window). IRR is stored as XIRR and shown as IRR; scenario rows are ignored.
Example: Fund II, committed 100,000,000, called 60,000,000, collected 55,000,000; TVPI 1.45x (was 1.60x), no MOIC; Call 4 due 10 days ago with
4,500,000 still due; one position written off.
| FUND-H1 | Capital position | committed; called from APPROVED calls only (their remittances, summed in SQL; the fund counter also counts draft calls); uncalled; collected (verified only); distributed shown as gross declared (the fund counter, includes payments not made), net paid (completed payments of approved distributions) and declared-not-paid (medium when past the payment date). Called above committed is high, with a note that recallable or recycled distributions called again can explain it. No "called but not collected" flag: past-due money is under Calls |
| FUND-H2 | A ratio moved since the previous quarter-end | the previous value is the same ratio at the quarter-end before the latest date (none stored: a low note, no change shown); both ends compared as shown (2 dp); under 0.05x (1.0 percentage point for XIRR) is rounding and not flagged; down is medium, up is low; the main cause (explain_ratio_change) is named for the 3 largest moves; an out-of-date stored ratio is a separate medium flag; ratios older than the latest approved call or distribution are medium |
| FUND-H3 | Ratio names | the fund's figure is the row named exactly TVPI, DPI, RVPI, XIRR or MOIC. Tracking-currency rows ("TVPI (USD)") and labelled ones ("TVPI - Gross", "Net IRR") are variants: listed separately under their own name (low flag), never as the main figure, and they count as "stored" for that ratio. A basis fact says TVPI/RVPI/XIRR are after fees and costs and before carry at LP level, and MOIC gross on investments. A ratio with no row is medium with the why_no_fund_ratio reason; none at all is high (FUND-E1) |
| FUND-E2 | IRR with no defined rate | medium, "not defined", never 0 |
| FUND-E3 | Latest ratio date older than 100 days | medium, the age is a fact |
| FUND-H4 | LPs past due on approved calls | per LP, from the remittances (call + other fee - verified payments, as lp_due_amount); high; count, total, days the oldest is late, up to 6 named largest first with amount and days. Paid in full but not yet verified is a separate low flag ("not a default"). Amounts are read in cents, never from formatted text |
| FUND-H5 | Calls past due and not approved | medium (housekeeping, not money at risk); "N of M" named, longest first; imported and manual calls exempt |
| FUND-H6 | Positions | held / exited / written off counted; cost, FMV, unrealised gain of the held ones; each position held below cost named with the shortfall (medium; a net total would let winners hide losers); each written-off position named with what was invested (medium) |
| FUND-E4 | Held at zero FMV with a cost | medium, named |
| FUND-E5 | More positions than read | low flag "N of M"; no holding totals at all |
| FUND-H7 | Deadlines | read from a year back (or the fund's start, if later) to 30 days ahead with capital calls excluded in the query; overdue high, due in 30 days low; "N of M" named; a low note if the 500-row read is full |
| FUND-H8 | Feeder / master | low flag naming the other fund(s): do not add them; a feeder with no positions says its exposure is through the master; ratios are never averaged across funds |
| FUND-X1 | Snapshot fund | reads as missing: "I can't find that fund in your account." |
| FUND-X2 | Another firm's fund | the same words; no run, no model call |
| FUND-X3 | Model | Gemini 3.8 Flash only, one call, no tools |
Not built: NAV trend, top-10 holdings concentration, stale valuations (needs a policy threshold, §8), expiring KYCs, `compare_folio_with_fund`.
Thresholds (100 days stale ratios, 30 days ahead, 10-unit settled tolerance, 6 named) are constants.
## KPI business rules (KPI comparison across portfolio companies, §3.6)
H = happy path, E = edge case, X = error case. Every row is a scenario in `features/ai/jarvis/jarvis_review_kpi.feature` (the writer is
mocked). Example data: Revenue, quarterly, crores INR, newest quarter 2026-09-30. Acme (reports it as "Net sales"): 80 a year ago, 100, 120,
budget 118. Bolt: 200, 200, 140, budget 200. Cobalt: 50, 55. Delta: 90 at 2026-03-31 only.
**Flow.** "Compare revenue across my portfolio" -> Gemini Live calls `start_review` with `kind: kpi_comparison`, optionally the fund's `id`
(from `list_funds`; none means every company the user can see) and `kpis` (standard names; default Revenue, EBITDA, Gross margin, and a default
that nobody reports is not mentioned). The pack reads `list_portfolio_kpis` as the user, one standard KPI at a time
(`investor_kpi_mapping_standard_kpi_name_eq`), Actuals, **approved rows only**, from the newest period any company reported (never after
today) back 13 months, newest first. When the window holds more than the read limit (500) each company is read on its own, so a late company
and the year-ago comparison are never cut. Budgets are read for exactly the newest date, so full-year plans dated later never use up the read. Rows now carry `as_of_date` (ISO) and `portfolio_company_id`, because the formatted `as_of` is locale text.
| KPI-H1 | Who is growing and who is shrinking | One point per company, date and period (duplicates flagged, the latest entered wins); auto-calculated rows are not reported figures. A change across a sign flip has no percent ("turned to a loss/profit"); a base under 1 percent of the median figure is not ranked; a move of 10 times or more inside one company is a possible keying error and is not ranked. Direction comes from `rag_direction`: with none set nothing is judged good or bad (a fall is medium at most) and the flag says so. Converted figures also show the change in the company's own currency (`original_value`), so the exchange-rate share is visible. Latest value per company against the previous period of the same series and the same period last year, worked out in Ruby (percent; percentage points for a percentage KPI). Acme +20.0, Cobalt +10.0, Bolt -30.0. A fall of 20 percent or more is high, any fall medium, growth low. A change is stored as a magnitude and written "up"/"down" (a minus sign is not a figure to the verifier) |
| KPI-H2 | Who is late | A company whose latest period is more than a third of a period before the newest one any company reported (a 29 Sep report is not late): medium, high at 2 or more periods behind. Delta: last reported 2026-03-31, 2 quarters behind. A company with nothing in the window is looked up on its own: last date, or "never reported an approved figure" (high). If even the newest period ended more than a period plus 45 days ago, a medium "overdue for everyone" flag. Companies whose holdings are all exited, written off or converted are not compared |
| KPI-H3 | Off plan | Budget and actual for the same company and date, same unit: more than 10 percent (5 points for a percentage KPI, in points) on the wrong side (direction from `rag_direction`; "away from it" when not set, medium) is medium, twice as far high when the direction is known. Budgets that could not be read say so (medium); no budget for the date says so (low), and "all within" says how many have no budget. Bolt actual 140.0, budget 200.0, 30.0 percent below |
| KPI-H4 | Below the firm's own RAG threshold | The stored `rag_status` of the newest figure: red is high, amber low, each with its red threshold and what it is judged against (the figure itself, its prior period, a tagged report) |
| KPI-H5 | Percentage KPI | Changes are differences in points, never a percent of a percent |
| KPI-H6 | Default KPIs | Revenue, EBITDA, Gross margin where reported |
| KPI-E1 | Left out | One period type (the most common), one data type + denomination + currency (the most common): the rest are listed with the reason (other unit, other period, no figure). Low |
| KPI-E2 | One figure only | No growth is worked out for a company with no earlier period in the same unit (a zero base has no percent change) |
| KPI-E3 | A named KPI nobody reports | Medium flag; a default KPI nobody reports is silent unless none of the defaults exist |
| KPI-E4 | A fund | Companies of the fund's portfolio investments, through the user's Pundit scope |
| KPI-E5 | More figures than one read | Read company by company; "Only N of M figures were read" (medium) only if companies are still cut |
| KPI-X1 | A fund the user cannot see | "I can't find that KPI comparison in your account."; no run |
| KPI-X2 | Another firm's company | Never read (Pundit scope of the tool) |
| KPI-X3 | A figure the writer changes | Not checked (`number_mismatch`), never spoken |
Not built: the chart spec (one chart per currency), a margin from two KPIs, a different "stale" or off-plan threshold as a house rule
(`STALE_PERIODS`, `SHARP_FALL`, `OFF_PLAN` are constants in `JarvisReviewPack::KpiComparison`).
## Note / summary skill (journey: "write a note on the KPI performance for investors"; rule ids NOTE-*)
**The journey.** After a few lookups ("Revenue by company for the last two quarters"), the user says "write a note on the KPI performance for
investors" or "summarise this for the IC". Jarvis calls `write_note(about, audience)` with audience `investors` or `internal`. A note is a
review whose evidence is the sitting, not a record: the pack is built from the session's `JarvisResultCache` lookups (and which of them
`JarvisDrawnScreens` put on screen), so it reads nothing new and every figure is one the user could already see. The same Flash writer
(`JarvisReviewWriter::NOTE_BRIEF`, one call, no tools) writes a title and 3 to 6 short paragraphs from the flags; `JarvisReviewVerifier` checks every
figure against the facts the paragraph cites. It is delivered like a review (card, Ready answers, `/jarvis_deep_runs/:id`) marked "Draft -
check before sending" with Copy and Print, and is never sent anywhere. With no lookup in the sitting the tool answers "Ask me the questions
first" and no run, no model call and no daily allowance is used.
| Id | Rule |
|---|---|
| NOTE-H1 | KPI rows (columns `as_of`, `value` and a company column) are grouped by company, metric, period type, unit and currency; budget rows (report tag Budget, or a budgets scope) are dropped. Per group the latest value against the period just before it, only when the two are consecutive for the period type (monthly 1, quarterly 3, yearly 12 months). The row's own `display_value` and `percentage_change` are used when present. Values read as the row shows them (with unit and currency), negatives as "minus" with a magnitude fact. |
| NOTE-H2 | Severity follows the metric's own `rag_direction`: a move the wrong way and large (10% or more, 5 percentage points for a "%" metric, or a sign flip) is medium; every other move is low; a metric with no direction is never called bad and the flag says so. A percentage metric's change is in percentage points; a change across a sign flip has no percentage ("turned negative"). Moves are ranked wrong-way first, tiny bases last, then by size; 6 are described, "6 of N" is stated. |
| NOTE-H3 | Internal notes name companies whose latest period is older than the newest period in the data of the SAME period type (medium, "Points to chase"), the metrics with one period only, and the metrics not compared (not consecutive, or period type missing). |
| NOTE-H4 | Totals only for additive money columns (not cumulative, snapshot, per-unit, rate or committed columns), only in one currency each, split by the lookup's status column (a pending row is never "collected"), never across funds. A highest and lowest row only inside one currency, only in an internal note, and never named by a status, fund, currency or date column. |
| NOTE-H5 | The "Data as of" line is Ruby's and is the figures' own dates (newest KPI period, valuation / NAV / report dates), per answer when they differ; never the day an answer was fetched. When the answers carry no date it says so. |
| NOTE-E1 | A lookup the cache holds only part of is used for nothing: no total, ranking, change or reporting date is worked out from it; an internal note says "Only N of M rows were read". |
| NOTE-E2 | Rows with no value in a numeric column are counted and flagged medium, internal notes only; never read as zero. |
| NOTE-E3 | The same query asked twice counts once (newest). With a topic, only lookups whose tool name shares a word with it (else all); at most the newest 8, those drawn on screen first. Two lookups of one tool get "(a)" and "(b)" in their fact labels. KPI rows from overlapping lookups are merged before comparing. The card lists the answers used and when each was read. |
| NOTE-E4 | A paragraph whose figure no cited fact backs, or that forecasts, promises or recommends (will, expect, on track, exit, trim, double down, consider selling, ...), is "Not checked" and left out of Copy; the card says how many are left out. The same words replace a title and mark a question or next step not checked. |
| NOTE-E5 | `JarvisReviewNumbers` is not loosened: a negative value is never backed by its magnitude; the pack states it as "minus" with a "below zero by" fact. |
| NOTE-E6 | An investor note uses only investor-safe lookups (KPIs, valuations, holdings, fund NAVs and ratios), about ONE fund (the newest lookup's), has no Notes on the data, no per-investor or per-row names and amounts, no questions or next steps, and never says "sitting". |
| NOTE-X1 | Nothing looked up: "Ask me the questions first"; no run. For investors with no investor-safe lookup, a different message. |
| NOTE-X2 | An audience other than `investors` or `internal`: Jarvis is told to ask who the note is for; no run. |
| NOTE-X3 | Flash only on the firm's own Gemini key, as every review: no key, no note. `start_review` with kind `note` is told to call `write_note`. |
| NOTE-I1 | Instruction: a request for a note or summary calls `write_note` and is never answered with only a table; a follow-up keeps the subject the user was on (after KPI questions about companies, "performance" means their KPIs, not fund ratios). |
Deferred (need data the app does not hold in the lookups): a due date and grace period for "has not reported"; reports submitted but not approved; companies
with no KPI rows at all; a per-company confidentiality marker for KPIs under NDA; a CFO-set materiality floor per metric.
Scenarios: `features/ai/jarvis/jarvis_review_note.feature`. Not built: a note from a record's page rather than the sitting, a note in a
firm's own template, sending or saving the note.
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
| PORT-C1 | Several funds in several currencies: amounts shown per fund, never added | low |
| PORT-C2 | A fund's holding is worth less than invested (per fund, own currency) or at zero FMV; a holding with no valuation is only PORT-C4 | medium |
| PORT-C3 | A fund wrote the company off / fully exited at a loss | high / medium |
| PORT-C4 | The valuation that prices a held instrument (valuation_id) older than 6 months; an instrument with none is carried at zero | medium / high |
| PORT-C5 | An instrument's manual mark moved 20% or more since the previous manual mark of the same instrument (market and cost rows are not compared), with both values in the instrument's currency | medium / low |
| PORT-C6 | Non-convertible debt held (CCD, OCD, CCPS excluded: no cash coupon) but no Actual income in 12 months | medium |
| PORT-C7 | Conversions: count, latest; a conversion into another company (merger) | low / medium |
| PORT-C8 | Latest KPI report older than its period allows (Month 45, Quarter 120, Half Year 210, Year 400 days; over a year: high); no KPI in 12 months; KPIs switched off or closed to the user is a low "not checked", not "no KPIs" | medium / high / low |
| PORT-C9 | KPIs the firm's own RAG rule rates red in the latest report | medium |
| PORT-C10 | Every latest KPI is stated as a figure: latest value (display value, unit, currency) and period end date, previous value and date (the real previous report; the stored change only when none is on record), and the change (percent; points for percent KPIs; "turned to a loss/profit" across zero). Direction: the firm's rag_direction, else a default by standard/own name (higher is better: revenue, sales, income, gmv, arr, mrr, ebitda, pat, profit, net profit, gross margin, ebitda margin, margin, cash, customers, users, aum; lower: burn, cash burn, debt, churn, cac, dso, loss). Better way: info; wrong way 10%+ (5 points): medium, smaller: low. Unknown names: low from 20%, "direction of better not set" | info / medium / low |
| PORT-C16 | Our position, always per fund in the fund's currency: "Fund X holds <instruments> (N units): cost of what is held, fair value (as of the valuation date), multiple, unrealised gain; realised so far" | info |
| PORT-C17 | A valuation move states what it did to the fair value of the units held (same currency only); up is info, down medium. Valuation against revenue/EBITDA (latest change 10%+): opposite way = medium "ask what the valuation rests on", same way = info | medium / info |
| PORT-C18 | Severity "info" (ordered last) is a statement, not an issue: written up and checked, not a chip on the card, never "Nothing flagged". Fact labels in the company review drop the company-name prefix. The writer's questions must name a figure or date; next steps are never settings chores |  |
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
