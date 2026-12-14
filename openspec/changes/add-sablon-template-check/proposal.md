# Template Check — catch broken merge fields in Word templates — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- **A small typing mistake in a Word template silently produces wrong documents.** On 2026-12-08 the
  staging template *FATCA check* printed the "Controlling Person 3" page for Delta LLP, who has only
  2 UBOs. The cause was a single `=` typed at the start of four "show this page only if…" fields —
  the app accepted the template, generated the PDF and reported success.
- **Nothing tells anyone.** Today a template is accepted on upload whatever its fields look like,
  generation reports "Generated", and the mistake is found only when somebody reads the PDF —
  possibly after it was e-signed or emailed to the investor.
- **It is not one template.** A read-only scan of all 295 Word templates on staging found
  **24 templates (8%)** with at least one field the merge engine ignores or misreads:

  | What was wrong | Templates | Example |
  |---|---|---|
  | Field the engine cannot read (space, quotes, missing format switch) | 13 | `"=collected amount"`, `Qty_in_words` |
  | Field with no `=` and no keyword — prints as-is | 5 | `investor_kyc.PAN` |
  | Misspelt keyword — prints as-is | 1 | `…:elseif` (the engine only knows `:elsif`) |
  | `=` on a condition — the condition never works | 1 | the FATCA copy on another fund |
  | Two conditions on one line — the second is lost | 1 | the FATCA template (now fixed) |

- **Why now:** ops spent an afternoon tracing the FATCA case by hand through the merge engine's
  source. The rules are mechanical, so the app can check them — and the Support Assistant, which
  already explains "why" questions to GP teams, has no way to look inside a template at all.

```mermaid
flowchart LR
    U["GP uploads template<br/>with a typo in a field"] --> A["Accepted ✓"]
    A --> G["Documents generated ✓"]
    G --> P["PDF has an extra page<br/>or «placeholder» text"]
    P --> I["Investor receives it"]
    I --> F["Someone notices…<br/>ops traces it by hand"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class P,I,F bad
```

---

## What Changes

- **One Template Check**, run by the app, that reads every merge field in a Word template and
  lists every one the merge engine would ignore, misread or choke on — each with *where* it is
  (the text around it) and *what to change* in Word.
- **On upload / replace of a template:** the check runs; if it finds a problem, the template is
  **not saved** and the form lists the problems. **BREAKING** for uploaders: a template that saves
  today can be refused tomorrow (only on a new upload or file replacement — see Resolved Decision 2).
- **On the template's page:** a new **Template check** card shows the stored result — "No problems
  found" or the list — so ops can find the 24 already-stored broken templates without re-uploading.
- **On document generation:** the check result is read before merging.
  - Problems that make the engine *fail* anyway (a section with no end) → generation of that template
    stops with the plain-language problem list instead of the engine's cryptic error.
  - Every other problem → generation **continues** (as today) and the run's notification and error
    email add a warning: *"Template 'FATCA check' has 4 problems — open its Template check."*
- **In the AI template fixer ("Fix Me"):** it stops accepting `=` on a condition and stops offering the
  misspelt `:elseIf` keyword (the engine only understands `:elsif`).
- **In the Support Assistant (GP "Need help?" chat):**
  - a new read-only lookup, **check document template**, returns the Template Check for a template —
    and, when given a record (e.g. a commitment), what each condition comes out as for that record
    and which fields don't exist on it;
  - a new **Document templates** guide the assistant loads only when a question is about a template —
    it explains how the merge engine reads fields and how to fix each problem in Word;
  - its answers may now quote the exact field names that lookup returned, so it can say *which*
    field to fix;
  - a new **fix document template** action: when the user asks it to fix a template, it applies the
    automatic fixes (rule-based — the AI never edits the file itself) and **replaces the template's
    file**, keeping the old file as a "(before fix)" copy. Before anything is replaced it shows an
    **overwrite warning** — what will change, what it affects (documents generated from it, documents
    out for e-signature) — and waits for the user to reply "yes, overwrite".

### Key concepts

```mermaid
flowchart TD
    T["Template<br/>(Word file)"] --> MF["Merge field<br/>«…»"]
    MF --> V["Value field<br/>«=investor_name»"]
    MF --> B["Block field<br/>«…:if» / «…:endIf»<br/>«…:each(x)» / «…:endEach»"]
    B --> S["Section<br/>(between start and end)"]
    TC["Template Check"] -->|reads| MF
    TC --> PR["Problem<br/>(where + what to change)"]
    PR --> UP["Upload refused"]
    PR --> CARD["Template check card"]
    PR --> GW["Generation warning"]
    PR --> SA["Support Assistant answer"]
    R["Record check<br/>(one commitment / KYC / fund)"] -->|evaluates| B
```

