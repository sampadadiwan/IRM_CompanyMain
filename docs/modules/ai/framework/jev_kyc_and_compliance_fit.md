# JEV in KYC and Compliance: Where It Fits, Where It Doesn't

**Status:** Research / not adopted
**Date:** 2026-12-10
**Builds on:** [`jev_decision_model_evaluation.md`](jev_decision_model_evaluation.md) (2026-09-26 evaluation for support agents)

---

## The short answer

- **JEV is not used anywhere in CapHive today.** No code, gem, credential or setting refers to it. The only mentions are
  the 2026-09-26 evaluation doc and one decision in the compliance change (`U1: Compliance module is generic across
  funds; JEV is not part of it`).
- **KYC:** JEV **cannot do extraction**: it returns decisions, not field values. It **could** do one part of
  *validation*: "is this upload really a PAN card?" is a yes/no question, which is JEV's shape. But that would send
  identity documents to a US-hosted vendor whose image input is still marked experimental. **Not now.**
- **Compliance:** this module was designed so that **AI never decides pass or fail**. AI only reads facts, a person
  confirms them, and plain code compares them. JEV is a decision model, so there is no decision left for it to make.
  The one honest fit is a **reviewer hint** ("this quote may not support this value"), and a few lines of
  deterministic code would do most of that job. **No.** Decision U1 stands.
- Most of what made JEV attractive (a closed answer space, no regex JSON parsing) is **already available without a new
  vendor**: RubyLLM's `with_schema` structured output. Compliance uses it already. The KYC agents don't yet.
- **Where it really fits (§9) is mostly outside today's AI code:** matching short text against a closed list of our own
  records where a fuzzy-match score guesses today. Examples: deal email → stakeholder, bank deposit → remittance,
  KPI row label → fund KPI, obligation categories.

```mermaid
flowchart LR
    Q{{"Use JEV?"}}
    Q --> K1["KYC extraction<br/>(read PAN, DOB, address)"]:::no
    Q --> K2["KYC validation<br/>(is this a PAN card?)"]:::maybe
    Q --> K3["KYC field vs document<br/>(does the form match?)"]:::no
    Q --> C1["Compliance pass / fail"]:::no
    Q --> C2["Compliance fact reading"]:::no
    Q --> C3["Compliance reviewer hint<br/>(quote vs value)"]:::maybe
    classDef no fill:#b71c1c,stroke:#ef9a9a,color:#fff
    classDef maybe fill:#e65100,stroke:#ffcc80,color:#fff
```

---

## Contents

