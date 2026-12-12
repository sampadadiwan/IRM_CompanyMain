# KYC Extraction Report: No "Extracted" Badge for a Document That Was Not Uploaded — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Adds to [design.md](design.md); links rather than repeats.

---

## Contents

- [Review Summary](#review-summary)
- [File Map](#file-map)
- [Schema Detail](#schema-detail)
- [Method Contracts](#method-contracts)
- [Controllers, Params and Responses](#controllers-params-and-responses)
- [Queries and Indexes](#queries-and-indexes)
- [Transactions, Locking and Concurrency](#transactions-locking-and-concurrency)
- [Background Jobs](#background-jobs)
- [External Integrations](#external-integrations)
- [Error Mapping and Logging](#error-mapping-and-logging)
- [Security Review](#security-review)
- [Configuration and Rollout](#configuration-and-rollout)
- [Test Plumbing](#test-plumbing)
- [Pattern Conformance](#pattern-conformance)
- [Security Detail](#security-detail)
- [Project Rules Checklist](#project-rules-checklist)
- [Sign-off](#sign-off)

---

## Review Summary

- The document test is copied from the extraction loop (`documents.find { |d| d.name.to_s.strip == doc_label }&.file.blank?`) — same semantics, no new helper. See [Method Contracts](#method-contracts).
- The existing `next if tf.blank? || existing_by_field[tf]` stays first, so entries already saved are never touched ([design D2](design.md#d2--saved-entries-untouched)).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ③ Placeholder loop | `app/packs/ai/support_agents/services/kyc_doc_extractor_agent.rb` (`store_extraction_results`, loop ~L897-914) | Modified | Skip the placeholder when the document is missing/hidden |
| ④ Report tab | `app/packs/core/investor_kycs/views/investor_kycs/_details.html.erb` (`show_extraction_report` guard) | Modified | Allow the KYC's own investor to see the Extraction Report tab |
| Tests | `features/kyc/kyc_extraction_report_sources.feature` | New | H1, H2, E1–E4, X1 |
| Tests | `features/step_definitions/kyc/kyc_doc_extractor_agent_steps.rb` | Modified | Steps for seeding / asserting entries |

**Reviewer checks**
- [ ] Only the placeholder loop changes in the agent

---

## Schema Detail

N/A — no tables or columns change.

---

## Method Contracts

**`KycDocExtractorAgent#store_extraction_results`** (private) — placeholder loop, per rule:

| Field value | Document uploaded + visible | Existing entry | Action |
|---|---|---|---|
| blank | any | any | skip (unchanged) |
| present | yes | none | add entry (unchanged shape: `status: "extracted"`, `value_source: "form"`, `primary_doc: doc_label`) |
| any | any | exists | skip (unchanged) |
| present | no | none | skip (new) |

Shape of the new guard:

```ruby
doc_label = rule["doc_label"].to_s.strip
doc_available = doc_label.present? && !conditional_field_hidden?(investor_kyc, doc_label) &&
                investor_kyc.documents.find { |d| d.name.to_s.strip == doc_label }&.file.present?
```

**Reviewer checks**
- [ ] Order: the `tf.blank?` and value checks run before the document check, so blank fields cost nothing
- [ ] No existing entry is modified or deleted
- [ ] `|| "Unknown"` fallback for `primary_doc` is removed (a blank label is never added)

---

## Controllers, Params and Responses

N/A — no controller change.

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| placeholder loop | in-memory `documents.find`, `form_type.form_custom_fields.find` | — | ~20 rules | association loaded once per run |

**Reviewer checks**
- [ ] No query per rule (`documents` / `form_custom_fields` loaded, not re-queried)
- [ ] Features clean under `PROSOPITE=1`

---

## Transactions, Locking and Concurrency

N/A — entries are persisted by the existing locked saves.

---

## Background Jobs

N/A — `KycDocExtractorJob` unchanged.

---

## External Integrations

N/A.

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| none new | — | — | — | — |

**Reviewer checks**
- [ ] No new rescue or log line needed

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Unchanged |
| Tenant isolation | Reads only the KYC's own documents |
| Secrets | N/A |
| Input / output sanitisation | No view change |
| Mass assignment | N/A |

**Reviewer checks**
- [ ] Nothing new is logged

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | None |
| Cron / schedules | None |
| Deploy order | Code only |
| Rollback | Revert the commit; no data change |

**Reviewer checks**
- [ ] Safe to deploy and roll back

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/kyc/kyc_extraction_report_sources.feature` | LLM stub (`the LLM returns {string} for the extraction prompt`) | `:document` | `Given the KYC has a saved extraction entry for {string} from {string}`; `Then the extraction results have no entry for {string}`; `Then the extraction results have an entry for {string} from {string}`; hidden-field setup via a form custom field condition |

Note: the existing `the KYC has an uploaded document` step stubs `documents` for one document; scenarios needing two documents need a step that stubs a list.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `KycDocExtractorAgent` (modified) | support agent service | ai/support_agents | unchanged | — |

---

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| none new | — | — | — | — | — |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13–24 | N/A — no stored paths, files written, hosts, events, PII columns or emails | — | — |

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `documents` is a loaded association searched with `find { }` (Enumerable), same as the extraction loop |
| Dedup in SQL, batch bulk ops | N/A | — |
| Select only needed columns | N/A | — |
| Screen dates | N/A | — |
| Date inputs | N/A | — |
| Entity scoping / Pundit | N/A | no action |
| MCP ontology | N/A | — |
| Cucumber only, `TEST_ENV_NUMBER=$RANDOM` | Applies | one feature file |
| Rubocop clean | Applies | changed file |
| No query in a row loop | Applies | in-memory loop |
| Screens copy the reference screen | N/A | no view change |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