| Concept | What it means for you | Example |
|---|---|---|
| **Merge field** | A grey «…» placeholder in a Word template that the app fills in | «=capital_commitment.investor_name» |
| **Value field** | A merge field that **prints** a value. Always starts with `=` | «=fund.name» → *Alpha AIF I* |
| **Block field** | A merge field that starts or ends a **section** — never starts with `=` | «investor_kyc.individual?:if» |
| **Section** | Everything between a block's start and end field — shown, hidden or repeated as a whole | the UBO 3 page between «…gteq_3:if» and «…gteq_3:endIf» |
| **Condition** | A section shown only when its test is true (`:if`, optional `:elsif`/`:else`, `:endIf`) | show the UBO 3 page only if the KYC has 3+ UBOs |
| **Loop** | A section repeated once per item (`:each(item)` … `:endEach`) | one table row per remittance |
| **Control line** | The line (Word paragraph or table row) a block field sits on. **The engine deletes the whole line** when it processes the block | "Date: Place: «…:endIf»" — "Date: Place:" vanishes |
| **Template Check** | The app reading every field of a template against the engine's rules | 7 problems in *FATCA check* |
| **Problem** | One finding: which field, where it is, what goes wrong, what to change | "`=` at the start of a condition — delete it" |
| **Record check** | The Template Check plus: what each condition comes out as for one real record | for Delta LLP: "3 or more UBOs" → **No** (2 UBOs) |
| **Template check card** | A card on the template's page with the last check result | "✓ No problems found — checked 08/12/2026" |
| **Document templates guide** | Instructions the Support Assistant reads only for template questions | how to delete an `=` in Word (Alt+F9) |
| **Automatic fix** | A problem the app can correct by itself without guessing — the words of the document never change | delete the `=`; put a field on its own line |
| **Needs a person** | A problem with more than one right answer, so it is only explained | where a section with no end should end |
| **Before-fix copy** | The template's old file, saved as a separate document just before a fix replaces it | "FATCA check (before fix 08/12/2026 14:33)" |
| **Overwrite warning** | The app's own message, shown before a fix replaces a live template, saying what changes and what it affects; the fix waits for "yes, overwrite" | "⚠ This will overwrite the live template 'FATCA check'… 12 documents were generated from it" |

