# KYC Doc Extractor — extract before the form, verify on submit, "Send To Fund" from the KYC page

Suggested changes for the developer. Every claim about today's behaviour was checked against the
code on 2026-12-12 (file:line references in [What I validated](#2-what-i-validated)).

> **Built on 2026-12-12** — see [14. As built](#14-as-built-2026-12-12) for what changed from this design
> (the check runs on **Submit KYC**, not on every Save; prompts are cached, not merged) and where the code lives.
> Sections 1, 5, 6, 7.5, 7.6 and 7.8 describe what was built. The code samples in 7.1–7.4 and 7.7, and sections 8, 9 and
> 12, are the design-time reasoning, kept as written (built files: 14.3): where they say "Save" starts the check, read "**Submit KYC** (investor) or **Save** (fund staff)".

---

## 1. The answer first

What is being asked (when the entity has the **KYC Doc Extractor enabled**):

- **Extraction** runs **before** the KYC form is shown (documents → pre-filled form). *Already how it works.*
- **Verification** (document validity, cross-verify, freshness) runs in a background job **when the investor presses
  Submit KYC**, and on every fund staff **Save**. **Save Draft** only saves.
- **Submit KYC lands on the KYC show page straight away.** A **processing bar at the top** says what is happening
  ("Checking your documents — PAN Card, 2 of 4…").
- **When the check finishes, and the user is still on the show page:**
  - **No errors** → the **Send To Fund** confirm popup opens by itself.
  - **Errors** → an **"Issues found"** popup opens by itself, listing the errors.
- **If the user leaves and comes back**, nothing pops up, but the top of the page says exactly where things stand and
  what to do next (checking / ready to send / N issues — fix or send anyway / could not check).
- The form's *"I confirm all details…"* checkbox is **hidden on the form** and **moves into the Send To Fund popup**.
  **Send To Fund** sits on the show page, always shown until the KYC is submitted. Clicking it:
  - **No errors** → the standard "what happens next" popup **with the checkbox**; **Send** is enabled once it is ticked.
  - **Errors** → the popup lists them, shows the **same checkbox**, and also asks the user to **type `confirm`**;
    **Send anyway** is enabled once both are done.
- When the extractor is **not** enabled — nothing changes (checkbox and **Submit KYC** on the form, as today).

Short answer:

- **Doable, and most of the plumbing exists.**
  - Extraction before the form already works (doc-first wizard).
  - Investor **Save already redirects to the show page** (V15).
  - **Live panels on the show page already exist** — the KYC journey panel updates in real time with a stream +
    "catch-up" controller that covers a job finishing before the page is listening (V22). The new status bar
    should copy it exactly.
  - The popup pattern exists (**Request Updates** modal).
- **Six things the developer must get right:**
  1. **Only the person who saved gets the popup.** Staff looking at the same KYC see the bar update, no popup (E13).
  2. **The result must be stored, not only broadcast** — so a return visit, a refresh, or a page that missed the
     broadcast still shows the right state (E12).
  3. **Magic-link investors lose live updates after 2 hours** (V21) — the bar must also poll.
  4. **A stuck job must not leave "Checking…" forever** — time it out to "could not check" (E16).
  5. **The agent must write only its own keys** — today it re-saves the whole `json_fields` it loaded minutes
     earlier, wiping custom-field edits made meanwhile (V25).
  6. The checkbox and the typed `confirm` are **checked on the server**, and **Submit KYC** no longer sends the KYC by itself, so the popup cannot be skipped (E5).
- **A review of this design found 14 further points** — see [section 12](#12-review--problems-found-in-this-design-explained-with-examples). Five are must-fix before build (R1–R5).

---

## 2. What I validated

| # | Claim | What the code says | Where |
|---|-------|--------------------|-------|
| V1 | Extraction already runs before the form | Doc-first upload → `doc_first_next_url` → `KycDocExtractorJob` → `processing` spinner → `edit?doc_first_done=1` | `investor_kycs_controller.rb:916-945`, `kyc_doc_extractor_job.rb:43-76` |
| V2 | Verification runs in the same pass as extraction | `extract_and_populate`: extract → `validate_remaining_documents` → `cross_verify_fields` → `check_freshness` → `store_extraction_results` | `kyc_doc_extractor_agent.rb:120-298` |
| V3 | For investors the checkbox does nothing | Investor submission is **Submit KYC** (`submit_action=final`); `sync_boolean_fields_from_status` overwrites `completed_by_investor` after every save | `investor_kyc.rb:445-457`, `investor_kycs_controller.rb:975-983` |
| V4 | For fund staff the checkbox **does** submit | Staff tick → submitted (H9) | `investor_kyc_action.rb:26-33` |
| V5 | Results are never re-checked after a save | `update` sets `extraction_results` aside and restores it after `assign_attributes` | `investor_kycs_controller.rb:667-670` |
| V6 | A "Verified" badge survives an edit | Badge reads `status` only, never the field's current value | `_extraction_indicator.html.erb:7-40` |
| V7 | New agent keys in `json_fields` are wiped by a form save | `properties` aliases `json_fields`; the form posts `properties`, replacing the hash | `with_custom_field.rb:104`, `investor_kycs_controller.rb:667` |
| V8 | **Today cross-verify is *not* strictly against the DB** | The KYC-side value is this run's freshly extracted value if there is one (`ctx[:extracted_data]`), else `read_field` on the record **as loaded when the job started**. The fresh value is only saved at the end of the run, so mid-run it exists in memory only | `kyc_doc_extractor_agent.rb:243-245, 355-356, 287`; `kyc_doc_extractor_job.rb:43-44` |
| V9 | A replaced file gets a new identity | Shrine attachment; new upload → new `file.id` | `document.rb:174` |
| V10 | The agent's save does not move the KYC journey | `save(validate: false)`; journey hooks are in the operation | `kyc_doc_extractor_agent.rb:287`, `investor_kyc_update.rb` |
| V11 | A staff submit would newly notify | Staff tick: no notification today; a "submitted" save calls `submitted_notification` | `investor_kycs_controller.rb:665`, `investor_kyc_action.rb:140-150` |
| V12 | No UI test ticks the checkbox | No step checks `completed_by_investor` in the browser | `grep features/` |
| V13 | Submit buttons exist in **three** copies on the form | Step 3, extra steps, regulatory step | `_form.html.erb:478-494`, `516-530`, `558-570` |
| V14 | "Extractor enabled" has **two** meanings | Wizard checks the entity flag; the job needs an **enabled `SupportAgent` record** | `investor_kycs_controller.rb:937, 954`, `new.html.erb:9`, `entity_enabled.rb:44` |
| V15 | Investor Save already lands on the show page | `update` success → `redirect_to investor_kyc_url(...)` | `investor_kycs_controller.rb:686-690` |
| V16 | The show page knows who is looking | `investor_facing`, `kyc_locked` computed at the top | `show.html.erb:7-8` |
| V17 | Popup pattern to copy | **Request Updates** modal ("Immediate Actions" cards); the form's *Submit KYC?* modal has "locked" + "notified" cards | `_request_updates_modal.html.erb`, `_form.html.erb` |
| V18 | No "type to confirm" pattern exists | — | `grep app/` |
| V19 | Issue names (not values) are already summarised | `KycExtractionSummary` names fields/documents, never values | `kyc_extraction_summary.rb` |
| V20 | Magic-link investors need new actions listed | `signed_id` login skip / API auth / `set_investor_kyc` are per-action lists | `investor_kycs_controller.rb:17-24` |
| V21 | Live updates work for magic-link visitors **for 2 hours only** | The cable connection accepts a Devise user, or a magic-link visit within `UPLOAD_WINDOW = 2.hours`; otherwise the socket is refused | `application_cable/connection.rb:17-20`, `upload_access.rb:9, 36-46` |
| V22 | A live, self-healing panel already exists on this page | Journey panel: `turbo_stream_from record, :journey` + `journey-catch-up` controller, which re-fetches the panel whenever the subscription (re)connects — covers a broadcast sent before the page listened | `_journey_stream.html.erb`, `journey_catch_up_controller.js`, `show.html.erb:17-21` |
| V23 | Broadcasts can stay viewer-specific | `broadcast_journey_change` broadcasts only `<turbo-frame src=…>`; each browser then fetches the panel **with its own login**, so the job never renders per-user content | `workflowable.rb:264-271` |
| V24 | Job progress reaches only the processing page | Progress and the finish signal broadcast to `kyc_extraction_<id>`, which only `processing.html.erb` subscribes to | `kyc_doc_extractor_job.rb:82-90`, `processing.html.erb:1` |
| V25 | The agent can wipe edits made while it runs | The job loads the KYC at start; minutes later the agent saves `json_fields` — one column, written whole — so custom-field values saved by someone else in between are overwritten | `kyc_doc_extractor_job.rb:44-45`, `kyc_doc_extractor_agent.rb:287` |
| V26 | In practice today's two sources usually agree — except mid-run edits | The extracted value is also written onto the record (`write_field`) and saved at the end, so it equals what lands in the DB. But a value saved by someone else *during* the run is never seen: the record is a job-start snapshot (same root cause as V25) | `kyc_doc_extractor_agent.rb:243, 287` |

---

## 3. Key concepts

| Term | Meaning |
|------|---------|
| **Extractor enabled** | Entity flag `support_agents.kyc_doc_extractor_agent?` **and** an enabled `KycDocExtractorAgent` record (V14). |
| **Extraction** | Reading values from uploaded documents and writing them into the form. Once, before the form is shown. |
| **Verification** | Checking what is **saved** against the documents: **validity** ("is this really a PAN card?"), **cross-verify** ("does the PAN match the CML?"), **freshness** ("is the bill ≤ 3 months old?"). |
| **Verification error** | *Invalid Doc*, *Mismatch*, *Stale Doc*, and the "could not check" states (5.2). *Partial Match*: [D-A](#10-open-decisions). |
| **Check run** | One verify job. Has a **run id**, stored with `state: running` the moment Submit KYC (or a staff Save) enqueues it. |
| **Status bar** | The panel at the top of the show page that shows the check's state and the next step. Updates live; also correct on any later visit. |
| **Watching page** | The show page the investor lands on after Submit KYC — its URL carries `?verify_run=<run id>`. Only a watching page auto-opens a popup, and only for that run. |
| **Document reading** | What the LLM read off one file (valid?, date, XV values). Same file → same reading → cached by `file.id`. |
| **Fingerprint** | Hash of checked values + checked file ids. If the KYC no longer matches, the result is **out of date**. |
| **Confirmation** | Ticking *"I confirm all details provided are complete to the best of my knowledge."* in the Send To Fund popup. **Required in both popup variants.** Stored: who, when. |
| **Acknowledgement** | The confirmation **plus** typing `confirm`, required only when there are errors. Stored as well: which issues. |

---

## 4. Layer 1 — the idea in one picture

### Today

```mermaid
flowchart LR
    U[Upload documents] --> J["Agent job<br/>extract + verify<br/>(one pass)"]
    J --> F[Form with badges]
    F --> E[Edit fields /<br/>replace documents]
    E --> T[Tick checkbox<br/>ignored for investors]
    T --> S[Submit KYC<br/>on the form]
    S --> X((Submitted<br/>badges from<br/>upload time))
    style X fill:#fde2e2
```

### Proposed (extractor enabled)

```mermaid
flowchart LR
    U[Upload documents] --> J1["Job: EXTRACT"]
    J1 --> F["Form, pre-filled<br/>no checkbox"]
    F --> S1[Submit KYC<br/>saves, does not send]
    S1 --> SP["Show page at once<br/>top bar: Checking your documents…"]
    SP --> J2["Job: VERIFY<br/>(background)"]
    J2 --> R{Still on<br/>the page?}
    R -- yes, no errors --> P1["Send To Fund popup<br/>opens by itself<br/>tick checkbox → Send"]
    R -- yes, errors --> P2["Issues found popup<br/>opens by itself"]
    R -- "no (left the page)" --> L["Result stored.<br/>On return the top bar<br/>shows the next step"]
    P1 --> X((Sent to fund))
    P2 -- Edit KYC --> F
    P2 -- Send anyway --> A["Send To Fund popup<br/>checkbox + type confirm"] --> X2((Sent with<br/>acknowledged issues))
    L --> B[Send To Fund button<br/>or Edit KYC]
    style X fill:#dcfce7
    style X2 fill:#fef3c7
```

### One running example — Meera's individual KYC

| Document | Extracts | Cross-verify | Freshness |
|----------|----------|--------------|-----------|
| PAN Card | `PAN`, `full_name` | against **CML** | — |
| Address Proof | `address` | — | max 3 months |
| CML | — (used for cross-verify) | — | — |
| Cancelled Cheque | — (validity only) | — | — |

The PAN card reads `ABCDE1234F`, the CML reads `ABCDE1234F`, the utility bill is dated 5 months ago.

---

## 5. Layer 2 — the parts and their lifecycle

### 5.1 Save → check → popup

```mermaid
sequenceDiagram
    autonumber
    actor I as Investor
    participant C as InvestorKycsController
    participant J as KycDocExtractorJob
    participant A as KycDocExtractorAgent
    participant S as Show page (watching run R7)
    participant ST as Status bar endpoint

    I->>C: PATCH update (Submit KYC)
    C->>C: save, keep agent keys (V7)<br/>verification = {state: running, run_id: R7, started_at}
    C->>J: perform_later(mode: :verify, run_id: R7)
    C-->>I: redirect to show?verify_run=R7
    S->>S: top bar "Checking your documents…"<br/>subscribe to [kyc, :verification] + poll fallback
    J->>A: call(mode: :verify)
    loop each document
        A-->>S: progress broadcast "PAN Card — 2 of 4"
    end
    A->>A: compare saved values with readings<br/>write ONLY agent keys, only if run_id is still R7
    J-->>S: broadcast a content-free ping (R2)
    S->>ST: GET verification_status (the page's own address: own login or magic-link token)
    ST-->>S: bar: state=clean or issues, data-run-id=R7
    alt state clean and page watches R7
        S-->>I: auto-open Send To Fund popup (standard)
    else state issues and page watches R7
        S-->>I: auto-open Issues found popup
    end
    S->>S: history.replaceState drops ?verify_run, so refresh/back does not pop again
```

### 5.2 Check states — stored in `json_fields["verification"]`

```mermaid
stateDiagram-v2
    [*] --> not_required: extractor enabled but<br/>no rules for this form type
    [*] --> pending: rules exist, never checked
    pending --> running: Submit KYC / staff Save / Check again
    running --> clean: no errors
    running --> issues: at least 1 error
    running --> could_not_run: job raised, or still<br/>running after 5 min (E16, R13)
    clean --> running: Submit KYC again
    issues --> running: Submit KYC again
    could_not_run --> running: Check again
    clean --> out_of_date: value or file changed<br/>after the check
    issues --> out_of_date
    out_of_date --> running: Submit KYC / Check again
    clean --> sent: Send To Fund<br/>+ checkbox
    issues --> sent_acknowledged: Send To Fund<br/>+ checkbox + typed confirm
    out_of_date --> sent_acknowledged: Send To Fund<br/>+ checkbox + typed confirm
    could_not_run --> sent_acknowledged: same
    pending --> sent_acknowledged: same
    sent --> clean: Request Updates / Re-open (R6)
    sent_acknowledged --> issues: Request Updates / Re-open (R6)
```

- `sent_acknowledged` = sent with the typed `confirm`: issues were open, **or** the documents were not known to be
  clean (never checked, changed since, the check could not finish). The stored `check_state` says which.
- After **Request Updates** or **Re-open**, the bar goes back to the last check's result (or *out of date* once
  something changes), and the send moves to the history (7.8).

### 5.3 What the top bar says — on the live page **and** on any later visit

The bar is rendered from the stored state, so a return visit needs no special handling: it simply shows
the latest state with the next step. **Only the live transition** on a watching page opens a popup.

| State | Top bar (message + next step) | Buttons in the bar | Auto popup (watching page only) |
|-------|-------------------------------|--------------------|---------------------------------|
| `running` | ⏳ *"Checking your documents — PAN Card (2 of 4)… You can leave this page; the result will be here when you come back."* | — (Send To Fund disabled: *"Available when the check finishes"*) | — |
| `clean` | ✅ *"Documents checked on 12 Dec 2026 — no issues. Next step: send your KYC to the fund."* | **Send To Fund** | **Send To Fund** (standard) |
| `issues` | ⚠️ *"We found 2 issues on 12 Dec 2026: PAN does not match CML · Address Proof is older than 3 months. Next step: fix them and Submit KYC again, or send anyway."* | **Edit KYC** · **Send To Fund** | **Issues found** |
| `could_not_run` | ⚠️ *"We could not finish checking your documents. Next step: check again, or send — the fund team will check them."* | **Check again** · **Send To Fund** | **Issues found** (one line: "check could not finish") |
| `out_of_date` | ℹ️ *"Your details or documents changed after the last check. Next step: check again."* | **Check again** · **Send To Fund** | — |
| `pending` | ℹ️ *"Your documents have not been checked yet."* | **Check again** · **Send To Fund** | — |
| `not_required` | — (no bar) | **Send To Fund** | **Send To Fund** (standard) after Submit KYC |
| `sent` | ✅ *"Sent to the fund on 12 Dec 2026."* | — | — |
| `sent_acknowledged` | ✅ *"Sent on 12 Dec 2026 with 1 acknowledged issue: Mismatch: PAN."* (staff see this too) | — | — |
| `sent_acknowledged`, sent without a finished check | ✅ *"Sent on 12 Dec 2026. The document check could not finish before it was sent."* — or *"The documents were not checked…"* / *"Details or documents changed after the last document check."* | — | — |

### 5.4 Which popup, and when

```mermaid
flowchart TD
    E[Status bar reloads<br/>with a final state] --> W{Page URL has<br/>verify_run = this run?}
    W -- "no (staff viewer, return visit,<br/>refresh after popup)" --> N[No popup<br/>bar only]
    W -- yes --> SH{Popup already<br/>shown for this run?}
    SH -- yes --> N
    SH -- no --> ST{State}
    ST -- "clean / not_required" --> P1[Open Send To Fund<br/>standard popup]
    ST -- "issues / could_not_run" --> P2[Open Issues found popup]
    P1 --> D[Mark shown · drop<br/>verify_run from URL]
    P2 --> D

    B[User clicks<br/>Send To Fund] --> G{Gate: acknowledgement<br/>required?}
    G -- no --> P1b[Standard popup:<br/>what happens next + checkbox]
    G -- yes --> P3[Acknowledge popup:<br/>errors + checkbox + type confirm]
```

### 5.5 The three popups

| Popup | Opens | Contents (Request Updates card pattern, 3–4 cards) | Footer |
|-------|-------|-----------------------------------------------------|--------|
| **Send To Fund — standard** | Auto after a clean check; or button with no errors | 🔒 KYC locked · 🔔 Fund team notified · ✅ Documents checked on {date} · ☐ *I confirm all details provided are complete to the best of my knowledge.* | Cancel · **Send** (disabled until ticked) |
| **Issues found** | Auto after a check with errors | Each issue: name + one-line reason + where to fix it (e.g. *"PAN — does not match CML. Edit step 1."*) | Close · **Edit KYC** (primary) · **Send anyway…** (opens the acknowledge popup) |
| **Send To Fund — acknowledge** | Button (or *Send anyway…*) with errors | Danger callout with the issues · 🔒 locked · 🔔 notified · ⚠️ "Your acknowledgement is shown to the fund team" · ☐ *I confirm all details provided are complete to the best of my knowledge.* · *Type `confirm` to send anyway* | Cancel · **Check again** (if out of date / could not run) · **Send anyway** (disabled until ticked + typed) |

---

## 6. Worked examples

Each: the case → today → the fix → the same case again.

### E1 — Investor edits an extracted PAN (the core bug)

- **Case:** extraction fills `PAN = ABCDE1234F`; Meera mistypes it as `ABCDE1243F` and saves.
- **Today:** badge still **Verified** (V5, V6); the fund team sees a green tick on a wrong PAN.
- **Fix:** the verify job compares the **saved** `ABCDE1243F` with the CML reading → *Mismatch*.
- **Same case again:** Meera stays on the show page → bar "Checking…" → **Issues found** popup opens:
  *"PAN — does not match CML. Edit step 1."* → **Edit KYC** → fixes → Save → bar "Checking…" → clean →
  **Send To Fund** popup opens → **Send**.

### E2 — Clean check, user stays on the page

- **Case:** Meera replaced the stale bill on the form and saved.
- **Fix:** new file → new `file.id` (V9) → one LLM call reads its date → *Fresh*; other files use cached readings.
- **Same case again:** lands on show page → bar *"Checking your documents — Address Proof (1 of 1)…"* →
  ~10 s later the bar turns ✅ and the **Send To Fund** popup opens by itself → **Send** is greyed out →
  Meera ticks *"I confirm all details…"* → **Send** enables → *"Sent to the fund"*. Stored: `confirmed: { by: Meera, at: … }`.

### E3 — Entity without the extractor

- **Fix:** nothing changes — checkbox + **Submit KYC** on the form, no bar, no Send To Fund. (Regression scenario.)

### E4 — Flag on, agent record disabled (V14)

- **Risk if built on the flag alone:** checkbox hidden, checks never run, every KYC `pending` forever.
- **Fix:** "enabled" = flag **and** enabled agent record → treated as E3.

### E5 — A crafted request skips the popup

- **Case A:** a POST to `send_to_fund` **without the checkbox** (`confirm_details`) on a **clean** KYC.
- **Case B:** a POST with the checkbox but **no `typed_confirm`** on a KYC with a *Mismatch*.
- **Fix:** the server always requires `confirm_details == "1"`; when the gate says an acknowledgement is required it also
  requires `typed_confirm` to be "confirm" (any case). `update` with `submit_action=final` only saves and checks while the
  extractor is enabled.
- **Same case again:**
  - A → refused: *"Tick the confirmation to send the KYC."*
  - B → refused: *"The documents have open issues: type "confirm" to send anyway."*

### E6 — Required fields missing when sending

- **Case:** Meera saved a draft with IFSC empty, then clicks **Send** in the auto popup.
- **Fix:** missing details grey out **Send To Fund** (R4). As a backstop `send_to_fund` runs full validation (as
  **Submit KYC** does) and goes back to the KYC page with the errors in an alert.

### E7 — Documents changed after the check

- **Case:** after a clean check, staff replace Meera's PAN Card in the Documents tab.
- **Fix:** fingerprint differs → `out_of_date` → bar *"changed after the last check — Check again"*.

### E8 — The LLM is down

- **Fix:** the job's rescue writes `could_not_run`. The same holds when only the call that **compares two values** fails:
  it counts as "could not check", never as a *Mismatch*. Watching page → **Issues found** popup with *"The check could not finish"*;
  sending stays possible (D-C).

### E9 — "Fill Form Manually" with the extractor enabled

- **Fix:** no extraction ran, but Submit KYC still runs the check — same bar, same popups.

### E10 — Leaves while checking, comes back after it finished

- **Case:** Meera saves, sees "Checking…", closes the tab. Comes back an hour later from her email link.
- **Risk if built on broadcasts only:** the result was broadcast to nobody → page shows nothing useful.
- **Fix:** the result is **stored**; the bar renders from it on every load. No `verify_run` in the URL → no popup.
- **Same case again:** top of the page: ⚠️ *"We found 1 issue on 12 Dec 2026: PAN does not match CML. Next step: fix it and Save, or send anyway."* with **Edit KYC** · **Send To Fund**.

### E11 — Leaves while checking, comes back while still checking

- **Case:** she comes back 20 s later; the job is still on document 3.
- **Fix:** bar renders `running` from the store and subscribes/polls. No `verify_run` → when it finishes the bar
  turns ✅ / ⚠️, **no popup** (she did not just save).
- **Same case again:** she reads the next step in the bar and clicks **Send To Fund** herself. ([D-H](#10-open-decisions) if a popup is wanted here too.)

### E12 — The page loads after the job already finished

- **Case:** the check took 2 s; the show page subscribed after the broadcast.
- **Fix:** the bar is rendered from the store on load → already `clean` and the URL has `verify_run=R7` → the
  popup opens on load. The catch-up controller (copied from the journey panel, V22) re-fetches on subscribe as a second net.

### E13 — Fund staff have the same KYC open

- **Case:** an ops user is on Meera's KYC page while she saves.
- **Fix:** the broadcast is a frame `src` (V23) — the staff browser fetches the bar under the staff login. Their URL has
  no `verify_run=R7` → the bar updates live, **no popup**.

### E14 — Saves twice quickly

- **Case:** Meera saves (run R7), goes back, changes the address, saves again (run R8) while R7 is still running.
- **Risk:** R7 finishes last and overwrites R8's result with a check of old values.
- **Fix:** each Save writes a new `run_id`; the job writes its result **only if** the stored `run_id` is still its own.
- **Same case again:** R7's result is discarded; the watching page (`verify_run=R8`) waits for R8.

### E15 — Magic-link investor after 2 hours

- **Case:** Meera opened her magic link 3 hours ago; the cable connection is refused (V21).
- **Fix:** while `running`, the bar also polls its endpoint every 4 s (as `processing_poll_controller.js` does today).
- **Same case again:** the bar updates within 4 s of the job finishing; the popup still opens.

### E16 — The job dies (Sidekiq restart)

- **Risk:** `running` forever; Send To Fund disabled forever.
- **Fix:** the gate treats `running` with `started_at` older than 5 minutes as `could_not_run`.
- **Same case again:** bar *"We could not finish checking…"* with **Check again** · **Send To Fund**.

### E17 — Refresh after the popup

- **Fix:** after opening a popup the page calls `history.replaceState` to drop `verify_run` and stores
  "shown for R7" in `sessionStorage` → a refresh or Back shows the bar only.

### E18 — Staff edit a custom field while the check runs (V25)

- **Case:** the job starts at 10:00:00; an ops user saves `Occupation = Doctor` at 10:00:20; the job saves at 10:00:40.
- **Today:** the agent writes the whole `json_fields` it loaded at 10:00:00 — **Occupation is lost**.
- **Fix:** verify mode writes **only** `extraction_results`, `document_readings`, `verification`: reload under a row lock,
  set those keys, save.
- **Same case again:** Occupation stays *Doctor*; the check result is stored.

### E19 — The PAN changes in the DB while the check runs, without a Save

- **Case:** the job loads Meera's KYC at 10:00:00 with `PAN = ABCDE1243F`. At 10:00:20 a CKYC fetch
  (`assign_kyc_data`, not the form's Save, so no new run) corrects it to `ABCDE1234F`. The job compares
  `ABCDE1243F` with the CML and finishes at 10:00:40 with *Mismatch*.
- **Risk:** if the fingerprint were built from the record reloaded at 10:00:40, it would contain the corrected PAN →
  the gate would call the *Mismatch* result current, about a value no longer in the DB.
- **Fix:** the fingerprint is built from the **compared** snapshot (`ABCDE1243F`). The gate compares it with the DB
  (`ABCDE1234F`) → `out_of_date`.
- **Same case again:** bar *"Your details changed after the last check — Check again"* → Check again → *Verified*.

---

## 7. Layer 3 — the code changes, file by file

### 7.1 One definition of "extractor enabled"

```ruby
# Entity: the flag AND an enabled agent record (V14)
def kyc_doc_extractor_active?
  support_agents.kyc_doc_extractor_agent? &&
    agents.exists?(agent_type: "KycDocExtractorAgent", enabled: true)
end
```

Use in `_form.html.erb`, `show.html.erb`, `update`, `send_to_fund`; ideally also `doc_first_wizard_for_edit?` and `new.html.erb`.

### 7.2 Agent — two modes

`app/packs/ai/support_agents/services/kyc_doc_extractor_agent.rb`

| Mode | Does | Does **not** do |
|------|------|-----------------|
| `:extract` (doc-first upload, Re-extract) | Primary extraction; writes values; resets `verification` to `pending` | No validity, XV, freshness |
| `:verify` (**Submit KYC**, staff **Save**, **Check again**) | Readings (cached per `file.id`), compares **saved** values, stores statuses + `verification` | Never writes a field value |

`verify_saved_values`:

1. **One reading call per file, cached by `file.id`** (validity + XV values + date merged into one prompt):

   ```ruby
   # Reuse the reading when this exact file was read before (a replaced file has a new id)
   cached = readings[doc_label]
   return cached if cached && cached["file_id"] == doc.file.id
   readings[doc_label] = read_document(ctx, llm, doc, doc_label, xv_fields_for(doc_label), wants_date: freshness_doc?(doc_label))
   ```

2. **Cross-verify is always against the DB** — the rule for verify mode:
   - The KYC side of every comparison is `read_field` on the record **reloaded from the DB when the job starts**.
     Verify mode never reads `ctx[:extracted_data]` — drop that branch (line 355) for `:verify`, don't rely on it being empty.
   - The other side is the document reading (the file, cached by `file.id`) — never a value typed on the form.
   - Set `primary_value` on the stored entry to that DB value, so the badge tooltip shows what was compared.
   - **Snapshot the compared values** (`compared = { field => db_value }`) and build the fingerprint from that snapshot,
     not from the record after the final reload — otherwise a change made mid-run is folded into the fingerprint and
     the stale result looks current (E19).
3. **Cache comparisons** per `[field, saved_value, doc_value]`.
4. **Freshness** in Ruby from the cached date.
5. **Progress** → broadcast to `[kyc, :verification]` (not the processing page's stream, V24): doc name + n of m only.
6. **Write only agent keys, only for the current run** (E14, E18):

   ```ruby
   # Re-read under a lock: someone may have saved the KYC while the LLM calls ran (V25)
   investor_kyc.with_lock do
     investor_kyc.reload
     # A newer Save started another run: this result is about old values (E14)
     next if investor_kyc.json_fields.dig("verification", "run_id") != ctx[:run_id]

     investor_kyc.json_fields.merge!(
       "extraction_results" => results,
       "document_readings" => readings,
       "verification" => { "state" => issues.any? ? "issues" : "clean", "run_id" => ctx[:run_id],
                           "checked_at" => Time.current.iso8601, "issues" => issues, # names only (V19)
                           # From the values actually compared, not the reloaded record (E19)
                           "fingerprint" => KycVerificationGate.fingerprint_of(compared, readings) }
     )
     investor_kyc.json_fields_will_change!
     investor_kyc.save(validate: false)
   end
   ```

### 7.3 New PORO — `KycVerificationGate`

`app/packs/core/investor_kycs/services/kyc_verification_gate.rb` — the one answer for the bar, the popups and `send_to_fund`.

```ruby
class KycVerificationGate
  ERRORS = ["Invalid Doc", "Mismatch", "Stale Doc"].freeze # Partial Match: D-A
  STUCK_AFTER = 5.minutes # E16, R13

  def initialize(kyc) = @kyc = kyc

  # :not_required, :pending, :running, :clean, :issues, :could_not_run, :out_of_date, :sent, :sent_acknowledged
  # A run older than STUCK_AFTER reads as :could_not_run; a changed fingerprint as :out_of_date
  def state; end

  def run_id = verification["run_id"]

  # Issue names + one-line reasons for the bar and popups (from KycExtractionSummary, never values)
  def issues; end

  # The bar's sentence and buttons for this state (section 5.3)
  def next_step; end

  # Which popup a watching page opens when this state arrives (section 5.4)
  def auto_popup = { clean: :send_to_fund, not_required: :send_to_fund, issues: :issues_found, could_not_run: :issues_found }[state]

  # Send To Fund must also ask for the typed "confirm" (the checkbox is always asked)
  def acknowledgement_required? = %i[issues pending out_of_date could_not_run].include?(state)

  # Hash of {field => value} + {document => file id}. The agent passes the values it compared; the gate
  # passes the KYC's current DB values — if they differ, the result is :out_of_date
  def self.fingerprint_of(values, readings); end
end
```

### 7.4 Job

`app/packs/core/investor_kycs/jobs/kyc_doc_extractor_job.rb`

- New args `mode` (default `:extract`) and `run_id`.
- `:verify` does **not** use the Redis redirect marker or the processing page. At the end it broadcasts the bar frame:

  ```ruby
  # Content-free: each browser fetches the bar with its own login (V23), as broadcast_journey_change does
  src   = verification_status_investor_kyc_path(investor_kyc)
  frame = %(<turbo-frame id="kyc_verification_status_#{investor_kyc.id}" src="#{src}"></turbo-frame>)
  Turbo::StreamsChannel.broadcast_replace_to(investor_kyc, :verification, target: "kyc_verification_status_#{investor_kyc.id}", html: frame)
  ```

- `rescue` in verify mode: write `state: could_not_run` (same run-id guard), then broadcast.
- Fund-user journey invalidation (lines 50-57) stays for `:extract` only (V10).

### 7.5 Controller

`app/packs/core/investor_kycs/controllers/investor_kycs_controller.rb`

| Where | What it does |
|-------|--------------|
| `update` | Keeps **all** agent keys (V7): `KycVerificationStore::AGENT_KEYS` |
| `update` / `create`, extractor enabled | Investor **Submit KYC** and every staff **Save**: `start_verification_run`, then redirect to the KYC page with `verify_run=<run id>`. **Save Draft**: no check |
| `update`, `submit_action == "final"`, extractor enabled | Validates and saves; the KYC stays a draft until Send To Fund |
| `verification_status` (GET) | The bar for the viewer (HTML), or its state (JSON) |
| `check_again` (POST) | Starts a check without saving; ignored while one runs; refused once the KYC is sent (policy) |
| `send_to_fund` (POST) | Params `confirm_details` (the tick) and `typed_confirm`. Re-checks the popup's rules (E5), runs full validation for the investor (E6), sets `completed`, stores the confirmation |
| `reopen` (POST) | Staff: back to draft, no email; the confirmation moves to the history (R3, R6) |
| before-action lists | The three investor-facing actions are in the `signed_id` / API / `set_investor_kyc` lists (V20) |

- A refused or failed send goes back to the KYC page with the reason in an alert.

### 7.6 Policy

| Rule | Allowed |
|---|---|
| `send_to_fund?` | `update?` — an already sent KYC is refused by the controller, with the reason |
| `check_again?` | `update?`, and the KYC is **not sent** — each check costs AI calls |
| `reopen?` | `request_updates?`, and the KYC is submitted |
| `verification_status?` | `show?` |

### 7.7 Views and JS

**Form** — `_form.html.erb`, extractor enabled only: hide the checkbox (lines 473-476) and **Submit KYC**; keep **Save**.
Move the button row into one partial first (V13).

**Show page** — `show.html.erb`, at the very top (above the journey panel):

```erb
<%# Verification status bar: live while a check runs, and the next step on any later visit (section 5.3) %>
<% if @investor_kyc.entity.kyc_doc_extractor_active? %>
  <%= turbo_stream_from @investor_kyc, :verification,
        data: { controller: "journey-catch-up",
                journey_catch_up_frame_value: "kyc_verification_status_#{@investor_kyc.id}",
                journey_catch_up_src_value: verification_status_investor_kyc_path(@investor_kyc, signed_id: params[:signed_id]) } %>
  <div data-controller="verification-watch"
       data-verification-watch-run-value="<%= params[:verify_run] %>">
    <%= turbo_frame_tag "kyc_verification_status_#{@investor_kyc.id}" do %>
      <%= render "investor_kycs/verification_status", investor_kyc: @investor_kyc %>
    <% end %>
  </div>
  <%= render "investor_kycs/send_to_fund_modal", investor_kyc: @investor_kyc %>
  <%= render "investor_kycs/issues_found_modal", investor_kyc: @investor_kyc %>
<% end %>
```

- `journey-catch-up` compares a version attribute before swapping — give the bar a `data-journey-version` of
  `"#{state}-#{run_id}-#{checked_at}"`, or generalise the controller's name (`panel-catch-up`) with the same logic.
- **Send To Fund** button sits in the action bar (next to **Edit**) and inside the bar for `clean` / `issues`.

**`_verification_status.html.erb`** — renders `gate.next_step` (5.3) and carries
`data-state`, `data-run-id`, `data-auto-popup` for the Stimulus controller. While `running`, it includes
`data-controller="processing-poll"`-style polling of its own frame every 4 s (E15).

**`verification_watch_controller.js`** (new, small):

```js
// Opens the right popup once, when the bar reports a final state for the run this page is watching
// (the page the user landed on after Save). Staff viewers, return visits and refreshes never match.
static values = { run: String }
// on connect and on every turbo:frame-load of the bar:
//   bar.dataset.runId === this.runValue && bar.dataset.autoPopup && !sessionStorage["kyc-popup-" + run]
//   → open #sendToFundModal or #issuesFoundModal, set the sessionStorage flag,
//     history.replaceState to drop ?verify_run (E17)
```

**Popups** — `_send_to_fund_modal.html.erb` (standard + acknowledge variants) and `_issues_found_modal.html.erb`, both
copying the **Request Updates** modal structure (V17). Use Bootstrap theme classes (`bg-primary-subtle`,
`bg-success-subtle`, `bg-warning-subtle`, `text-danger`), not the hex colours the existing modals hard-code.
Both variants render the same checkbox, so one small `send-to-fund` Stimulus controller serves both: it enables
**Send** / **Send anyway** only when the box is ticked, and — when the popup has the `confirm` input — the input
trims/case-folds to `confirm` (new, V18). It also resets the box and input each time the popup opens, so an
auto-opened popup is never pre-ticked. Move the form's `submitKycConfirmModal`
cards into a shared partial so all popups say the same thing.

### 7.8 Where the fund team sees an acknowledgement

- `verification.confirmed = { at, by, by_id, as, check_state, issues }` on **every** send.
- **KYC page bar** — while the KYC is sent (5.3).
- **Extraction Report tab → "Sent to the fund"** — every send, newest first: when, who, what the check said, the
  acknowledged issues. Earlier sends stay listed after **Re-open** / **Request Updates** (`verification.history`).
- `completed_by_investor` still ends up `true` (V3), so lists, stats and reports that read it keep working.
- **No mailer change.**

### 7.9 Tests to update

| Feature | Why |
|---------|-----|
| `features/kyc/kyc_doc_first_wizard.feature` | Form after upload: "not yet checked"; no checkbox |
| `features/ai/support_agents/kyc_doc_extractor_cross_verify.feature` | Results after **Submit KYC**, against the saved value (E1) |
| `features/ai/support_agents/kyc_doc_extractor_freshness.feature` | Freshness after Save; replaced doc (E2) |
| `features/ai/support_agents/kyc_doc_extractor_indicators.feature`, `features/kyc/kyc_doc_extractor_indicators.feature` | Badges from the verify run |
| `features/ai/support_agents/kyc_doc_extractor_reextract.feature` | Re-extract resets to pending |
| New `features/kyc/kyc_send_to_fund.feature` | The flow end to end — what it covers, and what it does not yet: 14.4 |
| Investor features clicking **Submit KYC** with the extractor on | Now Submit KYC → show page → popup → Send |

In tests the job runs inline, so the bar is already final on load — that is exactly E12 and exercises the
"popup on load" path. The live-broadcast path needs one scenario with the job held (`perform_later` queued, then run).

---

## 8. LLM cost — why caching per file matters

Meera saves **3 times** before sending.

| | Upload | Save 1 | Save 2 | Save 3 | **Total** |
|---|---|---|---|---|---|
| **Today** (one pass, never re-checked) | 7¹ | 0 | 0 | 0 | **7** (stale verdicts) |
| **Naive split** (every check on every Save) | 2 | 7–8 | 7–8 | 7–8 | **~24** |
| **Proposed** (readings per `file.id`, comparisons cached) | 2 | 5² | 0 | 0–1³ | **7–8** |

1. 2 extraction + 2 standalone validity + 1 CML XV read + 1 name compare + 1 bill date.
2. 4 readings (one per file) + 1 non-exact name compare.
3. Only if a compared value changed or a file was replaced.

Caching also makes the **wait** short: a re-save with unchanged files finishes in about a second, so the
popup appears almost immediately.

```mermaid
flowchart LR
    S[Save] --> Q{Reading for<br/>this file.id<br/>cached?}
    Q -- yes --> R[Reuse · 0 calls]
    Q -- no --> L["1 LLM call:<br/>valid? + XV values + date"] --> W[Store reading]
    R --> CMP{Saved value ==<br/>reading value?}
    W --> CMP
    CMP -- exact --> V[Verified · 0 calls]
    CMP -- differs --> CC{Pair compared<br/>before?}
    CC -- yes --> V2[Reuse verdict · 0 calls]
    CC -- no --> L2[1 small compare call]
```

---

## 9. Decisions

| # | Problem | Decision | Why | Not chosen | Where |
|---|---------|----------|-----|------------|-------|
| 1 | Save must not wait on LLM calls | Verify in a background job; Save redirects to the show page at once | Web requests never wait on LLMs | Inline check; the full-screen processing page (blocks the user) | job, `update` |
| 2 | Result must reach a page that may or may not be listening | **Store** the result; the bar renders from the store; broadcast only says "reload" | Covers return visits, late subscribers, refreshes, lost sockets (E10–E12) | Broadcast-only | gate, bar endpoint |
| 3 | Broadcast content would be the same for every viewer | Broadcast a frame `src`; each browser fetches with its own login | Same pattern as the journey panel (V23); no per-user rendering in the job | Rendering the bar in the job | job |
| 4 | Only the saver should get a popup | `?verify_run=<run id>` marks the watching page; popup only when the bar's run id matches, once | Staff viewers, return visits and refreshes never pop (E11, E13, E17) | Popup for anyone on the page | `verification-watch` |
| 5 | Sockets fail for magic links after 2 h | Bar polls while `running` | Same fallback the processing page uses today (E15) | Stream only | bar partial |
| 6 | Overlapping runs and concurrent edits | `run_id` guard + write only agent keys under a lock | E14, E18 (V25) | Last writer wins | agent |
| 7 | A dead job leaves "Checking…" forever | `running` older than 5 min reads as `could_not_run` | E16 | Manual cleanup | gate |
| 8 | Send To Fund is always shown; how strict? | Checkbox in **both** popups; errors add a typed `confirm` | Every send carries the investor's declaration (as the form checkbox intended); sending over an error is deliberate and recorded; never strands an investor | Hiding the button on errors; checkbox only on errors | modal, `send_to_fund` |
| 9 | The popup is not a security boundary | `send_to_fund` re-checks acknowledgement; `submit_action=final` refused when the extractor is on | E5 | JS only | controller |
| 10 | "Enabled" has two meanings (V14) | Flag **and** enabled agent | E4 | Flag alone | `Entity` |
| 11 | Repeated Saves multiply LLM cost and wait time | Cache readings per `file.id`, comparisons per pair | Cost ≈ today; re-saves finish in ~1 s | Re-run everything | agent |
| 12 | New `json_fields` keys wiped by a form save (V7) | Preserve `AGENT_KEYS` in `update` | Same mechanism as `extraction_results` today | New table (schema change — needs approval) | controller |
| 13 | Today the KYC side of cross-verify may be an in-memory value (V8, V26) | Verify mode compares **only the DB value** (reloaded at job start) with the document reading; fingerprint from the compared snapshot | What is checked is what the fund receives; mid-run changes show as out of date (E19) | Comparing freshly extracted / form-posted values | agent, gate |

---

## 10. Open decisions

| # | Question | Recommendation |
|---|----------|----------------|
| D-A | Is **Partial Match** a verification error? | **No** — show it as a note in the bar and popups; no `confirm` needed. |
| D-B | Fund staff (checkbox hidden for them too): same Send To Fund flow and auto popups after their own Save? | **Yes** — same flow; label *Mark as Submitted* for staff is worth considering. |
| D-C | **Could not check** (LLM outage): what may the user do? | Allow Send To Fund with checkbox + `confirm`, and show "unchecked" to staff. |
| D-D | A staff send would now fire the **submission notification** (V11). | Send it only when an investor sends, as today. |
| D-E | Compare each value with **its own source document** too (catches an edited `address` with no XV rule)? | Yes, as a note — reuses the extraction reading, no extra LLM call. |
| D-F | Checkbox text reads *"I confirm **the all** details…"*. | Fix to *"I confirm all details provided are complete to the best of my knowledge."* |
| D-G | Tell the user when a check finishes **while they are away** (email / in-app)? | **No** — checks take seconds to a minute and the bar shows the result on return; a notification needs a mailer change. |
| D-H | Auto-open the popup on a **return visit** when the result is new to them (E11)? | **No** — popups only right after their own Save; the bar's next step is enough and avoids nagging. |

---

## 11. Not covered here

- The agent configuration screen (rules unchanged).
- CKYC/KRA step order — unchanged.
- The mobile app KYC flow.
- Mailers — untouched.
- Screen mocks of the status bar (each state in 5.3) and the three popups — to be produced at design stage
  against the **Request Updates** modal and the current show page.

---

## 12. Review — problems found in this design, explained with examples

I re-read sections 1–11 against the code and found **14 problems in my own design**. This section explains each
one as a short story: **who does what, what goes wrong on screen, why, and what changes**.

### 12.1 Words used in this section

| Word | Meaning |
|------|---------|
| **Meera** | The investor filling in her KYC. She came in through an emailed link (a "magic link") and has no password. |
| **Ravi** | A fund operations user (fund staff) who reviews KYCs. |
| **The check** | The background job that compares Meera's saved details with her documents (section 3: verification). |
| **The bar** | The strip at the top of the KYC page: "Checking your documents…", "No issues", "2 issues found"… |
| **Journey** | The step tracker fund staff see at the top of a KYC page: *Send form → Submit KYC → Review KYC → Verify*. When a KYC's details are edited after Ravi reviewed it, the journey **moves back** to *Review KYC* and his sign-off is cleared, so he reviews again. Investors never see it. |
| **Check notes** | The data the check stores on the KYC: "running / clean / 2 issues", when, by which run, who confirmed. (In code: the `verification` key inside `json_fields`.) |
| **Custom fields** | The fund's own extra questions on the KYC form (Occupation, Nominee…). They are stored in the same place as the check notes — that shared storage causes R1 and R5. |

### 12.2 All 14 at a glance

| # | In one line | Who is hurt | How bad |
|---|-------------|-------------|---------|
| R1 | Every Save clears Ravi's review, even when nothing was edited | Fund staff | **Must fix** |
| R2 | Meera's bar is stuck on "Checking…" forever | Magic-link investors | **Must fix** |
| R3 | Ravi can no longer quietly re-open a submitted KYC | Fund staff | **Must fix** |
| R4 | Meera is told "no issues — Send", then Send fails | Investors | **Must fix** |
| R5 | Ravi cannot send a KYC because of an old, unrelated field | Fund staff | **Must fix** |
| R6 | After "Request Updates" the page still says "Sent" | Investors + staff | Gap |
| R7 | A bill goes out of date after the check; page still says "no issues" | Fund staff | Gap |
| R8 | The progress text flickers | Everyone watching | Gap |
| R9 | Ravi fixes a typo and gets a "Send To Fund" popup | Fund staff | Gap |
| R10 | Ravi's edit after sending creates an issue nobody sees | Fund staff | Gap |
| R11 | The form is filled from a wrong document with no warning | Investors | Improvement |
| R12 | A newly added document is not noticed | Fund staff | Improvement |
| R13 | Clicking "Check again" five times starts five checks | Cost | Improvement |
| R14 | Small mistakes in my code samples | Developer | Improvement |

```mermaid
flowchart LR
    subgraph MUST["Must fix before build"]
        R1[R1 review cleared<br/>on every Save]
        R2[R2 bar stuck for<br/>magic-link investors]
        R3[R3 staff cannot<br/>re-open]
        R4[R4 Send offered on an<br/>incomplete form]
        R5[R5 old field blocks<br/>a staff send]
    end
    subgraph GAP["Gaps"]
        R6[R6 stale Sent bar]
        R7[R7 bill expires later]
        R8[R8 flicker]
        R9[R9 popup for staff]
        R10[R10 hidden re-check]
    end
    subgraph BETTER["Improvements"]
        R11[R11 wrong document]
        R12[R12 added document]
        R13[R13 repeat clicks]
        R14[R14 code samples]
    end
    MUST --> GAP --> BETTER
```

---

### 12.3 Must fix

#### R1 — Every Save clears Ravi's review, even when nothing was edited

| | |
|---|---|
| **Background** | The journey moves back to *Review KYC* whenever a KYC's **details** change after review. That is correct: if Meera changes her bank account, Ravi must look again. |
| **Example — step by step** | 1. Monday: Ravi reviews Meera's KYC and signs off. Journey: *Review KYC ✅ → Verify*.<br>2. Tuesday: a colleague opens the KYC form, changes **nothing**, clicks **Save**.<br>3. My design writes a check note — "check running, run R7" — as part of that Save.<br>4. The app sees "something on the KYC changed" and cannot tell a check note from a real detail.<br>5. Journey moves back: *Review KYC ⬜*. Ravi's sign-off is gone. |
| **What Ravi sees** | A KYC he already reviewed is back in his "to review" list, with the note "KYC details changed after review". Nothing actually changed. This would happen on **every** Save of every reviewed KYC. |
| **Why** | Check notes and custom fields share one storage box (12.1). The journey watches that box. My design put check notes into it through the normal Save path. |
| **Fix** | Write check notes through a **separate, small writer** that the journey does not watch (the extraction agent already saves this way today, which is why extraction never moves the journey). |
| **Same example after the fix** | Steps 1–2 the same. Step 3: the Save stores the form (unchanged). The check note is written separately. Journey stays *Review KYC ✅*. If the colleague **did** change the address, the journey moves back — as it should. |
| **For the developer** | `journey_hook` → `journey_details_changed!` for any saved change outside `JOURNEY_BOOKKEEPING_COLUMNS`; `json_fields` is not in it (`investor_kyc_action.rb:6-12, 75-77`). Add `KycVerificationStore.write(kyc, key => value)`: row lock, reload, set one agent key, `save(validate: false)`. Use it for `running`, the result, `could_not_run`, `confirmed`. |

#### R2 — Meera's bar is stuck on "Checking…" forever

| | |
|---|---|
| **Background** | Meera has no password. Every page she opens works only because her link carries a secret token (`?signed_id=…`). A request **without** the token is sent to the login page. |
| **Example — step by step** | 1. Meera clicks **Save**. She lands on her KYC page; the bar says "Checking your documents…".<br>2. The check finishes after 15 s and tells her browser: "reload the bar from this address".<br>3. My design builds that address inside the background job — which does not know Meera's token.<br>4. Her browser asks for the bar without the token → the app answers with the **login page**.<br>5. The bar never updates. No popup opens. |
| **What Meera sees** | "Checking your documents…" for ever (or a login form inside the bar). She has no password to log in with. |
| **Who is not affected** | Ravi and logged-in investors — their session logs them in without a token. That is why this is easy to miss in testing. |
| **Fix** | The job sends only a **nudge**: "something changed". Meera's page then reloads the bar from **its own address**, which already has her token. |
| **Same example after the fix** | Step 2: the nudge arrives. Step 3: her page asks for the bar **with** the token. Step 4: the bar turns ✅ and the Send To Fund popup opens. |
| **For the developer** | `skip_before_action :authenticate_user! … if: -> { params[:signed_id].present? }` (`investor_kycs_controller.rb:17`). Broadcast a hidden `<span id="kyc_verification_ping_<id>" data-version="…">`; `verification-watch` reloads the frame from the page's `src`. Poll and catch-up use the same `src`. |

#### R3 — Ravi can no longer quietly re-open a submitted KYC

| | |
|---|---|
| **Background** | Today, on a **submitted** KYC, Ravi can open the form, **untick** "I confirm all details…" and Save. The KYC silently goes back to *Draft*, and Meera can edit it again. No email is sent. |
| **Example — step by step** | 1. Meera sends her KYC. It is locked.<br>2. She phones Ravi: "I uploaded the wrong cheque, please let me change it."<br>3. Today: Ravi unticks the box → Save → KYC is a draft again → Meera edits.<br>4. With my design the box is hidden (extractor enabled). **There is nothing for Ravi to untick.** |
| **What Ravi is left with** | Only **Request Updates** — which emails Meera a fresh link and a "please update your KYC" message. Fine sometimes, but not the same: it is not silent. |
| **Fix** | A staff-only **Re-open KYC** button on the KYC page, with the standard popup ("KYC goes back to Draft · the investor can edit again · no email is sent"). |
| **Same example after the fix** | Step 4: Ravi clicks **Re-open KYC** → confirms → KYC is a draft → Meera edits and sends again. |
| **Decision needed** | [D-I](#13-open-decisions-from-the-review): add the button, or accept that Request Updates is the only way. |
| **For the developer** | The untick path is `investor_kyc_action.rb:20-25`. Policy `reopen?` can delegate to `request_updates?`. |

#### R4 — Meera is told "no issues — Send", then Send fails

| | |
|---|---|
| **Background** | Today the form has two investor buttons: **Save Draft** (no checks — half-filled forms are fine) and **Submit KYC** (checks every required field). My design removes Submit KYC, leaving only **Save** — which checks nothing. |
| **Example — step by step** | 1. Meera fills the form but leaves **IFSC code** empty (it is required).<br>2. She clicks **Save**. Saved — drafts may be incomplete.<br>3. The check compares her documents with her details: PAN matches, bill is recent. **No issues.**<br>4. The popup opens: *"Documents checked — no issues. Send your KYC to the fund."*<br>5. She ticks the box and clicks **Send**.<br>6. Only now are required fields checked → *"IFSC code can't be blank"* → she is thrown back to the form. |
| **What Meera feels** | "You just told me everything was fine." |
| **Why** | "Documents match" and "form is complete" are two different questions. My design asked the second one only at the last step. |
| **Fix** | Two parts, both decided 2026-12-12:<br>**1. Save Draft shows the list.** Every Save runs the form's own completeness check (plain code, instant — no AI, no waiting for the document check) and the KYC page lists what is missing: required details, required custom fields and required documents.<br>**2. Send To Fund is greyed out while anything is missing**, with a tooltip: *"Complete the form first — 1 required detail is missing."* It is still shown, never hidden. |
| **Two kinds of issue — different treatment** | **Missing required detail** (IFSC empty, required document not uploaded) → Send To Fund **greyed out**; cannot be sent with `confirm`. Fixed only by completing the form.<br>**Document issue** (PAN mismatch, stale bill) → Send To Fund **enabled**; popup lists the issue and asks for checkbox + `confirm`. |
| **Same example after the fix** | Step 2: she clicks **Save** and lands on her KYC page. At once the bar says *"1 required detail is missing: IFSC code. Next step: Edit KYC to complete the form."* **Send To Fund is greyed out**; hovering shows the tooltip.<br>Step 3: the document check still runs and adds its result below ("Documents checked — no issues").<br>Step 4: **no Send popup opens**. An *Issues found* popup lists the missing detail with **Edit KYC**.<br>Step 5: she fills IFSC → Save → nothing missing, no document issues → Send To Fund turns on and the Send popup opens. |
| **Draft saving is unchanged** | Save never refuses a half-filled form — Meera can still stop and come back. The list is information, not a block on saving. |
| **For the developer** | `interim` posts `validate=false` (`interim_save_controller.js`), honoured at `investor_kycs_controller.rb:650`. After the save, call `investor_kyc.valid?` and store `errors.full_messages` as `verification.form_errors` via the store (R1) — it already covers core fields (`investor_kyc.rb:202`), required custom fields (`with_custom_field.rb:124, 397`) and required file fields (`investor_kyc.rb:243`). `KycVerificationGate#sendable?` is false while `form_errors` is non-empty; `send_to_fund` refuses too and keeps full validation as the backstop (E6). A disabled Bootstrap button fires no tooltip — put the tooltip on a wrapping `<span>`. Staff follow the same rule only if D-K says so: today staff may submit incomplete KYCs (`validate: false`). |

#### R5 — Ravi cannot send a KYC because of an old, unrelated field

| | |
|---|---|
| **Background** | Fund staff may save a KYC with imperfect custom fields — but when a custom field **changes**, the app re-checks all of them (format, range, pattern). Pure status actions, like Verify, are deliberately exempt so an old value cannot block them. |
| **Example — step by step** | 1. Last year Meera's KYC was imported with **Mobile = "98765"** (too short; the rule was added later).<br>2. Ravi fills in the rest for her and clicks **Send To Fund**, ticks the box, **Send**.<br>3. My design stores "Ravi confirmed at 10:42" as a check note — in the same storage box as the custom fields.<br>4. The app sees "the box changed" → re-checks **all** custom fields → *"Mobile is too short"*.<br>5. The send is refused. Ravi did not touch Mobile. |
| **What Ravi sees** | An error about a field he never edited, on an action that is only a status change. |
| **Fix** | Same as R1: the send changes **only the status**; the "who confirmed" note is written afterwards by the separate writer. |
| **Same example after the fix** | Step 3: status → *Submitted*. Step 4: nothing in the box changed, so no re-check. Step 5: sent; then the confirmation note is stored. |
| **For the developer** | `custom_field_values_valid?` runs when `json_fields != json_fields_in_database` for a staff save (`investor_kyc_action.rb:40-55`). |

---

### 12.4 Gaps

| # | Example — step by step | What goes wrong | Fix | Same example after the fix |
|---|------------------------|-----------------|-----|----------------------------|
| **R6**<br>Stale "Sent" bar | 1. Meera sends her KYC with one acknowledged issue (PAN mismatch).<br>2. Bar: *"Sent on 12 Dec with 1 acknowledged issue"*.<br>3. Ravi clicks **Request Updates**. Status goes back to *Link Sent*.<br>4. Meera opens her link. | Request Updates resets the status but not the check notes. The old "confirmed by Meera, 12 Dec" note is still there, so the page is confused: status says "not submitted", notes say "sent". | Request Updates (and R3's Re-open) move the old confirmation into a history list and reset the bar. | Step 4: the bar shows the last check's result again with **Edit KYC** / **Send To Fund**, not "Sent". (As built: no "the fund asked for updates" line — the email says that.) When she sends again, a new confirmation is recorded; the old one stays in history. |
| **R7**<br>Bill expires after the check | 1. Meera's electricity bill is dated **20 Sep**. Limit: 3 months.<br>2. **12 Dec**: check runs → 2 months 22 days old → *Fresh*. Bar: "no issues".<br>3. She does not send yet.<br>4. **22 Dec**: she comes back and clicks Send To Fund. | The bill is now 3 months 2 days old — **stale** — but nothing on the KYC changed, so the stored result still says "no issues". She sends a stale document with a clean record. | The bar re-does the date sum each time it is shown (the bill's date is already stored; this needs no AI call). | Step 4: bar *"1 issue: Address Proof is now older than 3 months"*. She gets the acknowledge popup, or uploads a newer bill. |
| **R8**<br>Flicker | 1. Meera's page shows *"Checking — PAN Card (2 of 4)"* (pushed live by the job).<br>2. Every 4 s the page also re-asks the server for the bar (the safety net from E15).<br>3. The server only knows "running", not "2 of 4". | The text jumps: "PAN Card (2 of 4)" → "Checking…" → "CML (3 of 4)" → "Checking…". | The 4-second re-ask replaces the bar **only if the state changed** (running → clean). While running it leaves the progress text alone. | Text counts up smoothly; at the end the bar switches once. |
| **R9**<br>Popup for staff | 1. Meera's KYC is a half-filled draft.<br>2. Ravi spots a typo in her name, fixes it, clicks **Save**.<br>3. The check runs; no document issues. | The **Send To Fund** popup opens in front of Ravi. One tick and one click and he has submitted Meera's unfinished KYC for her. | Popups open by themselves **only for investors**. Staff see the bar and can click the button if they mean to. | Step 3: Ravi sees the bar turn ✅. No popup. The KYC stays a draft. |
| **R10**<br>Hidden re-check | 1. Meera sent a clean KYC. Bar: *"Sent on 12 Dec"*.<br>2. **14 Dec**: Ravi corrects her PAN on the form — and mistypes it.<br>3. The check runs → *Mismatch with CML*. | The bar for a sent KYC only ever says "Sent on 12 Dec". The new mismatch is stored but shown nowhere obvious. Ravi verifies a KYC with a wrong PAN. | For staff, the sent bar gets a second line with the latest check. | Step 3: bar *"Sent on 12 Dec · Re-checked 14 Dec after an edit — 1 issue: PAN does not match CML"*. Meera still sees only "Sent on 12 Dec". |

---

### 12.5 Improvements

| # | Example — step by step | What could be better | Suggestion | Same example after |
|---|------------------------|----------------------|------------|--------------------|
| **R11**<br>Wrong document | 1. Meera uploads her **Aadhaar card** in the *PAN Card* slot by mistake.<br>2. Extraction reads it and fills *Name* and a 12-digit number into *PAN*.<br>3. The form opens, pre-filled with wrong values, **no warning** — because "is this really a PAN card?" now waits for Save.<br>4. She reviews 20 fields, saves, and only then learns the document was wrong. | Today that question is asked **in the same AI call** as extraction — it is free. My split moved it to Save, costing one extra AI call per document, and delaying the warning. It also breaks a recent rule: Re-extract re-reads a field whose value came from a wrong document, and needs that answer at extraction time. | Ask the question during extraction as today and store the answer. The check reuses it at Save. | Step 3: the form opens with *"The file in PAN Card does not look like a PAN card — please replace it."* She fixes it before reviewing anything. First-Save AI calls in section 8: **5 → 3**. Needs [D-J](#13-open-decisions-from-the-review). |
| **R12**<br>Added document | 1. Check is clean on Meera's 4 documents.<br>2. Ravi uploads a 5th, *Board Resolution*, in the Documents tab.<br>3. Meera clicks Send To Fund. | "Has anything changed since the check?" looked only at documents that have extraction rules. The 5th has none → not noticed → still "no issues", though nobody checked it. | Watch **every** document on the KYC: added, replaced or removed all mean "changed since the check". | Step 3: bar *"Your documents changed after the last check — Check again."* |
| **R13**<br>Repeat clicks | 1. Bar says "could not check". Meera clicks **Check again** five times quickly. | Five checks start. Only the last result is kept (E14), but all five use AI calls. Separately, a crashed check leaves **Send To Fund** disabled for 10 minutes — long, when a normal check takes under a minute. | Ignore **Check again** while a check is running. Treat a check as crashed after **5** minutes, not 10. | One check runs; the button shows "Checking…" until it ends. |
| **R14**<br>Code samples | — | Three details in section 7.5's sample would not run as written, and "write only the check notes" (E18) should also apply to **extraction**, which has the same overwrite problem today. | Developer notes only: define `investor_user` / `acting_user` as `update` does (lines 648-649); set `@bread_crumbs[:Edit]` before `render :edit`; pass `validate` as a boolean. | — |

---

### 12.6 What this changes in the earlier sections

| Section | Change | From |
|---------|--------|------|
| 5.2 / 5.3 (states, bar) | New state **incomplete** ("required details missing"); the *Sent* bar shows staff the latest re-check; freshness re-read each time | R4, R10, R7 |
| 5.4 (popups) | Popups open by themselves for investors only | R9 |
| 7.2 / 7.4 / 7.5 (agent, job, controller) | All check notes written by the separate writer; the job sends a nudge, not an address; validity asked during extraction | R1, R5, R2, R11 |
| 7.5 / 7.7 (new buttons) | **Re-open KYC** for staff; **Check again** ignored while running | R3, R13 |
| 7.9 (tests) | One scenario per finding R1–R7, each using the example above | all |


## 13. Open decisions from the review

| # | Question | Recommendation |
|---|----------|----------------|
| D-I | How do staff re-open a submitted KYC once the checkbox is hidden (R3)? | A staff-only **Re-open KYC** button — silent, like unticking today. Request Updates stays for "ask the investor". |
| D-J | May the form warn about a wrong document **before** Save (R11), or must every verdict wait for Save? | Warn before Save for *Invalid Doc* only — it stops the investor reviewing values read from the wrong file. Cross-verify and freshness stay on Save. |
| D-K | **Decided for investors (R4):** missing required details are listed on every Save and grey out Send To Fund. **Decided for staff (2026-12-12):** no KYC becomes Submitted or Verified while required details are missing — by any path. | See section 15. (The earlier recommendation, "keep today's freedom for staff", was rejected: Verify validated nothing, so blocking only Mark as Submitted would have stopped nothing.) |

---

## 14. As built (2026-12-12)

### 14.1 The flow that was built

```mermaid
flowchart TD
    U[Investor uploads documents] --> X[Extract run<br/>fills the form · keeps each file's validity answer]
    X --> F[KYC form<br/>no confirm tick when the extractor is on]
    F -- "Save Draft" --> D[Saved as draft<br/>no AI check]
    F -- "Submit KYC" --> S[Validated + saved as draft<br/>check run starts]
    F -- "Submit KYC, form has no rules" --> NR[Saved as draft<br/>recorded as not_required]
    NR --> B
    ST[Fund staff Save] --> S
    S --> J[KycDocExtractorJob mode verify<br/>saved DB values vs documents]
    J --> B[KYC page status bar<br/>from the stored result]
    D --> B
    B -- "investor's own run, clean / not_required" --> P1[Send To Fund popup<br/>tick]
    B -- "issues / could not run / missing details" --> P2[Issues found popup<br/>Edit KYC · Send anyway…]
    P2 -- "Send anyway…" --> P3[Send To Fund anyway<br/>tick + type confirm]
    P1 --> C[Completed · fund notified<br/>confirmation recorded]
    P3 --> C
    C -- "staff Re-open / Request Updates" --> H[Back to draft / link sent<br/>confirmation moved to history]
```

### 14.2 What changed from the design, and why

| Design said | Built | Why |
|---|---|---|
| The check runs on **every Save**; the form has one Save | The form keeps **Save Draft + Submit KYC**. With the extractor on, **Submit KYC** validates, saves and starts the check; **Save Draft** only saves. Fund staff **Save** checks too (no popups) | Decided with the user: familiar buttons, no AI run on drafts. Submit no longer opens the "Submit KYC? — locked / notified" popup when the extractor is on: nothing is sent until Send To Fund |
| `submit_action=final` refused when the extractor is on | It means "validate, save and check" — the KYC stays a draft until Send To Fund | Follows from the row above |
| Merge the validity / cross-verify / date prompts into one call | Prompts kept separate; each answer **cached per uploaded file id** (`document_readings`), comparisons cached per pair of values | Same cost on a re-save (nothing re-asked), and the existing test stubs route by prompt text |
| Missing details listed on every Save (R4) | Listed on the KYC page whenever it is shown — plain validation, no AI — so a Save Draft shows them too | Same outcome |
| R10 — staff see a re-check of a sent KYC | Built: staff bar adds *"Re-checked … after an edit — …"*; the investor's bar says only *"Sent on …"* | — |
| A form with no rules skips the check | **Submit KYC** on such a form records a run with state `not_required` (`KycVerificationStore.record_unchecked_submit`) and still opens the Send To Fund popup | Without a run id the page had nothing to auto-open, so Submit looked like it did nothing |
| One set of "next step" words | Investor-facing words say **Submit KYC again**; staff words say **Save** (bar, issue fixes, issues popup) | Investors no longer have a Save that checks — the earlier "fix it and Save" pointed them at Save Draft, which runs no check |
| Missing details named by attribute | `KycVerificationGate#form_errors` returns the **field label** for a blank field (custom field label, else the column name); an all-capitals column (`PAN`, `CIN`) keeps its spelling | `human_attribute_name("PAN")` gives "Pan" |
| Mark as Submitted popup = Send To Fund popup | Staff popup says **No one is emailed** in place of "The fund team is notified" | `InvestorKycUpdate` notifies only when `submitted: investor_user` |

### 14.3 Where the code is

| Piece | File | What it does |
|---|---|---|
| Writer of the check's keys | `app/packs/core/investor_kycs/services/kyc_verification_store.rb` | `extraction_results`, `document_readings`, `verification` read **and** written under one row lock, with `update_columns` — never the KYC's details, never the journey (R1, R5, E14, E18). `start_run`, `finish_run`, `merge_verification`, `record_unchecked_submit` (no-rules Submit), `archive_confirmation` (Re-open / Request Updates move the send to history, R6) |
| The one answer for state / issues / sendable | `app/packs/core/investor_kycs/services/kyc_verification_gate.rb` | `extractor_active?` (flag **and** enabled agent), `state`, `issues`, `notes`, `form_errors`, `sendable?`, `acknowledgement_required?`, `auto_popup`, fingerprint, freshness re-done against today (R7), `STUCK_AFTER = 5.minutes` |
| Agent, two modes | `app/packs/ai/support_agents/services/kyc_doc_extractor_agent.rb` | `mode: :extract` fills the form (`save_extraction`: under a row lock, writes only the fields it filled and its own keys, R14); `mode: :verify` (`verify_saved_values`) compares the **DB snapshot** with the documents, caches readings per file id |
| Job | `app/packs/core/investor_kycs/jobs/kyc_doc_extractor_job.rb` | `perform(…, mode = "extract", run_id = nil)` only dispatches to `perform_extract` / `perform_verify`; verify: live progress + a content-free ping; a failure marks the run `could_not_run`. The split matters: a method-level `ensure` runs even after an early `return`, so when both modes shared one method the extract-only `store_redirect(nil)` ran after every verify run and raised (a 500 after Submit) |
| Controller | `app/packs/core/investor_kycs/controllers/investor_kycs_controller.rb` | `update`/`create` start the run (`start_verification_run`), keep the agent keys, drop the H9 tick when the extractor is on; new `send_to_fund`, `check_again`, `reopen`, `verification_status`; `request_updates` archives the confirmation |
| Policy | `investor_kyc_policy.rb` | `send_to_fund?` / `check_again?` → `update?`; `reopen?` → `request_updates?` + sent; `verification_status?` → `show?` |
| Screens | `views/investor_kycs/_verification_bar`, `_send_to_fund_modal`, `_verification_issues_modal`, `_reopen_kyc_modal`, `_form_save_buttons`, `_kyc_sends` (send history, in `_details`); `show` and `_form` | Bar + popups in one turbo-frame; form buttons in one partial (was copied three times) |
| Words | `helpers/kyc_verification_helper.rb` | Bar message and next step per state, issue fixes |
| JS | `controllers/verification_watch_controller.js`, `send_to_fund_controller.js` | Reload the bar on ping / poll (only when its version changed, never under an open popup); open the popup once on the saver's page; enable Send on tick (+ typed confirm) |
| Routes | `config/routes/core.rb` | `send_to_fund`, `check_again`, `reopen`, `verification_status` (member) |

### 14.4 Tests

| Feature | Covers |
|---|---|
| `features/kyc/kyc_send_to_fund.feature` (new, browser) | E2 clean → Send To Fund (tick cleared on re-opening the popup); E1 mismatch → Send anyway with typed confirm; Save Draft runs no check; E6/R4 missing details grey out Send; R3/R6 staff Re-open + send history; E8 failed comparison; E5 server refusal; Check again on a sent KYC; E16 dead check; E18/E19 change during the check; R9 staff Save |
| `features/ai/support_agents/kyc_doc_extractor_{cross_verify,freshness,reextract}.feature` | The shared step "I run the KYC doc extractor agent" now runs extract **then** verify, as upload → Submit does; document stubs carry a file id |

Regression set run on 2026-12-12 (pcuc, 4 workers): **212 / 212 passed** — the feature above; `investor_kyc_send_workflow`, `investor_kyc_fixes`, `investor_kyc_journey{,_ui,_end_to_end,_rollout}`; `kyc_doc_first_wizard`, `kyc_doc_first_filtering`, `kyc_doc_extractor_agent`, `kyc_doc_extractor_indicators` (both); the three `ai/support_agents/kyc_doc_extractor_*` features; `core/custom_fields`; `security/shared_link_revocation`; `kyc.feature:85`.

### 14.5 Bugs found while testing, and their fixes

| Symptom | Root cause | Fix |
|---|---|---|
| 500 right after **Submit KYC** | The job's method-level `ensure` (extract's redirect bookkeeping) also ran for verify runs, with a `nil` URL | `perform` dispatches to `perform_extract` / `perform_verify`; the `ensure` lives in extract only |
| The KYC form and page stopped rendering | `next [] if copy.valid?` inside `@form_errors ||= begin … end` — `next` outside a block is a syntax error, and RuboCop does not catch it | `if copy.valid? … else … end`; every changed file now also goes through `ruby -c` |
| Verify runs listed a document's validity twice; an old mismatch stayed after the value was fixed | Verify appended to the extract results instead of replacing them, and did not reset the cross-verify status | `documents_with_field_results` merges per document; `XV_STATUSES` are reset before each compare |
| The issue read "Pan does not match CML" | `human_attribute_name` on an all-capitals column | `KycVerificationGate#attribute_label` keeps the column's spelling |
| Submit on a form with no rules opened no popup | No run id → nothing for the page to auto-open | `record_unchecked_submit` |
| XV-1: a blurry second document stayed a **Mismatch** until it was re-uploaded (found in review, 2026-12-12) | `cross_verify_readings` cached any answer per file, including "" / "Not visible"; the next Save compared the saved PAN with that and called it a mismatch | Unusable answers (`usable_value?`) are not cached, and count as *could not check* (E8), not a mismatch — Check again reads the file anew. `kyc_send_to_fund.feature` (XV-1) |

Not covered by a scenario yet: E14 (two submits in quick succession), E15 (magic link after 2 hours), R1 (journey not
moved back by a check), R5 (an old custom field does not block a staff send), R7 (a bill that expires after the check).

---

## 15. D-K — complete before Submitted or Verified (decided 2026-12-12)

### 15.1 The rule

- **A KYC cannot become Submitted or Verified while a required detail is missing** — whoever presses the button, and
  whichever way the status changes.
- **"Missing"** means blank, never "badly formatted": an old value that breaks a later format rule does not block (R5).
  - the KYC's required columns (`validates ... presence: true` — Address, Investing Entity, Birth date, PAN, bank details);
  - the required custom fields shown on its form (a conditional field only when its condition is met);
  - the required documents (File custom fields) not uploaded.
- **Not blocked:** saving a draft (staff fill a KYC in over time), UnVerify, Re-open, and KYCs already Submitted or
  Verified before the rule — it applies from their next status change.
- **Why:** a Verified KYC is used as-is — evergreen dealing (`verified: true`), payouts (bank details), commitment
  agreements and statements (PAN, address), CKYC registration. Before this rule, staff could Verify a KYC with the bank
  name blank, and the gap surfaced later as a broken payout file or an empty field in a signed document.

```mermaid
flowchart LR
    subgraph Paths["Every way a KYC reaches Submitted / Verified"]
        P1["Mark as Submitted<br/>(send_to_fund)"]
        P2["Form Submit / H9 tick<br/>(update, create)"]
        P3["Verify button<br/>(toggle_verified)"]
        P4["Bulk Verify<br/>(InvestorKycsBulkActionJob)"]
        P5["Import Verified = Yes<br/>(ImportInvestorKyc)"]
        P6["JSON API verified"]
    end
    Paths --> OP["InvestorKycAction#save<br/>entering_submitted_or_verified?"]
    OP -->|"missing_required_details empty"| OK["Saved: Submitted / Verified"]
    OP -->|"details missing"| NO["Refused:<br/>Complete the form first — N required details are missing: …"]
```

### 15.2 Where it is enforced

| Layer | What | Code |
|---|---|---|
| Model | `InvestorKyc#missing_required_details` — the list, read on the record in memory (a save's own changes count) | `investor_kycs/models/investor_kyc.rb` |
| Operation | `InvestorKycAction#save` refuses a save without full validation that moves the status forward (to Verified, or to Submitted from a not-yet-sent status); `handle_errors` reports exactly that list | `investor_kycs/services/investor_kyc_action.rb` |
| Page | Mark as Submitted and Verify greyed out with the list as the tooltip | `KycVerificationGate#sendable?`, `investor_kycs/show.html.erb` |
| Bulk | The incomplete KYC stays as it was and is listed in the errors e-mail | `investor_kycs_bulk_action_job.rb` |
| Import | Verified = Yes on an incomplete KYC: saved, not verified, row warning. Update Only on a Verified KYC: may not blank a detail it had | `import_investor_kyc.rb` |

- One check in the operation, not one per button: all six paths save through it, so none can be missed.
- Investors keep full validation (format errors too) on Send To Fund; staff are checked for missing details only.

### 15.3 Worked examples (one running KYC: Investor 2, 9 details missing)

| ID | Case | Before | After |
|---|---|---|---|
| DK-1 | Staff press Mark as Submitted | Submitted with 9 blanks | Greyed out: "Complete the form first — 9 required details are missing"; a forced post is refused |
| DK-2 | Staff press Verify | Verified with 9 blanks | Greyed out with the list; a forced PUT is refused and the KYC page shows the list; after filling them in, Verify works |
| DK-3 | Bulk Verify of a complete and an incomplete KYC | Both Verified | Complete one Verified; incomplete one stays Submitted, listed: "Not verified — Complete the form first — …" |
| DK-4 | Import a new KYC, Verified = Yes, bank cells blank | Verified with no bank details | Saved as Not sent; row "Success with warnings": "Not verified — required details missing: Bank name, …" |
| DK-5 | UnVerify a KYC verified before the rule, details missing | UnVerified | UnVerified (never blocked) |
| DK-6 | Update Only row on a Verified KYC with the Bank Name cell blank | Bank name blanked, KYC stays Verified | Row fails: "…'s KYC is Verified - this row would leave Bank name blank"; a row blanking only a non-required cell imports |

- **DK-4, why not "import as Submitted":** Submitted is blocked by the same rule, so the row keeps the KYC's current
  status (Not sent for a new one). Nothing in the row is lost; staff verify the KYC once the gaps are filled.
- **DK-4, consequence:** a form with a required document (File field) makes every new imported KYC "Not verified" until
  that document is uploaded — the import carries no documents.
- **DK-6, why only "newly blanked":** a KYC verified before the rule may already lack a detail; an Update Only row that
  leaves that detail blank (and blanks nothing else) still imports, so such KYCs can be corrected row by row.
- **Submitted, then edited:** staff may still edit a Submitted (not Verified) KYC and blank a field; Verify then refuses
  until it is filled. "Submitted" means "was complete when it was submitted".

Tests: `features/kyc/kyc_complete_before_submit.feature` (DK-1..DK-6).