1. [Key concepts](#1-key-concepts)
2. [What JEV is: the web research](#2-what-jev-is-the-web-research)
3. [How KYC uses AI today](#3-how-kyc-uses-ai-today)
4. [JEV against each KYC step](#4-jev-against-each-kyc-step)
5. [How Compliance uses AI today](#5-how-compliance-uses-ai-today)
6. [JEV against Compliance](#6-jev-against-compliance)
7. [The cheaper alternative: structured output](#7-the-cheaper-alternative-structured-output)
8. [Risks that apply to both](#8-risks-that-apply-to-both)
9. [Where JEV really fits in the app](#9-where-jev-really-fits-in-the-app)
10. [Recommendation](#10-recommendation)
11. [FAQ](#11-faq)
12. [Sources](#12-sources)

---

## 1. Key concepts

| Term | Meaning here |
|---|---|
| **Generative model (LLM)** | Writes text. Asked "what is the PAN on this card?" it answers `ABCPK1234F`. Everything CapHive does with AI today uses one (via `LlmService` / RubyLLM). |
| **Decision model** | Does not write text. You give it facts (`state`) plus questions with **fixed answer options**, and it returns which option it picks and how likely each one is. JEV is one. |
| **`noul`** | JEV's yes/no question. Returns a **probability of yes** (0.0–1.0), not a true/false. 0.5 means "genuinely unsure". |
| **`choice`** | Pick one of 1–255 named options. Returns the pick, a probability for every option, and a confidence. |
| **`score`** | Rate on 2–10 ordered levels. The answer may land *between* levels (a weighted average). |
| **Confidence** | How *decisive* JEV was (shape of its probability spread), **not whether it is right**. OpenRouter's docs say this explicitly. |
| **Calibration** | A model is calibrated if, of all the times it says 80%, it is right about 80% of the time. That claim comes from the vendor; independent evidence is mixed (§2.3). |
| **Extraction** | Reading a *value* out of a document (the PAN number, the approved amount). |
| **Validation** | Judging a document (is it the right kind? is it legible? does it match the form?). |
| **Structured output** | Telling the LLM "reply only in this JSON schema", enforced by the provider. Removes "the reply wasn't JSON" bugs without changing vendor (§7). |
| **Fact (compliance)** | A typed value read from a document (e.g. `amount_approved = 150000000`), stored with the quote and page it came from, unconfirmed until a person confirms it. |

---

## 2. What JEV is: the web research

### 2.1 The product

- Built by **TypeSafe AI**. They call it a "System One" model: fast and narrow, and it never writes prose.
- Reached through intermediaries as well as directly: **OpenRouter** (`/api/alpha/decisions`), **Vercel AI Gateway**,
  **AIML API** (`/v1/decisions`). The 2026-09-26 evaluation looked at `jevai.org`, which turned out to be a community
  site, not the vendor.
- Request = `model` + `state` (string, JSON object or array) + `questions`. Response = one typed answer per question.
- Question types: `noul`, `choice`, `score`, plus an experimental `box`.
- A question can come back as `"type": "refusal"`. OpenRouter's guidance: treat that as unanswered and **fail closed**.
- **No reasoning trace.** You get a probability, never an explanation (OpenRouter FAQ).

```mermaid
sequenceDiagram
    participant App as CapHive
    participant J as JEV
    App->>J: state = "document text / facts"<br/>questions = { is_pan_card: noul }
    J-->>App: { is_pan_card: 0.97 }  (no explanation)
    App->>App: threshold: ≥ 0.9 pass · ≤ 0.2 fail · else ask a person
```

### 2.2 Limits that matter for documents

| Item | What the sources say |
|---|---|
| **Input** | Text and JSON work everywhere. **Images: PNG/JPEG, 256–1568 px per side, ≤ 16 MiB**, and AIML says plainly *"TypeSafe: not production-ready yet"* for image input. **PDF: not supported**, so it would have to be rendered to images first. |
| **Context window** | **Conflicting:** 32,000 tokens (Vercel) vs 262,144 (AIML). The community API had a 32 KiB body cap. Unresolved. |
| **Output** | Decisions only. No text, no values. |
| **Latency** | Vendor claims "well under a second" (example response: 96 ms). |
| **Price** | $0.042 per million input tokens; output is free. Very cheap. |

### 2.3 What independent research found

All three are arXiv preprints from Sep–Oct 2026, not yet peer reviewed.

| Paper | Finding | Why it matters to us |
|---|---|---|
| *Evaluating and Benchmarking the System One Model Jev* (2609.37647, jev-1.13.0, 37 datasets, 346k requests) | 95–99% on easy public benchmarks; `choice` probabilities "well calibrated". **Worse on fine-grained labels, noisy labels and rubric judgements.** Binary (`noul`) thresholds needed tuning (micro-F1 moved from 0.50 to 0.75 on a legal-terms dataset). | KYC/compliance judgements are fine-grained and domain-specific, the weak side. Any threshold would have to be tuned on our own data. |
| *Type-Safe Is Not Error-Free* (2609.26758) | The answer can change with the **option's name** even when its definition stays the same: yes/no names flipped decisions by **up to 70.4 points** more than 0/1 names. Type errors stayed at 0%. | "Always returns valid JSON" says nothing about being right. How a question is worded would itself be a risk. |
| *Are AI Decision Models Biased? A Case Study of Jev* (2610.19619, 41,500 responses) | The chosen answer was mostly stable, but **probabilities moved with irrelevant numbers and option order**. A basic probability rule (conjunction) was broken in **54%** of 15,000 responses. | Exactly the "probability as a threshold" use we would want. A number can drift for reasons unrelated to the document. |

### 2.4 Data handling (vendor's own pages)

- **Hosted in the United States.** No regional hosting is stated.
- Privacy policy: input is **not used to train models**. It is kept "as long as reasonably necessary".
- **Zero data retention, SOC 2 Type II and a BAA are enterprise-plan only** ("Talk to us").
- **No DPA is published.** Retention and privacy terms through OpenRouter, Vercel or AIML are separate and were not
  checked.
- The vendor's own framing: *"Treat probabilities as signals, not authorization."*

---

## 3. How KYC uses AI today

Two support agents, both using a **generative** LLM through RubyLLM. Neither uses structured output: each asks for
JSON in the prompt, strips code fences, then calls `JSON.parse`.

```mermaid
flowchart TD
    U[Investor uploads documents] --> X["KycDocExtractorAgent<br/>(extraction: fill the form)"]
    X -->|"value per field"| F[InvestorKyc fields]
    F --> O["KycOnboardingAgent<br/>(verification pipeline)"]
    O --> S1[Field completeness<br/>plain code]
    O --> S2[Document presence<br/>plain code]
    O --> S3["Document validity<br/>LLM: does it match its label?"]:::ai
    O --> S4["Field ↔ document consistency<br/>LLM extracts, code compares"]:::ai
    O --> S5[Expiry<br/>plain code]
    O --> S6[AML trigger<br/>external API]
    classDef ai fill:#0d47a1,stroke:#90caf9,color:#fff
```

| Step | Where | What the AI does | What decides |
|---|---|---|---|
| **Extraction** | `kyc_doc_extractor_agent.rb:209` `extract_json_from_document` | Reads values (PAN, name, DOB…) from a document and returns `{"PAN": "ABCPK1234F"}` | Code writes the value unless it is blank or "N/A"-like (`usable_value?`, `:174`); `overwrite_mode` decides blank-only vs always (`:88`). **No trust check.** |
| **Document validity** | `kyc_onboarding_agent.rb:610` `validate_single_document` (prompt at `:135`) | Answers `{"matches": true/false, "explanation": "…"}`: is this upload really a "PAN Card"? | **The LLM's boolean directly** raises a `:blocking` "Invalid PAN Card" issue. Unparseable reply → `:warning` "Could not ascertain". |
| **Field ↔ document** | `support_agent_helper.rb:11`, compare at `:156` | Extracts values from the document | **Plain code** compares them with the form (whitespace/case-insensitive strings, parsed dates, decimals). |

---

## 4. JEV against each KYC step

### 4.1 Extraction: no fit

- JEV returns probabilities over options *we* supply. It cannot return `ABCPK1234F`, an address or a date.
- **Worked example:** an investor uploads a PAN card.
  - Today: the LLM returns `{"PAN": "ABCPK1234F"}` → written into `InvestorKyc.PAN`.
  - With JEV: there is no question we could ask whose options include an unknown PAN. **Not possible.**
- The only JEV-shaped piece would be a second call, "is this extraction trustworthy enough to write?" (the 09-26 doc's
  §4.5). But JEV would then need the document too, so the PII still leaves the network, and we would gain only a
  probability that §2.3 says can drift.

### 4.2 Document validity: right shape, wrong time

This is the one KYC step that really is a decision. "Is this a PAN card?" is a `noul`. "Which document is it?" is a
`choice`.

**Worked example: investor Rajesh Kumar uploads his Aadhaar card into the "PAN Card" slot.**

| | Today (LLM) | With JEV |
|---|---|---|
| Question | Prompt: *"The document is labeled as 'PAN Card'. Does it match this label? Reply strictly in JSON…"* | `choice` over `{pan_card, aadhaar, passport, bank_statement, other}` with the page image as `state` |
| Reply | `{"matches": false, "explanation": "This is an Aadhaar card"}` | `{choice: "aadhaar", probabilities: {aadhaar: 0.93, pan_card: 0.04, …}, confidence: 0.88}` |
| Result | `:blocking` "Invalid PAN Card" + explanation shown | Same block, plus "looks like an Aadhaar" (the top option), but **no free-text explanation** |
| Bad reply | Model wraps JSON in prose → `JSON::ParserError` → `:warning` "Could not ascertain PAN Card" | Can't happen: the answer is always one of our options (or a `refusal`) |
| Unsure case (blurred scan) | LLM still says true or false; we can't tell how sure it is | `pan_card: 0.55` → could route to a **"needs a person"** band instead of blocking |

What JEV would really add: the **third band** (pass / ask a person / fail) from a probability.

Why still no:
- **The upload is an identity document**, which is the most sensitive data we hold. It would go to a US-hosted vendor with
  no published DPA and zero-retention only on an enterprise plan.
- **Image input is "not production-ready"** by the vendor's own label, and KYC uploads are mostly PDFs. We would have to
  render each page to PNG first.
- **Fine-grained, domain-specific labels are where JEV is weakest** (§2.3). Telling an "old-format PAN" from a "PAN
  acknowledgement slip" is exactly that.
- **No explanation.** Today the investor sees *why* the upload was rejected. JEV gives a number.
- The parse-error bug is fixable today with structured output (§7), with no new vendor.

### 4.3 Field ↔ document consistency: no fit

- The *comparison* is already plain code (`compare_extracted_with_model`), which is better than any probability for
  "does `ABCPK1234F` equal `ABCPK1234F`?".
- The AI part of this step is extraction (§4.1), which JEV can't do.
- A possible narrow use: fuzzy **name** matching ("Rajesh K. Kumar" on the PAN vs "Rajesh Kumar" on the form).
  Today that is a strict whitespace/case comparison, so it raises a mismatch. A `noul` "same person?" could soften it.
  But that is a **policy** question (how loose may a KYC name match be?), and a probability that moves with option names
  is a poor place to hide a policy.

---

## 5. How Compliance uses AI today

The Compliance module (`app/packs/funds/compliance/`) was designed with one hard rule, stated in
`compliance_content_check.rb`: ***"AI never decides pass or fail (it only read the facts, once, earlier)."***

```mermaid
flowchart LR
    D["IC note uploaded<br/>to the fund"] --> R["DocumentFactReader<br/>LLM reads declared facts<br/>+ quote + page"]:::ai
    R --> F["DocumentFact<br/>status: ai_read"]
    F --> P["Compliance editor<br/>confirms or corrects<br/>(DocumentFactConfirm)"]:::human
    P --> C["ComplianceContentCheck<br/>plain rules:<br/>record_within_fact, quorum,<br/>names_disjoint…"]
    C --> O["Pass / Fail /<br/>Needs review"]
    W["'Describe in words'"] --> DR["ComplianceCheckDrafter<br/>LLM drafts check fields"]:::ai
    DR --> H["Person reviews,<br/>test-runs, saves"]:::human
    classDef ai fill:#0d47a1,stroke:#90caf9,color:#fff
    classDef human fill:#1b5e20,stroke:#a5d6a7,color:#fff
```

| AI use | Where | What the AI does | Guard rails already in the code |
|---|---|---|---|
| **Read facts** | `document_fact_reader.rb` | Reads only the declared fact keys from one document, with an exact quote and a page number for each | `with_schema` structured output (`:102`, enum of fact keys); values parsed as their type; document treated as untrusted; **every fact `ai_read` until a person confirms** |
| **Draft a check** | `compliance_check_drafter.rb` | Turns "investment in one company ≤ 10% of commitments" into the check's fields | `with_schema`; validated like form input; nothing saved until a person saves it |
| **Duty notes** | `compliance_document_duties.rb` | Writes notes on what changed in a new PPM version | Duty stays Due until a person marks it done |
| **Pass / fail** | `compliance_check_evaluator.rb`, `compliance_content_check.rb` | **None.** Plain code | Never raises; missing data → "Could not check", never a pass |

---

## 6. JEV against Compliance

### 6.1 Pass / fail: no, by design

**Worked example: IC note approving ₹15.00 cr for Acme Pvt Ltd; the fund has invested ₹18.00 cr.**

1. `DocumentFactReader` reads `amount_approved = 150000000`, quote *"approved an investment of up to INR 15 crore"*, page 2.
2. Meera (compliance editor) confirms it.
3. `record_within_fact` compares: ₹18.00 cr > ₹15.00 cr → **Fail: "₹3.00 cr over approved"**.

Where would JEV go? Step 3 is arithmetic. A probability for "is 18 > 15?" is strictly worse than `>`. The same
reasoning made the 09-26 doc reject JEV for `FmRunQueryTool`: **never use a probabilistic check where a deterministic
one already exists.** A regulator-facing result also needs working a person can follow ("₹18.00 cr vs ₹15.00 cr"),
and JEV gives no explanation.

### 6.2 Fact reading: no

Reading is extraction (values, quotes, pages), which is the same no as §4.1. It already uses structured output, so the
"unparseable reply" problem JEV would solve is already solved here.

### 6.3 Check drafting: no

The drafter's output is a dozen structured fields (measure, filters, limit, unit, citation, plain-English description),
which is generation, not a decision. Its one enum-like field (`kind: limit | duty`) is already schema-constrained.

### 6.4 The one plausible spot: a reviewer hint

Before Meera confirms a fact, a hint could flag **"this quote may not support this value"**.

**Worked example: the AI misreads crore.**

- Document: *"approved an investment of up to INR 15 crore"*.
- AI reads `amount_approved = 15000000` (₹1.50 cr, one zero short). The audit trail later shows exactly this kind of
  correction ("AI read ₹1.50 cr → Meera set ₹15.00 cr", worked example E67).
- A JEV `noul` "Does the quote state this value?" with state `{quote, value: "₹1.50 cr"}` → 0.08 → the fact gets a
  *"check this one"* badge.

Why it still isn't worth a new vendor:
- **A person already confirms every fact.** The hint only reorders attention; it decides nothing.
- **Deterministic code covers the common case:** parse the number and unit ("15 crore", "₹15,00,00,000") out of the
  quote and compare with the value. That is cheap, explainable, and the data never leaves the network.
- The quote is from a fund's IC note or PPM: confidential, and it would go to a new US vendor.

### 6.5 Decision U1 stands

`openspec/changes/archive/2026-11-06-fund-compliance-monitoring/decisions-and-assumptions.md:30` records *"JEV is not
part of it"*. Nothing in this research changes that.

---

## 7. The cheaper alternative: structured output

JEV's first selling point in the 09-26 doc was *"the answer space is closed"*. With **no new vendor**, RubyLLM gets the
same result:

```ruby
# Compliance already does this (document_fact_reader.rb:102)
LlmService.ruby_llm_chat(entity: @entity).with_instructions(INSTRUCTIONS).with_schema(schema).ask(message)
```

What that would mean for KYC document validity (a sketch, not a change made):

| | Today | With `with_schema` |
|---|---|---|
| Prompt asks for | `{"matches": true/false, "explanation": "…"}` in prose | Same fields, **enforced by the provider** |
| Reply in a code fence / with prose | `JSON::ParserError` → "Could not ascertain" warning | Can't happen |
| Third "unsure" band | Not possible | Add `verdict: enum[match, mismatch, unsure]`. Not a calibrated probability, but an explicit "ask a person" |
| Data leaves to | The entity's existing LLM provider | Same, **no new vendor** |

What structured output does *not* give is a **calibrated probability**. That is the only thing JEV adds, and §2.3
shows it is the part with the weakest independent evidence.

---

## 8. Risks that apply to both

| # | Risk | Detail |
|---|---|---|
| 1 | **PII / confidential data to a new US vendor** | KYC = identity documents; compliance = IC notes, PPMs. No DPA published; zero retention only on enterprise. Needs a DPA decision before any engineering. |
| 2 | **IN and US data residency** | Indian investor KYC would go to US hosting. The two environments are independent; any vendor setup would need deciding per environment. |
| 3 | **Probabilities that drift** | Option names, option order and irrelevant numbers move the output (§2.3). A threshold tuned today can quietly stop working. |
| 4 | **No explanation** | Investors and compliance editors are shown *why* today. JEV would replace that with a number. |
| 5 | **Experimental image input, no PDF** | The core KYC input type isn't supported natively. |
| 6 | **Floating model versions** | `typesafe/jev` is an alias; the sources advise pinning a version. Every JEV upgrade would need threshold re-checks. |
| 7 | **"Signals, not authorization"** | The vendor's own caveat. Neither a KYC block nor a compliance pass/fail should ever rest on it alone. |

---

## 9. Where JEV really fits in the app

Sections 3–6 looked only at KYC and Compliance. This section looks at the **whole app**: all ~50 LLM call sites, plus
the rule-based matching code that uses no AI at all. The best fits turned out to be mostly in the second group.

### 9.1 The fit test

A spot fits JEV when **all** of these hold:

| # | Test | Why |
|---|---|---|
| 1 | **The answer is one of our own records**: the investors on a deal, the remittances in one call, the KPIs a fund tracks | A `choice` can only return an option we supplied, so it can never invent a record. |
| 2 | **The input is short text**: a bank narration, an email line, a spreadsheet row label | Avoids the experimental image input, the missing PDF support and the context-window question (§2.2). |
| 3 | **A fuzzy rule with a "needs a person" band already exists** | The probability replaces a hand-tuned similarity score. What the app does with the answer stays the same. |
| 4 | **There are many rows, so speed and cost matter** | The one thing `with_schema` (§7) can't match. An LLM call per deposit or per email is slow and expensive; JEV is sub-second and fractions of a cent. |
| 5 | **A wrong answer is cheap to undo, or a person confirms it** | "Signals, not authorization" (§8 #7). |

The option-name bias found in §2.3 matters **less** here than in KYC or compliance. In name matching the name *is* the
thing being compared, which is part of why these spots fit.

```mermaid
flowchart TD
    S["Short text in<br/>(narration, email line, row label)"] --> P["Deterministic prefilter<br/>(scope to deal / call / fund,<br/>amount within tolerance)"]
    P --> J["JEV choice<br/>options = our own records + 'none'"]
    J -->|"high probability,<br/>undoable action"| A["Act<br/>(e.g. file the email)"]
    J -->|"otherwise"| R["Pre-select it on the<br/>review screen; a person decides"]
    J -->|"timeout / refusal"| F["Today's rule, unchanged"]
```

### 9.2 Where it fits (best first)

| # | Spot | Today | With JEV | Why it fits |
|---|---|---|---|---|
| 1 | **Deal email → stakeholder** (`DealStakeholderMatcher`, `FUZZY_THRESHOLD = 0.85` at `:30`) | Names cleaned up (case, punctuation, suffixes like Ventures/Fund/Capital stripped); exact match or a single fuzzy match ≥ 0.85 is filed automatically; anything else waits in the warehouse | `choice` over **this deal's** `DealInvestor`s plus `none` | Closed list scoped to one deal; a wrong filing can be refiled; deal emails are less sensitive than KYC |
| 2 | **Bank deposit → remittance** (`RemittanceReconciliationAgent`, `name_similarity_threshold` 0.90, `NAME_MATCH_MARGIN = 0.05` at `:93`) | Exact tier (account number / virtual account) stays deterministic. Probable and Needs-review tiers rest on name similarity plus the lead over the runner-up | `choice` over the call's outstanding remittances, **after** a deterministic filter to amounts within tolerance. **Suggests, never applies a payment** | High volume; closed list; ambiguous names are where similarity scores break down |
| 3 | **KPI row label → fund KPI** (`KpiWorkbookReader`, exact match via `index_mappings` at `:1487`, warning at `:1656`) | Only an exact match after clean-up; otherwise "Target KPI 'X' not found in any sheet" and the figure is not imported | For each missing KPI, `choice` over the sheet's row labels plus `none`. A person confirms once and the name is saved as the mapping's `reported_kpi_name`, so later uploads match exactly | Closed list, short labels, a suggestion only, a one-off cost per portfolio company |
| 4 | **Obligation categories** (`SideLetterObligationAgent#normalize_enum` at `:558`) | The LLM extracts each obligation; a category it returns that isn't in the enum **quietly becomes "other"** (or the default) | LLM still extracts the text; JEV `choice` for type, trigger, owner team and legal category, each with a probability. Unsure ones are flagged for counsel | Fixes a silent fallback; counsel already approves every obligation (`pending_review`) |
| 5 | **Scores and gates** (from the 09-26 evaluation) | `ResponseJudgeJob`, escalation, `NoteSummarizerAgent` tagging, `DealManagementAgent` investor scoring | `score` / `noul` / `choice` | Still the **safest pilot**: no investor data |

### 9.3 Worked examples

**Example 1: deal email.**

- **The case:** an email says *"Spoke to Anil from Blume about the term sheet"*. The deal's investor is
  `Blume Ventures Fund IV`.
- **Today:** the clean-up strips "Ventures" and "Fund", leaving "blume iv" against "blume". The fuzzy score falls short
  of 0.85, so the email waits in the warehouse until someone files it by hand.
- **With JEV:**
  - State: the sentence.
  - Question: `choice{blume_ventures_fund_iv, sequoia_india_x, none}`.
  - Answer: `blume_ventures_fund_iv: 0.94` → filed as a meeting note on that investor.
- **A miss stays safe:** if the answer were `none: 0.6` or the call timed out, the email goes to the warehouse exactly as
  it does today.

**Example 2: bank deposit.**

- **The case:** the narration reads `NEFT/UTIB000123/MEERA S IYER HUF/CC3`. The call has outstanding remittances for both
  "Meera Iyer" and "Meera Iyer (HUF)", both for ₹25,00,000.
- **Today:** the clean-up strips legal-entity suffixes including HUF on purpose (banks truncate them), so the two names
  score the same. Neither leads by 0.05, so the deposit goes to **Needs review**.
- **With JEV:**
  - Prefilter: amounts within tolerance leave those two remittances.
  - State: the raw narration, **before** clean-up, so "HUF" is still there.
  - Answer: `meera_iyer_huf: 0.91`.
  - The review screen pre-selects that remittance. **A person still clicks Apply.**
- **A miss stays safe:** a wrong pre-selection is one click to change. No payment is ever created by JEV.

**Example 3: KPI upload.**

- **The case:** the fund tracks "Revenue from operations". The portfolio company's sheet says "Net Sales".
- **Today:** warning *"Target KPI 'Revenue from operations' not found"*, and the figure isn't imported.
- **With JEV:**
  - Answer: "Net Sales" (0.88).
  - The upload review shows *"Did you mean 'Net Sales'?"*. On confirm, the mapping's reported name is saved.
  - From the next quarter onwards it's an exact match, with no JEV call.

### 9.4 Where it does not fit, even though it looks like matching

| Spot | Why not |
|---|---|
| **KYC bank-name check** (`BankNameMatch`) | Made strict on purpose after the 2026-11 OWASP review ("R KUMAR" no longer passes for "A Kumar"). A probability there would loosen a security control. |
| **Exact-tier deposits, auto-applying payments, payout eligibility** | Money moves. Account-number and amount checks are deterministic and strictly better. |
| **Compliance pass/fail, allocation run checks** | Arithmetic and list comparisons (§6.1). |
| **Extraction anywhere** (KYC fields, compliance facts, CP/CS text) | JEV can't return values (§4.1). |
| **Financial statement mapping** | Up to 400 entries is over the 255-option limit, and the screen isn't live in production. |

### 9.5 What still applies

- **Data:** names and narrations would still go to a US-hosted vendor. The data-processing question (§8 #1–2) comes
  first.
- **Thresholds need our own data**, but we already have labelled history to tune and test against:
  - filed vs warehoused emails (`AgentIngestedEmail`)
  - applied payments per reconciliation tier
  - saved KPI mappings
  - counsel-approved obligation categories

---

## 10. Recommendation

- **Compliance: no.** The design deliberately keeps AI out of pass/fail, and every fact is confirmed by a person. If
  reviewers need a "check this one" hint, build the deterministic quote-vs-value check (§6.4).
- **KYC: not now.**
  - First, switch `KycOnboardingAgent#validate_single_document` and `KycDocExtractorAgent#extract_json_from_document` to
    `with_schema` structured output (§7). That removes the parse-error path with no new vendor.
  - Revisit JEV for **document validity only** if all of these hold: (a) a DPA with zero retention is signed, (b) image
    input leaves "experimental", (c) a pilot on `ResponseJudgeJob` (the 09-26 doc's recommendation, which sends no
    investor data) shows its probabilities agree with our reviewers.
- **Nowhere:** extraction, field comparison, compliance pass/fail. These either need values (JEV can't produce them) or
  already have a deterministic check (strictly better).
- **If JEV is piloted on investor-adjacent data, start with deal email → stakeholder (§9.2 #1):**
  - lowest sensitivity of the matching spots
  - a wrong filing can be refiled
  - a small list of options
  - every past filed or warehoused email already shows the right answer

```mermaid
flowchart TD
    A["1 · Structured output in KYC agents<br/>(no new vendor)"] --> B["2 · JEV pilot on ResponseJudgeJob<br/>(no investor data)"]
    B -->|agrees with reviewers| C{"DPA + zero retention<br/>+ image input GA?"}
    B -->|doesn't agree| Z[Stop]
    C -->|yes| D["3 · Shadow-run JEV on KYC document validity<br/>(log only, never blocks)"]
    C -->|no| Z
    D --> E["4 · Use for the 'ask a person' band only"]
```

---

## 11. FAQ

**Q: Is JEV switched on for any entity today?**
No. There is no `JevService`, no `jev_api_key` setting and no call to any decisions endpoint. Every KYC and compliance AI
call goes through `LlmService` / RubyLLM to the entity's configured generative model.

**Q: Could JEV replace the LLM that reads PAN numbers and addresses?**
No. JEV can only choose among answers we supply. It cannot produce a value it has never been given, so extraction stays
with a generative model.

**Q: Why not let JEV decide compliance pass/fail if it is cheap and fast?**
Because those results are arithmetic and list comparisons on confirmed facts, and plain code gets them right every time
and shows its working. A probability adds a way to be wrong and removes the explanation a regulator or auditor reads.

**Q: What would JEV actually add over what we have?**
One thing: a probability, so that "unsure" cases can go to a person instead of being forced into true/false. Structured
output can add an explicit `unsure` option without a new vendor. The independent research (§2.3) is the weakest exactly
on whether JEV's probabilities can be trusted as thresholds.

**Q: The 09-26 doc said a 32 KiB body limit. Is that right?**
That figure was for the community-run `jevai.org` API. Intermediaries publish different context windows: 32,000 tokens
on Vercel, 262,144 on AIML. Which applies depends on which provider we would contract with, which is still open.

**Q: Does sending data through OpenRouter or Vercel instead of TypeSafe directly help with privacy?**
Not by itself. It adds a second company's terms on top of TypeSafe's. Neither intermediary's page states retention,
DPA or SOC 2 terms for this model.

---

## 12. Sources

Web (read 2026-12-10):
- OpenRouter: Decisions guide, <https://openrouter.ai/docs/guides/features/decisions>
- OpenRouter: Jev tutorial, <https://openrouter.ai/docs/guides/community/jev-tutorial>
- Vercel AI Gateway: Jev model page, <https://vercel.com/ai-gateway/models/typesafe-ai/jev>
- AIML API: Jev reference, <https://docs.aimlapi.com/api-references/decision-models/typesafe/jev>
- TypeSafe AI: <https://typesafe.ai/>, `/pricing`, `/enterprise`, `/legal/privacy-policy`
- arXiv 2609.37647: *Evaluating and Benchmarking the System One Model Jev*, <https://arxiv.org/abs/2609.37647>
- arXiv 2609.26758: *Type-Safe Is Not Error-Free*, <https://arxiv.org/abs/2609.26758>
- arXiv 2610.19619: *Are AI Decision Models Biased? A Case Study of Jev*, <https://arxiv.org/abs/2610.19619>

Code:
- `app/packs/ai/support_agents/services/kyc_doc_extractor_agent.rb`
- `app/packs/ai/support_agents/services/kyc_onboarding_agent.rb`
- `app/packs/ai/support_agents/models/concerns/support_agent_helper.rb`
- `app/packs/funds/compliance/services/document_fact_reader.rb`
- `app/packs/funds/compliance/services/compliance_check_drafter.rb`
- `app/packs/funds/compliance/services/compliance_content_check.rb`
- `openspec/changes/archive/2026-11-06-fund-compliance-monitoring/decisions-and-assumptions.md`
- `app/packs/startups/deals/services/deal_stakeholder_matcher.rb`
- `app/packs/funds/capital_remittances/services/remittance_reconciliation_agent.rb`
- `app/packs/startups/kpis/services/kpi_workbook_reader.rb`
- `app/packs/ai/support_agents/services/side_letter_obligation_agent.rb`
- `app/packs/core/investor_kycs/services/bank_name_match.rb`