**Automatic fix** (the rule behind the Support Assistant's new action):
- **What:** the app corrects problems 1, 2 (known misspellings), 3, 4 (missing format switch), 5, 9 and
  10 from the [Validation Rules](#validation-rules), then re-checks the file.
- **Why rule-based:** the same input always gives the same output, and it can be tested; the AI only
  decides *when* to call it, never *what* to write.
- **Safety net:** every word and paragraph of the document is compared before and after — any
  difference and nothing is saved.
- **Two steps, so the overwrite is never a surprise:** first a *preview* (nothing saved) that returns
  the overwrite warning, written by the app — not the AI — and shown word for word; then, after the user
  replies "yes, overwrite", the *apply*. The apply only works for a preview made in the same chat, by
  the same user, for the same unchanged file, within 15 minutes.
- **Not covered:** problems 6, 7, 8, `:unless`, and unreadable names like `"=collected amount"` —
  these need a person and are explained instead.
- **Example:** FATCA check → 4 `=` deleted + 2 lines split → re-check: no problems → file
  replaced; old file kept as "FATCA check (before fix 08/12/2026 14:33)".

**The control-line rule** (the least obvious one):
- **What:** when the engine handles a section that spans several lines, it deletes the line holding
  the start field and the line holding the end field — whatever else is on them.
- **Why it matters:** a heading or "Date:" typed on that line disappears from every document; a second
  block field on that line is deleted too, so its section is never handled.
- **Not covered:** a section that starts and ends **on the same line** (e.g. «x:if» Mr «x:endIf») —
  there only the fields are removed and the text stays.
- **Example:** "Date: Place: «gteq_2:endIf» «gteq_3:if»" → the UBO 3 section loses its start, so the
  UBO 3 page always prints (and with the `=` removed, generation crashed outright).

### Flow Diagram

**Uploading a template — before:** any file is accepted.

```mermaid
flowchart LR
    A["Upload template"] --> B["Saved ✓"] --> C["Generate"] --> D["Wrong PDF,<br/>nobody told"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class D bad
```

**Uploading a template — after:** the check runs first; problems are listed with the fix.

```mermaid
flowchart LR
    A["Upload template"] --> K{"Template Check:<br/>problems?"}
    K -- "none" --> B["Saved ✓<br/>card: No problems"]
    K -- "yes" --> R["Not saved —<br/>problems listed with fixes"]
    R --> E["Fix in Word"] --> A
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class K,R,E new
```

**Generating documents — before:** problems are invisible.

```mermaid
flowchart LR
    G["Generate"] --> M["Merge"] --> OK["'Generated' ✓<br/>(wrong pages inside)"]
    M -. "section with no end" .-> X["'Could not find end field<br/>for «…»'"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class OK,X bad
```

**Generating documents — after:** problems are named; only engine-breaking ones stop the run.

```mermaid
flowchart LR
    G["Generate"] --> K{"Stored check:<br/>problems?"}
    K -- "none" --> M["Merge"] --> OK["Generated ✓"]
    K -- "would break the merge" --> S["This template stops:<br/>problems listed"]
    K -- "other problems" --> W["Merge as today +<br/>warning: 'has 4 problems'"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class K,S,W new
```

**Asking the Support Assistant — before:** it cannot see inside a template.

```mermaid
flowchart LR
    Q["'Why did the UBO 3 page print<br/>for Delta LLP?'"] --> A["Assistant reads KYC:<br/>2 UBOs"] --> N["'I can't see the template —<br/>escalating to support'"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class N bad
```

**Asking the Support Assistant — after:** it checks the template for that record, explains, and fixes it
when asked.

```mermaid
flowchart LR
    Q["'Why did the UBO 3 page print<br/>for Delta LLP?'"] --> L["Loads Document<br/>templates guide"]
    L --> C["Checks template<br/>for commitment D1234"]
    C --> A["'The UBO 3 condition starts with =,<br/>so it never applies.' + offer to fix"]
    A --> F["User: 'fix it'"] --> PV["Preview: overwrite warning<br/>(nothing saved)"]
    PV --> Y{"User: 'yes, overwrite'?"}
    Y -- "no" --> K["Nothing changes"]
    Y -- "yes" --> X{"Automatic fix:<br/>words unchanged,<br/>re-check clean?"}
    X -- "yes" --> R["Original replaced;<br/>before-fix copy kept"]
    X -- "no" --> N["Nothing saved;<br/>explains what needs a person"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef warn fill:#fff3cd,stroke:#b8860b,color:#000
    class L,C,A,F,X,R,N,K new
    class PV,Y warn
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | GP fund manager at Golden Angels (uploads templates, runs generation) | Uploads the FATCA template, generates FATCA forms, asks the Support Assistant |
| Priya | CapHive ops | Reviews templates already stored, helps clients fix them |
| Delta LLP | Investor (commitment D1234, KYC with 2 UBOs) | Receives the FATCA form — never sees the check |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Fund with commitments + KYCs<br/>(Delta LLP: 2 UBOs)"]
        Z2["Word template drafted<br/>with merge fields"]
    end
    subgraph PA["Part A — once per template (upload)"]
        A1["A1 Meera uploads 'FATCA check'<br/>as a template"] --> A2{"A2 Template Check:<br/>problems?"}
        A2 -- "yes" --> A3["A3 Form lists 4 problems<br/>with fixes"] --> A4["A4 Meera fixes the fields<br/>in Word"] --> A1
        A2 -- "no" --> A5["A5 Saved; card says<br/>'No problems found'"]
    end
    subgraph PB["Part B — every time (generate)"]
        B1["B1 Meera clicks Generate<br/>on commitment D1234"] --> B2{"B2 Stored check<br/>clean?"}
        B2 -- "yes" --> B3["B3 5-page PDF<br/>(UBO 1 + UBO 2 only)"]
        B2 -- "problems" --> B4["B4 Warning or stop,<br/>naming the template"]
    end
    subgraph PC["Part C — when something looks wrong"]
        C1["C1 Meera asks the Support Assistant<br/>'why did page 4 print?'"] --> C2["C2 Assistant checks the template<br/>for D1234"] --> C3["C3 Answer: which field,<br/>what to change, offer to fix"]
        C3 --> C6["C6 Meera: 'fix it'"] --> C6a["C6a Overwrite warning<br/>(nothing saved yet)"] --> C6b{"C6b Meera:<br/>'yes, overwrite'?"}
        C6b -- "no" --> C6c["C6c No change"]
        C6b -- "yes" --> C7{"C7 Automatic fix<br/>safe + clean?"}
        C7 -- "yes" --> C8["C8 Template replaced,<br/>before-fix copy kept"]
        C7 -- "no / partly" --> C9["C9 What still needs<br/>a person"]
        C4["C4 Priya opens a stored template;<br/>Template check card lists problems"]
    end
    P0 --> A1
    A5 --> B1
    B4 --> C1
    C9 --> A4
    C4 --> A4
    C8 --> B1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef fix fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2,A3,A4,A5 once
    class B1,B2,B3,B4 every
    class C1,C2,C3,C4,C6,C6a,C6b,C6c,C7,C8,C9 fix
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| A Word (.docx) template with merge fields | The thing being checked | Drafted by the GP or CapHive ops |
| A fund with commitments and KYCs | To generate documents and to run a record check | Exists today |
| Support Assistant switched on for the firm (Part C only) | The chat is off by default per firm | CapHive enables it (existing setting) |
| For existing templates: the one-off check run | Fills the Template check card for templates stored before this change | CapHive ops runs it once after release (Part C4) |

### Part A — once per template (upload)

| Step | Who | Where (screen › button) | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Meera | Fund › Documents › **New Document**, *Template* on | Chooses *Fatca Non Individual.docx*, clicks **Save** | Runs the Template Check on the file before saving | — |
| A2 | system | — | — | Finds 4 `=`-on-condition fields, 1 shared control line and 2 lines with text beside a block field | — |
| A3 | system | same form | — | Refuses the save; keeps the other form inputs | Red box: **"This template has 7 problems the merge engine cannot handle"**, one row per problem (see mockup) |
| A4 | Meera | Word | Alt+F9 shows field codes; deletes the `=` in the four fields; puts «gteq_2:if», «gteq_2:endIf» and «gteq_3:if» each on a line of their own | — | — |
| A1′ | Meera | same form | Chooses the fixed file, **Save** | Check runs again: no problems | Document saved |
| A5 | system | Document page | — | Stores the result | **Template check** card: "✓ No problems found · checked 08/12/2026 14:33" |

### Part B — every time (generate)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Commitment D1234 › **Generate** › *FATCA check* | Clicks | Starts generation (unchanged) | "Documentation generation started…" |
| B2 | system | — | — | Reads the template's stored check result | — |
| B3 | system | — | — | Clean → merges; UBO 3 condition is false for 2 UBOs → page removed | "1: Generated FATCA check for Delta LLP" — 5-page PDF |
| B4a | system | — | (template had a non-breaking problem) | Merges as today; adds warning | Toast + error email: *"Template 'FATCA check' has 4 problems that can put wrong content in documents — open its Template check."* |
| B4b | system | — | (template has a section with no end) | Skips this template for every record | Toast + error email: *"'FATCA check' was not generated: the section starting «…gteq_3:if» has no end. Open its Template check."* |

### Part C — when something looks wrong

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Meera | Any page › **Need help?** | Types "Why did the UBO 3 page print in Delta LLP's FATCA check?" | Assistant loads the *Document templates* guide | "Working…" |
| C2 | system | — | — | Looks up the template and commitment D1234 (as Meera — only what she may see); runs the record check | — |
| C3 | system | chat | — | Answers in business words, quoting the exact fields | Answer (mockup below) |
| C4 | Priya | Template document page | Opens a template stored before this change | Card shows the result of the one-off run | "⚠ 2 problems found" + list |
| C5 | Meera / Priya | Document page › **Edit** | Replaces the file with the fixed one | Check runs (Part A) | Saved; card turns green |
| C6 | Meera | **Need help?** chat | Types "Fix the FATCA check template" | Assistant calls *fix document template* in **preview** mode: checks Meera may edit it, works out the fixes on a scratch copy, compares every word, nothing saved | "Working…" |
| C6a | system | chat | — | Returns the app-written overwrite warning (counts of generated / e-sign documents) | The overwrite warning (mockup below) |
| C6b | Meera | chat | Replies "yes, overwrite" — or anything else | — | — |
| C6c | system | chat | (Meera says no, or waits > 15 min) | Nothing saved; an apply after 15 minutes or after the file changed is refused and a new preview is needed | "OK, I've left the template as it is." |
| C7 | system | — | — | Assistant calls *fix document template* in **apply** mode with the preview's reference; app re-checks Meera may edit it and that the file is unchanged since the preview; applies the fixes; compares every word; re-checks | — |
| C8 | system | chat + document page | — | Saves the old file as "FATCA check (before fix 08/12/2026 14:33)"; replaces the template's file; stores the new check result | Answer: "Fixed 7 problems — the template now has none. Old file kept as …" with links; card turns green |
| C9 | system | chat | (some problems need a person) | Saves only if the words are unchanged; lists the rest | "Fixed 3 of 4. One section has no end — tell me where it should end, or add «…:endIf» in Word" |
| C10 | Meera | Commitment D1234 › **Generate** | Regenerates | Part B | 5-page PDF |

### What you see

**A3 — upload refused**

```
┌ New Document ───────────────────────────────────────────────────────────────┐
│ ⚠ This template has 7 problems the merge engine cannot handle.              │
│   Fix them in Word (Alt+F9 shows the field codes) and upload again.          │
│                                                                              │
│  #  Where (text near the field)        Field                       Fix      │
│  1  "…Disclosure on Controlling        =investor_kyc.custom_fields. Delete   │
│      Persons of the Entity 2"          compare_ubo_no_gteq_2:if    the "="  │
│  2  "Date: Place:" (page 4)            =…compare_ubo_no_gteq_2:endIf Delete │
│  3  "Date: Place:" (page 4)            =…compare_ubo_no_gteq_3:if  Delete   │
│  4  "…second country of tax res."      =…compare_ubo_no_gteq_3:endIf Delete │
│  5  "Date: Place:" (page 4)            …gteq_2:endIf and           Put each │
│                                        …gteq_3:if on one line      field on │
│                                                                    its own  │
│                                                                    line     │
│  6  "Disclosure on Controlling        heading on the same line   Put the  │
│      Persons of the Entity 2"          as …gteq_2:if               field on │
│                                                                    its own  │
│  7  "Date: Place:" (page 4)            "Date: Place:" on the line  Move the │
│                                        of …gteq_2:endIf           text     │
│ Name  [FATCA check            ]   File [Fatca Non Individual.docx]  [Save]  │
└──────────────────────────────────────────────────────────────────────────────┘
```

**A5 / C4 — Template check card on the document page**

```
┌ Template check ───────────────────────────────── checked 08/12/2026 14:33 ┐
│ ✓ No problems found. 64 merge fields: 60 values, 2 conditions (4 fields), │
│   0 loops. Conditions: compare_ubo_no_gteq_2, compare_ubo_no_gteq_3.      │
└────────────────────────────────────────────────────────────────────────────┘
```

**C3 — Support Assistant answer** (record check for D1234)

```
Summary
  The UBO 3 page has a condition, but it never applies, so it prints for everyone.

Key figures
  UBOs on Delta LLP's KYC ........................ 2
  "3 or more UBOs" for Delta LLP ................. No  → page should be hidden
  Conditions the merge engine actually applies ... 0 of 2

What to do
  1. Open the template in Word and press Alt+F9 to show field codes.
  2. Delete the "=" at the start of these four fields:
     =investor_kyc.custom_fields.compare_ubo_no_gteq_2:if  (and its :endIf)
     =investor_kyc.custom_fields.compare_ubo_no_gteq_3:if  (and its :endIf)
  3. Put «…gteq_2:if», «…gteq_2:endIf» and «…gteq_3:if» each on a line of their own, with no
     other text (today they share lines with the "Entity 2" heading and "Date: Place:").
  4. Replace the template file, then regenerate Delta LLP's FATCA check.

  I can make all of these changes for you — say "fix it".
```

**C6a — the overwrite warning** (written by the app, shown word for word; nothing saved yet)

```
⚠ This will overwrite the live template "FATCA check" (Fund 1 › Documents).

  What will change   6 changes fixing 7 problems: delete "=" in 4 condition fields; split 2 lines
                     so 3 fields sit on lines of their own.
                     No word of the document changes (1,378 words before and after).
  What it affects    • Every document generated from this template from now on uses the fixed file.
                     • 12 documents already generated from it are NOT changed — regenerate them
                       if they should change.
                     • 2 of those 12 are out for e-signature or signed — they stay as they are.
  Your old file      Kept as "FATCA check (before fix 08/12/2026 14:35)" in the same folder.
                     Generation never uses it.

Reply "yes, overwrite" to go ahead. Anything else leaves the template unchanged.
This offer expires in 15 minutes.
```

**C8 — after Meera replies "yes, overwrite"**

```
Summary
  I fixed the FATCA check template (7 problems). It now has none.

What changed
  • Deleted the "=" at the start of 4 condition fields (UBO 2 and UBO 3 pages)
  • Split the "Entity 2" heading line and the "Date: Place:" line so «…gteq_2:if»,
    «…gteq_2:endIf» and «…gteq_3:if» each sit on a line of their own
  Words in the document: 1,378 before, 1,378 after — unchanged.

Old file
  Kept as [FATCA check (before fix 08/12/2026 14:33)](/documents/14390)

What to do
  Regenerate the FATCA check for the investors who already have one — they were made from the
  old file. Delta LLP's will come out as 5 pages.
```

### What goes wrong

- **Meera replaces the file but forgets fix 3 (the shared line).** Upload is refused again with one
  problem: *"«…gteq_2:endIf» and «…gteq_3:if» share the line 'Date: Place:' — put each on its own
  line."* She splits the line and saves.
- **A stored template has a section with no end** (someone deleted «…:endIf»). Generate → that
  template is skipped for every record, toast names the problem; other templates in the run still
  generate. Fix the template (Part A), generate again.
- **Meera waits 20 minutes, then says "yes, overwrite".** The apply is refused (the preview expired);
  the assistant runs a fresh preview and shows the overwrite warning again.
- **Priya replaced the file between Meera's preview and her "yes".** The apply is refused (the file
  changed); a fresh preview and warning are shown for the new file.
- **Meera says "fix it" but some problems need a person.** The assistant fixes what it can, saves only
  if no word changed, and says e.g. *"Fixed 3 of 4. The section starting «…gteq_3:if» has no end — add
  «…gteq_3:endIf» after the last UBO 3 line in Word."* The template's card shows the 1 remaining problem.
- **Meera asks it to fix a template she may view but not edit.** The fixed access reply; nothing changes.
- **Meera asks about a template she may not open.** The assistant gives its fixed access reply
  (unchanged rule) — it never says what the template contains.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Upload a template; fix any listed problems | Meera | Once per template / file change |
| 2 | Generate documents (unchanged) | Meera | Every time |
| 3 | Read a warning and open the Template check card | Meera | Only when a stored template has problems |
| 4 | Ask the Support Assistant "why…" about a document | Meera | When something looks wrong |
| 4a | Say "fix it", read the overwrite warning, reply "yes, overwrite", then regenerate affected documents | Meera | When the assistant offers a fix |
| 5 | Run the one-off check of stored templates | Priya | Once, after release |

---

## User Stories

### US-1: Refuse a broken template on upload

**As a** GP user uploading a template,
**I want** the app to refuse a template whose fields the merge engine would ignore or misread,
**So that** I fix it before any investor document is generated from it.

**Acceptance criteria:**
- Saving a new template, or replacing a template's file, runs the Template Check.
- Any problem → not saved; the form shows "This template has N problems…" and one row per problem
  with *where* (text near the field), *field* and *fix*.
- No problem → saved; the Template check card shows "No problems found" with the time.
- Editing only the name, folder or other details of a stored template does **not** re-check it and is
  never refused for problems already stored.
- Non-template documents and non-Word templates (e.g. PDF, Excel) are never checked.

### US-2: See problems in templates already stored

**As** CapHive ops or a GP user,
**I want** a Template check card on every Word template's page,
**So that** I can find and fix templates that were uploaded before this check existed.

**Acceptance criteria:**
- The card shows the last stored result: ✓ none, or ⚠ N problems with the same rows as US-1.
- A template never checked shows "Not checked yet" and a **Check now** button that runs the check in
  the background and refreshes the card.
- CapHive ops can run a one-off check of every stored template; it only stores results — it never
  changes a template or blocks anything.

### US-3: Name template problems at generation

**As a** GP user generating documents,
**I want** generation to tell me when the template has problems,
**So that** I don't send a wrong document without knowing.

**Acceptance criteria:**
- A problem that would make the merge fail (a section with no end, sections that cross) → that
  template is skipped for every record in the run, with the plain-language problem in the toast and
  error email; other templates in the same run still generate.
- Any other problem → documents generate as today; the run adds one warning per template (not per
  record): "Template '<name>' has N problems that can put wrong content in documents — open its
  Template check."
- A clean template → no change to today's messages.

### US-4: Ask the Support Assistant why a document looks wrong

**As a** GP user,
**I want** to ask the Support Assistant why a section printed (or didn't) in a generated document,
**So that** I learn which field to fix without contacting support.

**Acceptance criteria:**
- The assistant can check a template the user may open, and optionally one record the user may open
  (a commitment, a KYC or a fund).
- For a record it reports, per condition, what it came out as for that record, and lists fields that
  don't exist on that record.
- Its answer names the exact fields to change and the Word steps; it never shows file paths, code or
  other internal names.
- A template or record the user may not open → the fixed access reply.

### US-6: Let the Support Assistant fix the template

**As a** GP user who may edit a template,
**I want** to ask the Support Assistant to fix the problems it found,
**So that** I don't have to edit merge fields in Word myself.

**Acceptance criteria:**
- Only when the user asks it to fix (the assistant offers; it never fixes unasked).
- **Overwrite warning first:** the first step only previews — nothing is saved — and shows the
  app-written warning naming the template and its folder, the fixes, the word count before/after, how
  many documents were generated from it and how many of those are out for e-signature or signed (they
  are not changed), and the name of the before-fix copy. It ends: Reply "yes, overwrite" to go ahead.
- **Apply needs a matching preview:** same chat, same user, same template, file unchanged since the
  preview, within 15 minutes, used once. Otherwise refused, and a fresh preview + warning is shown.
- Only templates the user may **edit**; otherwise the fixed access reply and no change.
- Applies only the automatic fixes (Validation Rules column "Auto-fix"); every word and paragraph of the
  document must be identical before and after, else nothing is saved.
- Before replacing, saves the old file as a separate, non-template document named
  "<name> (before fix <date time>)" in the same folder, which generation never uses.
- Replaces the template's own file (same document, same name, same settings), and stores the new check
  result on its card.
- The answer lists each change, the remaining problems that need a person, and links the template and
  the before-fix copy.
- Nothing to fix automatically → no copy, no change, says so.
- Every fix is recorded in the template's history (who, when, via the Support Assistant).

### US-5: The AI template fixer stops making the same mistakes

**As** CapHive,
**I want** the "Fix Me" agent to reject `=` on block fields and the unsupported `:elseIf` keyword,
**So that** the fixer can't create the very problems this check reports.

**Acceptance criteria:**
- The fixer refuses to insert `=x:if`, `=x:endIf`, `x:elseIf`; it accepts `x:elsif`.
- Its draft is run through the Template Check; problems are listed in its result.

---

## UI Behavior

### New Document / Edit Document form (template on)

```
┌──────────────────────────────────────────────────────────────────────┐
│ ⚠ This template has 2 problems the merge engine cannot handle.       │
│   Fix them in Word (Alt+F9 shows the field codes) and upload again.  │
│  #  Where                         Field                 Fix           │
│  1  "Name of Investor: …"         investor_kyc.PAN      Add "=" at    │
│                                                         the start     │
│  2  "Amount collected …"          "=collected amount"   Remove the    │
│                                                         space/quotes  │
└──────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Shown in the form's existing error area (same style as other form errors), above the fields.
- All other inputs keep what the user typed; only the file must be chosen again.
- At most 50 rows; beyond that: "…and 31 more problems — fix these first and upload again."

### Template document page — Template check card

```
┌ Template check ──────────────────────────────── checked 08/12/2026 14:33 ┐
│ ⚠ 2 problems found — documents from this template may contain wrong      │
│   or placeholder text.                                                    │
│  #  Where                         Field                  Fix              │
│  1  "Name of Investor: …"         investor_kyc.PAN       Add "=" …        │
│  2  …                                                                     │
│                                                    [ Check now ]          │
└───────────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Only on documents that are templates and Word files.
- **Check now** runs in the background; the card refreshes itself when done (no page reload).
- Each column explains itself with a tooltip (Where = "text just before the field in the document").

### Support Assistant chat

- No new screen. Answers use the existing answer layout (Summary, Key figures, What to do…).
- Field names appear in plain text inside "What to do"; nothing else technical is shown.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Fixing problems that need a person (no end, crossed sections, `:unless`, unreadable names) | Explained by the Support Assistant; fixed by a person in Word |
| Fixing templates from the upload form or the card | Not planned — fixing is through the Support Assistant |
| Restoring a before-fix copy with one click | Download the copy and replace the file via Edit |
| Checking that a value field's name exists, without a record | Record check only (US-4) — the right names depend on the record type |
| Record checks for document types other than commitments, KYCs and funds | Later — each other document type adds its own (see design) |
| PDF / Excel / PowerPoint templates | Not merged by this engine |
| Fixing the 24 stored staging templates | Ops / the GP, using the card |
| Regenerating documents already generated from broken templates | Ops / the GP, per record |

---

## Validation Rules

Each row is one problem the Template Check reports. "Effect" is what happens in a generated document
today.

| # | Problem | Example | Effect today | Fix shown | Stops generation? | Auto-fix? |
|---|---|---|---|---|---|---|
| 1 | `=` at the start of a block field | `=x.ubo_gteq_3:if` | Section always shows | Delete the "=" | No (warn) | Yes |
| 2 | Misspelt or unknown keyword | `x:elseif`, `x:unless`, `x:endif` | Field prints as text; section wrong | Use `:if` / `:elsif` / `:else` / `:endIf` / `:each(x)` / `:endEach` | No (warn) | Known misspellings only (`:elseif`/`:elseIf` → `:elsif`, `:endif`/`:EndIf` → `:endIf`, `:endeach` → `:endEach`); not `:unless` |
| 3 | No `=` and no keyword | `investor_kyc.PAN` | Field prints as text | Add "=" at the start | No (warn) | Yes |
| 4 | Field the engine can't read | `"=collected amount"`, field without `\* MERGEFORMAT` | Placeholder prints | Remove spaces/quotes; re-insert as a MergeField | No (warn) | Missing switch only; not spaces/quotes |
| 5 | «…» typed as plain text, not a field | literal `«=fund.name»` | Prints as text | Insert a real MergeField | No (warn) | Yes |
| 6 | Start with no end | `x:if` with no `x:endIf` | Generation fails | Add the end field | **Yes** | No |
| 7 | End with no start | stray `x:endIf` | Field prints as text | Delete it or add the start | No (warn) | No |
| 8 | Sections that cross / end name differs from start | `a:if … b:if … a:endIf … b:endIf` | Generation fails or wrong pairing | Close the inner section first; make names match | **Yes** | No |
| 9 | Two block fields of different sections on one control line | `«a:endIf» «b:if»` on one line | Second section is lost (page always prints) or generation fails | Put each on its own line | **Yes** | Yes |
| 10 | Text on a control line of a multi-line section | "Date: Place: «a:endIf»" | That text never prints | Move the text to its own line | No (warn) | Yes |

Record check only (Support Assistant):

| # | Finding | Example | Meaning |
|---|---|---|---|
| R1 | Field doesn't exist on this record | `investor_kyc.custom_fields.ubo_nmbr` | Prints blank / condition false |
| R2 | Condition value for this record | "3 or more UBOs → No" | Section hidden for this record |
| R3 | Loop list isn't a list | `fund.name:each(x)` | Generation fails |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Upload a clean template | Saved; card "✓ No problems found" |
| Upload a template with problems | Not saved; problem list in the form |
| Replace a clean template's file with a broken one | Not saved; the stored file stays |
| Rename a stored broken template | Saved (no re-check); card still shows its problems |
| Generate from a template with a warn-only problem | Documents generated; one warning per template |
| Generate from a template with a stop problem | That template skipped for all records; problem named; others generate |
| Generate from a template never checked | Check runs once first, result stored, then as above |
| Assistant asked about a template the user can open | Problems + fixes, in business words with the field names |
| Assistant asked with a record | Adds each condition's value and missing fields for that record |
| Assistant asked about a template/record the user can't open | Fixed access reply |
| User says "fix it" on a template they may edit | Overwrite warning; nothing saved yet |
| User replies "yes, overwrite" within 15 minutes, all problems auto-fixable | Template file replaced; before-fix copy; "no problems" |
| User replies anything else | "OK, I've left the template as it is." — no change |
| User replies "yes, overwrite" after 15 minutes, or after the file changed | Not applied; a fresh overwrite warning |
| User says "fix it", some problems need a person | Auto-fixable ones fixed and saved; the rest explained |
| User says "fix it", nothing auto-fixable | No change, no copy; explains what to do in Word |
| User says "fix it" on a template they may only view | Fixed access reply; no change |
| A fix would change any word of the document | Nothing saved; "I couldn't fix this safely — please fix it in Word: …" |
| Assistant has not been asked to fix | It may offer, but never fixes |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Lint on upload, or only the Support Assistant? | **Both, sharing one check.** The upload check prevents; the assistant explains when something already went wrong |
| 2 | Re-check stored templates on every edit? | **No** — only on a new file. Renaming a stored template must never fail because of problems it already had |
| 3 | Should generation stop on every problem? | **No — only on problems that break the merge anyway (6, 8, 9).** 8% of staging templates have a warn-only problem; stopping them would halt live runs (call notices) that produce a usable document today. They warn instead, once per template per run |
| 4 | Check every value field's name exists? | **Only in a record check.** Field names depend on the record type and custom fields; a static guess would refuse good templates |
| 5 | Record check for which document types? | **Commitment, KYC and fund documents** first (the generators that already build their merge data in one place) |
| 6 | Does the Support Assistant fix templates? | **Yes, when the user asks** (decided 2026-12-08). This is the one exception to its explain-only rule. It replaces the template's file directly (no button) but **only after an app-written overwrite warning and the user's "yes, overwrite"** in the chat (added 2026-12-08), and always keeps the old file as a before-fix copy |
| 6d | Who writes the overwrite warning? | **The app**, from the real counts — the AI must show it word for word; the apply step works only with a matching, unexpired preview, so the warning cannot be skipped |
| 6a | What can it change? | **Only the rule-based automatic fixes**; the AI never writes into the file. Every word must be unchanged or nothing is saved |
| 6b | Who may have it fix? | **Only users who may edit that template**, checked by the app at the moment of the fix, not by the AI |
| 6c | Offered to the firm's external AI clients (MCP)? | **No** — the fix is a chat-only action, so no outside tool can change a template. The read-only check *is* offered over MCP |
| 7 | Where does the assistant's template know-how live? | **In a guide it loads on demand**, not its main instructions, so other questions don't pay for it |
| 8 | May the assistant quote field names? | **Yes, only names the template check returned in that answer** — everything else technical is still removed |
| 9 | Where is the result shown for stored templates? | **A card on the template's page**, filled by a one-off background run, never computed on page load |

---

## Capabilities

### New Capabilities

- `documents/template-field-check`: the Template Check rules, the upload refusal, the Template check
  card, the generation warning/stop, the one-off check of stored templates, and the AI fixer's use of
  the same rules.
- `ai/support-assistant-template-help`: the Support Assistant's *check document template* lookup
  (with optional record check), its *fix document template* action (automatic fixes, direct replace,
  before-fix copy), its on-demand *Document templates* guide, and quoting checked field names in
  answers.

### Modified Capabilities

<!-- None in openspec/specs: the Support Assistant's own spec is still in the open change
     add-support-assistant (not archived), so its additions are a new capability here. -->

---

## Impact

- **Template upload and edit** (Documents › New / Edit) — new refusal for templates with problems.
- **Every document page that is a Word template** — new Template check card.
- **Document generation** (commitments, call notices, distributions, KYCs, funds, reports…) — reads the
  stored check; may skip a broken template; adds a warning.
- **"Fix Me" template fixer** — stricter rules for fields it inserts.
- **Support Assistant chat and the AI-client (MCP) tool list** — one new lookup, one new fix action
  (chat only), one new guide; the lookup is also available to the firm's external AI clients.
- **Template documents** — a fix replaces the file and adds a "(before fix …)" document in the same
  folder.
- **Ops** — a one-off background check of stored templates after release.
- No change to investor-facing screens, emails, pricing or permissions.

---

## Benefits

1. A broken template is caught at upload, with the exact field and fix — not by an investor.
2. Ops can see every stored template that needs fixing, in one card per template.
3. Generation stops being silently wrong: a warning names the template, and merges that would crash
   say why in plain words.
4. GP teams can self-serve "why did this page print?" through the Support Assistant.
5. The AI fixer can no longer introduce the same mistakes.

---

## FAQ

| Question | Answer |
|---|---|
| Who sees the upload refusal? | Anyone who uploads or replaces a template file — the same people as today |
| Will my existing templates stop working? | No. Stored templates keep generating; they only warn. Only a template with a section that has no end (which already fails today) stops — now with a clear message |
| Why was my template refused when it worked yesterday? | It was saved before the check existed. The card on its page lists the same problems; fix them and replace the file |
| Does the check slow down upload or generation? | Upload: about a second for a large template. Generation: it reads the stored result — no extra work per document |
| Are investors notified? | No. Warnings go only to the person who ran generation (toast + the existing error email) |
| Does it use AI? | The check does not — it is fixed rules. Only the Support Assistant (firm's own AI keys, as today) uses AI to explain the result |
| Can the Support Assistant change my template? | Yes — only when you ask it to fix, only if you may edit that template, only the automatic fixes, and only after it has shown an overwrite warning and you replied "yes, overwrite". It keeps the old file as a "(before fix …)" copy |
| Who is told when a template is overwritten? | The person who fixed it (in the chat), and the template's uploader if that is someone else (bell notification naming who fixed it and linking the before-fix copy) |
| What if the fix is wrong? | It never changes a word, only how fields are written and which line they sit on. If you still want the old one, download the before-fix copy and replace the file via Edit |
| Are documents already generated from the old file updated? | No. The assistant reminds you to regenerate them |
| What about templates uploaded by CapHive ops? | Same check, same card |
| What does "control line" mean in Word terms? | The paragraph (or table row) the field is on — press ¶ in Word to see paragraph ends |

---

## Design Principle for the Next Phase

- **One checker, four callers** (upload, card, generation, assistant, plus the AI fixer). It must be a
  single service built on the merge engine's own field reader — never a second copy of its rules in
  the AI fixer, the assistant or a view.
- **Risk — the generation hook:** each generator loads its template in its own way. Find the one
  place every generation passes through, rather than editing each generator.
- **Risk — record check needs each document type's merge data.** Reuse the generators' existing
  merge-data builders (commitment, KYC, fund); don't rebuild merge data in the assistant. Where a
  generator builds it inline, extract it without changing its output.
- **Risk — the fix action is the Support Assistant's first write.** Every guard must be a hard one in
  the app (edit permission, rule-based fixer, word-for-word gate, before-fix copy), never the prompt.
  Reuse the "Fix Me" building blocks for opening the file, the word-for-word comparison and saving a
  copy — don't write a second set.
- **Risk — answer filter carve-out.** Allow only the exact field names the check returned in that
  turn; don't loosen the filter's general rules.
- **Reuse:** the LP assistant already loads guides on demand — reuse that, don't build a second one.
  The card follows existing document-page cards; the upload error uses the existing form error area.
