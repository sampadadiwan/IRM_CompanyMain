# Stop "stale object" failures on commitments — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion documents:** [Design](design.md) · [Report (root-cause analysis)](report.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

Since May 2026 a capital commitment refuses to be saved if anyone else changed it a moment earlier,
even when the only "change" was the system noting that one of its documents was updated. Two things
that routinely happen together on the same commitment now make one of them fail with
"Attempted to touch a stale object: CapitalCommitment":

- **Document generation (production, 4 Nov 2026).** A user clicked "Generate PPM" on a commitment
  twice, 14 seconds apart. The first run produced the PPM; the second failed and sent the
  "completed with 1 errors" email.
- **Cancel eSignatures (staging, 4 Nov 2026).** The user clicked "Cancel eSignatures". Zoho recalled the
  request and immediately told CapHive about it; CapHive's handling of that notice and the user's own
  click updated the commitment within 100 ms of each other. The user got an error page although the
  cancellation had in fact gone through.
- **Investor statement (production, 4 Dec 2026).** A user generated the "ILPA NAV" investor statement
  for Indium VI (Mauritius) Holdings Limited at the Investing Entity level, from its commitment. The
  commitment was updated by something else just before the statement was saved to it, and the user
  got the "completed with 1 errors" email instead of the statement.

The protection was added for one purpose — stopping two unit transfers on the same folio from
running at once — and that purpose is already met by a different, stronger mechanism. Today it only
causes failures.

## What Changes

- Saving or updating a capital commitment no longer fails because something else updated the same
  commitment in the meantime.
- Generating documents for a commitment (Commitment agreement, PPM, ILPA, restated agreements, etc.)
  no longer fails with "Attempted to touch a stale object", whether the same document is generated twice,
  or the commitment is changed by someone else (an upload, an eSign update, a ratio calculation) while generation runs.
