# File Upload UX Improvements — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This document records the implementation-level decisions
> a reviewing developer must check. It adds to [design.md](design.md): link to its diagrams and
> worked examples rather than repeating them.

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
- [Security Detail](#security-detail)
- [Configuration and Rollout](#configuration-and-rollout)
- [Test Plumbing](#test-plumbing)
- [Project Rules Checklist](#project-rules-checklist)
- [Sign-off](#sign-off)

---

## Review Summary

- Only two files modified: the shared ERB partial and the Stimulus controller — see [File Map](#file-map)
- No schema changes, no new routes, no new controllers
- `_destroy` nested attribute relies on existing `WithFolder` concern's `allow_destroy: true` — no backend changes needed
- Filename displayed via `textContent` (not `innerHTML`) — XSS-safe for malicious filenames — see [Security Detail](#security-detail)
- `number_to_human_size` used server-side for persisted docs; `_formatSize()` JS method used client-side for new uploads

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① Partial | `app/packs/misc/form_custom_fields/views/form_custom_fields/_file.html.erb` | Modified | Renders file input, hidden fields, file info span, remove cross, destroy flag |
| ② Controller | `app/javascript/controllers/single_upload_controller.js` | Modified | Manages Uppy lifecycle, populates file info on success, handles removeFile action |

**Reviewer checks**
- [ ] No other files need changes (no new routes, controllers, models, or migrations)
- [ ] Both files are in the correct pack/directory per the existing structure

---

## Schema Detail

N/A — no database schema changes. The `_destroy` nested attribute is already supported by `WithFolder` concern's `accepts_nested_attributes_for :documents, allow_destroy: true`.

**Reviewer checks**
- [ ] Confirm `WithFolder` includes `allow_destroy: true` for documents
- [ ] Confirm all models using `file_fields` include `WithFolder` (InvestorKyc, Interest, Offer, KpiReport)

---

## Method Contracts

### Stimulus Controller — New Methods

| Method | Params | Returns | Side effects |
|---|---|---|---|
| `removeFile(event)` | Stimulus action event | void | Calls `event.preventDefault()`, `uppy.cancelAll()`, clears `resultTarget.value`, hides `fileInfoTarget`, sets `destroyFlagTarget.value = '1'` if persisted doc, restores `required` if `originalRequired` |
| `_formatSize(bytes)` | `bytes: number` | `string` (e.g. "245.3 KB") | None — pure function |

### Stimulus Controller — New Properties

| Property | Type | Set in | Read in |
|---|---|---|---|
| `originalRequired` | `boolean` | `connect()` | `removeFile()` |

### Stimulus Controller — New Targets

| Target | HTML element | Purpose |
|---|---|---|
| `fileInfo` | `<span>` wrapper | Show/hide the file info inline display |
| `fileName` | `<span>` or `<a>` | Display filename text (set via `textContent`) |
| `fileSize` | `<span>` | Display human-readable file size |
| `destroyFlag` | `<input type="hidden">` | Holds `_destroy` value; `data-document-id` attribute indicates persisted doc |

**Reviewer checks**
- [ ] `removeFile` calls `event.preventDefault()` since the trigger is an `<a>` tag
- [ ] `_formatSize` handles `null`/`undefined` bytes (returns empty string)
- [ ] `originalRequired` is set before `createUppy()` in case Uppy fires events during setup
- [ ] `hasFileInfoTarget` / `hasDestroyFlagTarget` guards used before accessing optional targets

---

## Controllers, Params and Responses

N/A — no new controller actions. The `_destroy` field is submitted as part of the existing `documents_attributes` nested params, already permitted by `WithFolder`.

**Reviewer checks**
- [ ] No new routes or controller actions needed
- [ ] `_destroy` is already in permitted params via `accepts_nested_attributes_for :documents, allow_destroy: true`

---

## Queries and Indexes

N/A — no new queries. The existing `model.documents.where(name: document_name).first` query in the partial is unchanged.

**Reviewer checks**
- [ ] No new database queries introduced
- [ ] Existing document lookup query unchanged

---

## Transactions, Locking and Concurrency

N/A — no new transactions. Document destruction via `_destroy` happens within the existing form submission transaction.

---

## Background Jobs

N/A — no new background jobs. Orphaned S3 cache files are handled by Shrine's existing cleanup job.

---

## External Integrations

N/A — no new external integrations. S3 upload is handled by existing Uppy + Shrine setup.

---

## Error Mapping and Logging

- Removed `console.log` statements from `upload-success` and `thumbnail:generated` handlers (were debug logs)
- Upload errors still handled by Uppy's built-in `Informer` plugin and existing `upload-error` event in `custom/uppy.js`
- `removeFile` has no failure mode (pure DOM + Uppy state manipulation)

**Reviewer checks**
- [ ] No `console.log` left in production code paths (intentional removal of debug logs)
- [ ] Upload error handling unchanged (Uppy Informer + uppy.js error event)

---

## Security Detail

| Item | How met | Where | Scenario |
|---|---|---|---|
| XSS via filename | `textContent` used (not `innerHTML`) — HTML entities in filenames are safely escaped | `single_upload_controller.js` — `upload-success` handler | E4 |
| `_destroy` mass assignment | Already in permitted params via `WithFolder`'s `allow_destroy: true` | `app/packs/core/folders/models/concerns/with_folder.rb` | E3 |
| File URL safety | URLs generated by Shrine's `file.url` (signed S3 URLs) — not user-controlled | `_file.html.erb` — persisted doc link | H2 |
| No `innerHTML` / `raw` on user data | All user-facing text set via `textContent` or ERB escaping | Both files | E4 |

**Reviewer checks**
- [ ] No use of `innerHTML`, `html_safe`, or `raw` with user-supplied data
- [ ] `textContent` used for filename display in JS
- [ ] File URLs come from `document.file.url` (Shrine-generated), not user input
- [ ] `_destroy` only set when `destroyFlagTarget.dataset.documentId` is present (not arbitrary)

---

## Configuration and Rollout

N/A — no feature flags, environment variables, or per-entity configuration. The change is active immediately on deploy for all users and all forms.

**Reviewer checks**
- [ ] No feature flag needed (universal UX improvement, no breaking changes)

---

## Test Plumbing

- Single Cucumber feature file: `features/misc/file_upload_feedback.feature`
- Reuse existing step definitions for form filling, document attachment, page navigation
- New step definitions needed for: verifying file info display content, verifying remove cross presence, verifying filename link on edit
- Step definition file: `features/step_definitions/misc/file_upload_feedback_steps.rb`

**Reviewer checks**
- [ ] Feature file covers all H/E/X IDs from design.md worked examples
- [ ] Step definitions do not duplicate existing steps

---

## Project Rules Checklist

| Rule | Applies | Detail |
|---|---|---|
| `# frozen_string_literal: true` on new Ruby files | N/A | No new Ruby files |
| YARD-style comments on classes/methods | N/A | No new Ruby classes; JS file has header comment |
| Pack layout (`app/packs/<domain>/<sub>/`) | Applies | Partial is in `misc/form_custom_fields/views/` — correct |
| No N+1 queries | N/A | No new queries |
| Tenant isolation (`entity_id` scoping) | N/A | No new queries or data access |
| No `eval`/`send`/`constantize` on user input | Applies | None used |
| Ransack allowlisted attributes | N/A | No Ransack usage |
| No names in docs | Applies | No personal names in openspec docs |
| Comments explaining "why" on changes | Applies | Both files have explanatory comments |

---

## Sign-off

| Reviewer | Date | Decision |
|---|---|---|
| | | |