- "Cancel eSignatures" no longer shows an error when Zoho's own recall notice arrives at the same moment.
- Two fund-unit transfers on the same folio are still processed one after the other, as today. The
  message "Another transfer is in progress for this commitment. Please try again." is removed. It never
  appeared for two transfers: the second one already waited for the first to finish and then went
  ahead, as it still does ([Report — Root Cause](report.md#root-cause)).
- No screen, button, permission, email or report changes.

### Flow Diagram

Generating a document twice for the same commitment:

**Before**: the second run fails and emails an error.

```mermaid
flowchart LR
    A["Click Generate (1st)"] --> B["1st run saves the PPM"]
    A2["Click Generate (2nd)"] --> C["2nd run replaces the old PPM"]
    B --> C
    C --> D{"Commitment changed since the 2nd run started?"}
    D -- "yes (1st run saved)" --> E["2nd run fails: stale object"]
    E --> F["Error email to the user"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class E,F bad
```

**After**: both runs finish; the newest PPM is kept.

```mermaid
flowchart LR
    A["Click Generate (1st)"] --> B["1st run saves the PPM"]
    A2["Click Generate (2nd)"] --> C["2nd run replaces it with its own PPM"]
    B --> C
    C --> G["Success notification"]
    classDef good fill:#d4edda,stroke:#2e7d32,color:#000
    class C,G good
```

Cancelling eSignatures on a commitment document:

**Before**: the user's click and Zoho's recall notice collide.

```mermaid
flowchart LR
    A["Click Cancel eSignatures"] --> B["Zoho recalls the request"]
    B --> C["User's click marks signatures cancelled"]
    B --> D["Zoho's recall notice marks document cancelled"]
    C --> E{"Notice saved first?"}
    D --> E
    E -- "yes" --> F["User's update rolled back, error page"]
    E -- "no" --> G["Document's eSignature(s) was cancelled"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class F bad
```

**After**: whichever lands first, both succeed.

```mermaid
flowchart LR
    A["Click Cancel eSignatures"] --> B["Zoho recalls the request"]
    B --> C["User's click marks signatures cancelled"]
    B --> D["Zoho's recall notice marks document cancelled"]
    C --> G["Document's eSignature(s) was cancelled"]
    D --> G
    classDef good fill:#d4edda,stroke:#2e7d32,color:#000
    class G good
```

Transferring fund units on one folio twice at the same time:

**Before and after are the same for the user**: the second transfer waits for the first, then runs
against the updated units.

```mermaid
flowchart LR
    A["Transfer 1 starts"] --> B["Folio held for transfer 1"]
    A2["Transfer 2 starts"] --> W["Waits for the folio"]
    B --> C["Transfer 1 completes"] --> W
    W --> D["Transfer 2 runs on updated units"]
```

---

## Workflow Journey

This change has no setup. The journey below is the everyday work where the failure shows up today,
and what the user sees once the change is live.

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | Fund operations (company admin) at a fund manager | Generates commitment documents, sends and cancels eSignatures, transfers units |
| Arjun | A colleague of Meera's, same access | Works on the same commitment at the same time |
| Zoho Sign | eSignature provider | Tells CapHive when a request is signed, declined or recalled |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Fund with commitments, investor KYC verified, commitment template uploaded"]
    end
    subgraph PB["Part B — every time (document generation)"]
        B1["B1 Meera opens the commitment"] --> B2["B2 Actions › Generate PPM › Proceed"]
        B2 --> B3{"B3 Clicked again, or Arjun uploads/edits the commitment meanwhile?"}
        B3 -- "either way" --> B4["B4 PPM generated, success notification"]
    end
    subgraph PC["Part C — every time (eSignatures)"]
        C1["C1 Meera sends the PPM for eSignature"] --> C2["C2 Signatures tab › Cancel eSignatures"]
        C2 --> C3["C3 Zoho recalls and notifies CapHive"]
        C3 --> C4["C4 Document's eSignature(s) was cancelled"]
    end
    subgraph PD["Part D — occasionally (unit transfer)"]
        D1["D1 Meera and Arjun each transfer units from the same folio"] --> D2["D2 Second transfer waits, then runs"]
        D2 --> D3["D3 Units transferred successfully (both)"]
    end
    P0 --> B1
    B4 --> C1
    P0 --> D1
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef occ fill:#e3f2fd,stroke:#1565c0,color:#000
    class B1,B2,B3,B4,C1,C2,C3,C4 every
    class D1,D2,D3 occ
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| A fund with at least one commitment | Documents and transfers are per commitment | Funds › Commitments |
| Verified investor KYC on the commitment | Document generation refuses unverified KYC | Investor KYC journey |
| A commitment template (e.g. "PPM") | What gets generated | Fund › Documents (Commitment Template) |
| Zoho Sign connected | For the eSignature steps | Entity settings › eSign provider |

### Part B — every time (document generation)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Funds › Commitments › folio AFF I/D2/21 | Opens the commitment | — | Commitment page |
| B2 | Meera | Actions › Generate PPM › Proceed | Starts generation | Queues the generation | "Documentation generation started" |
| B3 | Meera (again) or Arjun | Same button, or Documents tab › Upload | Clicks Generate again, or uploads a document to the commitment | Queues a second generation, or saves the upload | — |
| B4 | System | — | — | Each run replaces the previous unsigned PPM with its own | "Generated PPM for Axis Bank Limited - AFF I/D2/21" and "1 document generated successfully" for each run; no error email |

### Part C — every time (eSignatures)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Meera | Document › Send for eSignature | Sends the PPM | Zoho request created | eSign status "Requested" |
| C2 | Meera | Document › Signatures tab › Cancel eSignatures | Cancels | Refreshes status from Zoho, then asks Zoho to recall | — |
| C3 | Zoho Sign | — | Sends "recalled" notice | CapHive marks the document cancelled from the notice, at the same time as Meera's click does | — |
| C4 | System | — | — | Both updates are saved | "Document's eSignature(s) was cancelled"; signers show "cancelled" |

### Part D — occasionally (unit transfer)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| D1 | Meera, Arjun | Commitment › Transfer Fund Units | Both submit a transfer from the same folio within seconds | The folio is held for the first transfer | — |
| D2 | System | — | — | The second transfer waits until the first finishes, then reads the updated units | — |
| D3 | System | — | — | Each transfer is checked against the units left | "Units transferred successfully", or the usual validation error if too few units remain |

### What you see

The generation notifications, after the change, for the double click on 4 Nov:

```
+-------------------------------------------------------------+
| (i) Documentation generation started                         |
| (i) Documentation generation started                         |
| (v) 1: Generated PPM for Axis Bank Limited - AFF I/D2/21     |
| (v) CapitalCommitmentDocGenerator 1 document generated       |
|     successfully.                                            |
| (v) 1: Generated PPM for Axis Bank Limited - AFF I/D2/21     |
| (v) CapitalCommitmentDocGenerator 1 document generated       |
|     successfully.                                            |
+-------------------------------------------------------------+
Commitment > Documents: one "PPM - Axis Bank Limited - AFF I/D2/21"
(the second run's copy; the first run's copy was replaced, as any regeneration does)
```

Today the last two lines are instead:

```
+-------------------------------------------------------------+
| (x) Error generating PPM for Axis Bank Limited - AFF I/D2/21 |
|     Attempted to touch a stale object: CapitalCommitment.    |
| (x) CapitalCommitmentDocGenerator Document generation        |
|     completed with 1 errors. Error email sent with details.  |
+-------------------------------------------------------------+
```

### What goes wrong

- **Today:** the second generation fails and Meera gets the error email. The first run's PPM is still
  there and usable (on 4 Nov it was sent for eSignature an hour later), but Meera cannot tell that from
  the email and usually regenerates or raises a support ticket.
- **After the change**, the double click still runs generation twice (wasted work, two sets of
  notifications), but both succeed. Stopping the second click is a separate change (see
  [What This Feature Does NOT Cover](#what-this-feature-does-not-cover)).
- **Transfer that genuinely has too few units:** unchanged — the second transfer sees the units left
  after the first and shows the existing "not enough units" validation message.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | None — the change applies automatically on release | — | Once |

---

## User Stories

### US-1: Document generation is not broken by other activity on the commitment

**As** Meera,
**I want** document generation for a commitment to succeed even if the commitment is updated while it runs,
**So that** I don't get error emails for documents that should have been generated.

**Acceptance criteria:**
- Generating the same template twice for the same commitment, the second starting before the first
  finishes, produces two success notifications and no error email.
- After both runs, the commitment has exactly one unsigned document with that template's name.
- Uploading a document to, or editing, the commitment while generation runs does not make generation fail.
- Fund-wide generation (all commitments) does not fail for a commitment that was updated after the run started.

### US-2: Cancelling eSignatures always reports the real outcome

**As** Meera,
**I want** "Cancel eSignatures" to show success when Zoho has recalled the request,
**So that** I'm not told it failed when it didn't.

**Acceptance criteria:**
- When Zoho's recall notice is processed between Meera's click and the end of her request, she sees
  "Document's eSignature(s) was cancelled", and the document and its signers show "cancelled".
- No error email is sent for this case.

### US-3: Unit transfers on one folio stay one-at-a-time

**As** Meera,
**I want** two transfers from the same folio to never both use the same units,
**So that** a folio can never go negative.

**Acceptance criteria:**
- Two transfers from the same folio submitted at the same time are applied one after the other; the
  second is validated against the units left after the first.
- The message "Another transfer is in progress for this commitment. Please try again." no longer appears.

---

## UI Behavior

No screen changes. The only visible differences are messages that stop appearing:

| Where | Message that no longer appears |
|---|---|
| Generation notifications and error email | "Error generating <template> for <commitment> Attempted to touch a stale object: CapitalCommitment." |
| Cancel eSignatures (and other actions on commitment documents) | Error page / 409 Conflict |
| Transfer Fund Units | "Another transfer is in progress for this commitment. Please try again." |

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Stopping a second "Generate" click while the same document is already being generated for the commitment | Separate follow-up change |
| Removing the now-unused version column from the commitments table | Later clean-up; not needed for the fix |
| Detecting that two people edited the same commitment form at once ("someone else changed this, reload") | Not provided today either; out of scope |
| The same kind of failure on other records (funds, KYCs, remittances) | Not affected — only commitments have this protection |

---

## Validation Rules

No validation rules change.

| Field | Rule | Default |
|---|---|---|
| Transfer quantity | Still checked against the units left on the folio at the moment the transfer runs | Unchanged |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Same template generated twice at once for one commitment | Two success notifications; one document remains (the later one) |
| Commitment edited / document uploaded during generation | Generation succeeds |
| Fund-wide generation runs while investors upload or sign documents | No "stale object" errors for those commitments |
| Cancel eSignatures while Zoho's recall notice is processed | "Document's eSignature(s) was cancelled" |
| Zoho signed/declined/recalled notice arrives while the user acts on the same document | Both are saved; no error |
| Two transfers on one folio at once | The second waits, then succeeds or shows the usual "not enough units" error |
| Two users save the same commitment form within milliseconds | The later save wins for the fields it changed (same as before May 2026) |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Fix each failing screen/job separately, or remove the cause? | Remove the cause. Each separate fix leaves the other places that can hit it (document uploads, eSign notices, fund ratios, other generators). |
| 2 | Is anything else relying on the protection? | No. Investment totals on the commitment (called, collected, distributed, units) are maintained by a mechanism that bypasses it; forms and the API never used it; the transfer has its own stronger hold. See [design.md](design.md). |
| 3 | Keep the transfer's "Another transfer is in progress" message? | Remove it. Concurrent transfers already wait for each other; the message can only appear for unrelated activity, where it is wrong. |
| 4 | Remove the version column from the database now? | No. Switch it off only; the column can be dropped later. This keeps the release reversible. |
| 5 | Also stop double-clicks on Generate? | Not here — a separate change. |

---

## Capabilities

### New Capabilities

- `funds/capital-commitment-concurrent-updates`: how a capital commitment behaves when several
  people or background processes update it at the same time — document generation, eSignature
  actions and notices, and fund-unit transfers.

### Modified Capabilities

None.

---

## Impact

### Who was affected and how often

Production logs go back to 1 Jul 2026. Every failure in them came from document generation; the
eSignature case has so far been seen on staging only, but production has the same Zoho path.

| Where | Firm / fund (template) | Failures | Effect on the user |
|---|---|---|---|
| Production | Fireside Ventures Investment Fund IV (Individual / Non-individual Restated Agreement) | 3 commitments | Error email; document not generated for those investors until rerun |
| Production | True North Fund V and VI (ILPA) | 2 | Same |
| Production | ILPA for HDFC Bank Ltd | 2 runs | Same |
| Production | Advantedge AFF I (PPM) | 2 folios (incl. 4 Nov double click) | Error email; on 4 Nov the first run's PPM was fine and was used |
| Production | CapHive test investor (Commitment agreement) | 2 runs | Internal test fund |
| Production | Fund #319 (ILPA NAV investor statement, Indium VI (Mauritius) Holdings Limited, 4 Dec) | 1 | Error email; statement not attached to the commitment until rerun |
| Staging | Ace Fund (Cancel eSignatures) | 1 | Error page although the cancellation succeeded |

Roughly 12 failed generations across at least 4 client firms in five months (1 Jul – 4 Dec 2026). Each one sends an error email,
usually leads to a manual rerun or a support query, and makes the generation look unreliable to the
client.

### Every flow that can hit this today

Anything that records "this commitment changed" on a commitment someone else has just changed:

- **Document generation** for commitments and investor KYCs — every generated template (Commitment
  agreement, PPM, ILPA, restated agreements, investor statements); most at risk in fund-wide runs,
  which can last minutes.
- **eSignature actions** on commitment documents — cancel, status refresh, Zoho's signed / declined /
  recalled notices.
- **Uploading, approving or deleting** a document on a commitment.
- **Fund ratio calculation** for a single commitment (it marks the commitment updated at the end of a long calculation).
- **Fund-unit transfers**, where unrelated activity on the folio can currently show the misleading
  "Another transfer is in progress" message.

### What changes for the business

- These failures stop on all of the flows above.
- **What we give up:** if two people save different values into the *same field* of the same
  commitment within the same fraction of a second, the later value wins rather than the second save
  failing. This was the behaviour before May 2026; commitment forms have never warned about
  simultaneous edits, and investment totals are not affected.
- No data migration, no change to permissions, notifications, emails, reports or billing.
- Systems touched: the capital commitment record, the "Transfer Fund Units" screen, and the shared
  document generation step. No changes to Zoho integration, screens or exports.
- Documentation: the Fund Unit Transfers user guide loses its "Another transfer is in progress"
  sentence and instead says a second transfer waits for the first.

---

## Benefits

1. No more false "completed with errors" emails when a document is generated while something else is
   happening on the commitment.
2. Fund-wide generation runs finish for every commitment, instead of failing for whichever folios
   happened to be touched during the run.
3. "Cancel eSignatures" reports the real outcome.
4. Fewer support tickets and manual reruns for operations teams.

---

## FAQ

| Question | Answer |
|---|---|
| Do users need to do anything? | No. It applies on release. |
| What about documents that failed before? | Nothing is lost. Rerun the generation for those commitments; it will now succeed. |
| Could a folio now be over-transferred? | No. Transfers on the same folio still run one at a time and each checks the units left. |
| Do commitment totals (called, collected, units) change? | No. They are maintained separately and were never covered by this protection. |
| What if two people edit the same commitment form together? | Same as before May 2026: the later save wins for the fields it changes. There was no warning for this before either. |
| Does double-clicking Generate still create work? | Yes — two runs still happen, both succeed. Blocking the second click is a follow-up. |
| Is this reversible? | Yes. Nothing in the database is removed. |
| Does this change Zoho or DocuSign behaviour? | No. |

---

## Design Principle for the Next Phase

- The fix is to switch the protection off on the commitment, not to add retries or reloads
  around each place that fails. The design must not add new locking or retry machinery.
- Remove the workarounds that only existed because of the protection (the transfer's "in progress"
  message, a reload in document generation, test-step reloads) so nothing suggests it is still in force.
- Tests must reproduce the two observed incidents deterministically (no timing-dependent tests).
