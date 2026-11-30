# Document Viewer: Review Comments, Personal Watermark, Reading Stats — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/) · [Business rules (H/E/X)](business-rules.md) · [LLD](lld.md) · [QA checklist](qa-checklist.md)
> **Screens approved:** [mocks/index.html](mocks/index.html) (30/11/2026).

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Zoom one picture.** The whole design hangs off ONE numbered picture. Part 1 draws it in plain
> words, Part 2 redraws it with real names, Part 3 has one card per box, Part 4 is reference.
> The numbers ①–⑧ mean the same box everywhere.

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Key concepts](#key-concepts)
  - [Walkthrough: one example, start to finish](#walkthrough-one-example-start-to-finish)
  - [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture)
  - [What each box does](#what-each-box-does)
  - [One run, end to end](#one-run-end-to-end)
  - [Lifecycles](#lifecycles)
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① Document page](#①-document-page)
  - [② Viewer](#②-viewer)
  - [③ Comment store](#③-comment-store)
  - [④ Comment alert](#④-comment-alert)
  - [⑤ Stamped copy](#⑤-stamped-copy)
  - [⑥ Reading timer](#⑥-reading-timer)
  - [⑦ Reading store](#⑦-reading-store)
  - [⑧ Reading activity](#⑧-reading-activity)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- Three additions to the existing document viewer, which is PDFTron WebViewer 8.4.1 driven by `pdf_controller.js`. Only its public API is used, and nothing in `public/lib` changes.
- Fund-side comments are saved one row per annotation. An in-app alert follows the Noticed pattern of `SupportConsoleQueryFlaggedNotifier`.
- The watermark names the reader. The browser stamps it into a copy for every Download and Print, so the stored file never changes.
- The browser times each page while it is on screen. The server keeps one running total per reader per page. The existing **Viewed by** tab shows the totals.

### The idea in one picture

```mermaid
flowchart LR
    P["① Document page<br/>works out who is reading"]
    V["② Viewer<br/>shows the pages, the<br/>watermark and the tools"]
    C["③ Comment store<br/>keeps fund-side<br/>highlights and notes"]
    A["④ Comment alert<br/>tells the uploader and<br/>earlier commenters"]
    S["⑤ Stamped copy<br/>a watermarked file for<br/>Download and Print"]
    T["⑥ Reading timer<br/>counts seconds per page<br/>while the tab is in front"]
    R["⑦ Reading store<br/>one running total<br/>per reader per page"]
    U["⑧ Reading activity<br/>who read which pages,<br/>on the Viewed by tab"]
    P -- "reader + rights" --> V
    V -- "new comment" --> C
    C -- "saved comments" --> V
    C -- "comment added" --> A
    V -- "Download / Print" --> S
    V -- "page on screen" --> T
    T -- "seconds per page" --> R
    R -- "totals" --> U
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph WHO["Who is reading (decided once per page view)"]
        FS["Fund-side user<br/>owning firm's staff"]
        OR["Outside reader<br/>LP, other firm, link"]
    end
    subgraph DOC["One document"]
        RC["Review comment<br/>highlight / note / reply"]
        RR["Reading record<br/>reader × page → seconds"]
    end
    subgraph COPY["What leaves the viewer"]
        PW["Personal watermark"]
        SC["Stamped copy"]
    end
    FS -- "adds / sees" --> RC
    FS --> RR
    OR --> RR
    OR -- "sees" --> RN["Reading notice"]
    PW -- "burned into" --> SC
```

- **Top:** every page view sorts the reader into one of two kinds. One rule decides it, and the kind sets everything else.
- **Middle:** a document collects two new kinds of record. Comments are fund-side only. Reading records are kept for everyone.
- **Bottom:** anything that leaves the viewer (a downloaded file or a print) carries the watermark and never the comments.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Fund-side user | A user of the firm that owns the document (or its parent group company), in the employee role, who can open it | Meera, Arjun at Golden Capital | Not stored — `DocumentPolicy#fund_side?` |
| Outside reader | Anyone else who can open it: an LP, an advisor, another firm's staff, an emailed-link reader | Priya Shah; legal@abc-law.com | Not stored |
| Emailed-link reader | Someone who opened the document through a `DocShare` link, signed in or not | legal@abc-law.com | `doc_shares` (exists) |
| Review comment | One WebViewer annotation (a highlight, a sticky note or a reply) saved as a small XFDF snippet | Arjun, p.4: "Should be 2%" | `document_comments` |
| XFDF | The standard XML format for PDF annotations, which WebViewer exports and imports | `<highlight page="3" name="a1b2…">` | `document_comments.xfdf` |
| Thread | A root comment plus the replies that point to it with `inreplyto` | Arjun's note + Meera's "Fixed in v2" | `document_comments.in_reply_to` |
| Author key | How an annotation names its author: `u<user id>`, never a display name | `u4512` | Inside the XFDF `title` |
| Personal watermark | The reader's identity plus a date-time, drawn on every page | "Priya Shah · priya@sunrise.in · 30/11/2026 16:10" | Not stored |
| Watermark identity | The part the server supplies: "name · email", or the link email | "Priya Shah · priya@sunrise.in" | Not stored |
| Stamped copy | A copy of the PDF, without annotations, with the watermark stamped on every page, built in the browser | `LPA - Ledger Showcase Fund.pdf` | Not stored (download only) |
| Reading record | One reader's running total of seconds on one page | Priya, p.6 → 250 s | `document_page_reads` |
| Reader key | Who a reading record belongs to: `u<user id>`, or `s<doc share id>` for a link | `u7781`, `s93` | `document_page_reads.reader_key` |
| Reading update | One batch of seconds per page sent by the browser | `{6: 30}` every 30 s | Not stored (it adds to records) |
| Reading token | A signed, 12-hour token naming the share link that sends reading updates | `DocShareTokenService` purpose `doc_share_reading` | Not stored |
| Reading notice | The fixed line above the viewer for outside readers | "Your reading activity on this document is visible to Golden Capital." | Not stored |
| Reading activity | The table on the Viewed by tab that sums reading records per reader | "Priya Shah — 9 of 12 — 14:00" | Derived from `document_page_reads` |

#### Fund-side user — one rule for three features

- **What:** `DocumentPolicy#fund_side?` holds when all four are true:
  - the user is signed in;
  - their current role is employee;
  - the document belongs to their firm (`belongs_to_entity?`);
  - they can open the document (`show?`).
- **Why:** comments, the reading notice and the Viewed by tab must agree. Three copies of the test would drift apart (proposal risk).

| Reader | Signed in? | Fund-side? | Gets |
|---|---|---|---|
| Meera, Golden Capital employee | yes | yes | Comment tools, no notice, Viewed by tab |
| Golden's parent group-company employee | yes | yes | Same as Meera |
| Priya, LP of the fund | yes | no | Notice, no comments |
| Kavya, Banyan Capital employee opening a public document | yes | no | Notice, no comments |
| legal@abc-law.com on a share link | no | no | Notice, no comments |
| Arjun opening a share link while signed in | yes | no on that page | Treated as the link reader |

**What it does NOT cover:**
- Who can open the document. That stays `show?`, unchanged.
- Who can edit it. That stays `update?`.

```mermaid
sequenceDiagram
    actor R as Reader
    participant DP as Document page ①
    participant POL as DocumentPolicy
    R->>DP: GET /documents/13417
    DP->>POL: fund_side?(user, document)
    POL-->>DP: employee? AND own firm? AND show?
    DP-->>R: viewer with tools (yes) or notice (no)
```

**Rules**
- A share-link page always treats the reader as the link (`@doc_share` present), even if a user is signed in.
- The cheap tests run first (role, then firm), so an LP's page view costs no extra queries.

#### Review comment — one annotation, one row

- **What:** a WebViewer highlight, sticky note or reply, saved as its own XFDF snippet.
- **Why:** one row per annotation lets the server check the author on every change. It also gives one notification per comment and enforces the limits.

| Kind | WebViewer tool / XFDF element | Example |
|---|---|---|
| Highlight with a note | `AnnotationCreateTextHighlight` / `<highlight>` | "2.5%" highlighted on p.4, note "Should be 2%" |
| Sticky note | `AnnotationCreateSticky` / `<text>` | Margin note on p.7 |
| Reply | Comments panel reply / `<text inreplyto="…">` | Meera: "Fixed in v2" |

**What it does NOT cover:**
- Shapes, ink, stamps, links and form fields. Those tools stay off and the server refuses them.
- Status marks (Accepted / Rejected). That menu is hidden.

```mermaid
sequenceDiagram
    actor A as Arjun
    participant V as Viewer ②
    participant CS as Comment store ③
    actor M as Meera
    A->>V: highlights "2.5%", types note
    V->>CS: POST xfdf for that one annotation
    CS-->>V: 201 (stored as author u4512)
    M->>V: opens the document later
    V->>CS: GET comments
    CS-->>V: all XFDF snippets + author names
```

**Rules**
- Only the author can change or delete a comment.
- Deleting a root comment deletes its whole thread, including other people's replies.
- Limits: 5,000 characters of text, 1,000 comments per document, 20 KB per XFDF snippet.

#### Reading record — a running total, not a log

- **What:** one row per (document, reader key, page). Each reading update adds seconds to it.
- **Why:** a 12-page LPA read by 200 LPs is at most 2,400 rows, however often they read it.

| Trigger | What it adds | Example |
|---|---|---|
| 30-second tick, tab in front | Seconds per page since the last send | `{6: 30}` |
| Tab hidden / page closed | The seconds not yet sent, via `sendBeacon` | `{6: 12}` |

**What it does NOT cover:**
- Time while the tab is in the background.
- A downloaded copy.
- Which part of a page was read.

```mermaid
sequenceDiagram
    participant T as Reading timer ⑥
    participant RS as Reading store ⑦
    T->>RS: page 6 → 30 s (16:12:00)
    RS-->>T: row u7781 p6 = 30
    T->>RS: page 6 → 30 s (16:12:30)
    RS-->>T: row u7781 p6 = 60
    T->>RS: tab hidden: page 6 → 12 s
    RS-->>T: row u7781 p6 = 72
```

**Rules**
- At most 60 s per page per update, and at most 10 pages per update.
- Pages run from 1 to the page count the viewer reports, and never above 2,000.
- A rejected update is dropped silently. The viewer never shows a reading error.

### Walkthrough: one example, start to finish

**Setup:**
- Golden Capital uploads **LPA – Ledger Showcase Fund** (12 pages, Download and Print allowed) to Ledger Showcase Fund.
- Meera (CFO) is the uploader. Arjun (analyst) reviews it.
- Priya Shah is an LP. legal@abc-law.com is outside counsel and was sent a link.

**Legend:**
- ✓ = stored / done.
- ○ = nothing stored yet.
- **Bold** = what this row changed.

```mermaid
timeline
    title LPA review and reading, 30/11/2026
    16.05 : Arjun comments on p.4
    16.10 to 16.25 : Priya reads pp.1-9, downloads
    16.20 : Meera replies Fixed in v2
    17.02 to 17.43 : Counsel reads all 12 via link
    18.00 : Meera checks Viewed by
```

**Phase A — internal review**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 16:05 | Arjun opens the LPA | the document page (①) finds Arjun fund-side; the viewer (②) shows Highlight, Note and Comments | Comments: ○ none<br>Reading rows: ○ none |
| 2 | 16:05 | Arjun highlights "2.5%" on p.4 and types "Should be 2%" | the viewer (②) sends the annotation to the comment store (③), which stores it as author `u4512`, page 4 | **Comments: ✓ Arjun p.4 "Should be 2%"**<br>Reading rows: ✓ Arjun pp.1–5 (6:00 by 16:06) |
| 3 | 16:05 | Meera's bell shows "Arjun Mehta commented on LPA – Ledger Showcase Fund (page 4)" | the comment store (③) queues the comment alert (④), whose recipients are the uploader (Meera) minus the author | Same as row 2 + **Meera: 1 alert** |
| 4 | 16:12 | **Mistake:** Arjun's note had a typo. He edits it to "Should be 2.0%" | the viewer (②) sends a PATCH. The comment store (③) checks Arjun is the author | **Comments: ✓ Arjun p.4 "Should be 2.0%"** |
| 5 | 16:20 | Meera clicks the alert and replies "Fixed in v2" | the comment store (③) stores the reply with `in_reply_to` = Arjun's annotation. The comment alert (④) goes to Arjun only | Comments: ✓ Arjun p.4<br>**✓ Meera reply "Fixed in v2"**<br>**Arjun: 1 alert** |

**Phase B — outside readers**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 6 | 16:10 | Priya opens the LPA | the document page (①) finds Priya not fund-side. The viewer (②) gets no comment tools and draws "Priya Shah · priya@sunrise.in · 30/11/2026 16:10" | **Notice shown**<br>Comments: not loaded |
| 7 | 16:10–16:24 | Priya reads pp.1–9 | the reading timer (⑥) sends a reading update every 30 s. The reading store (⑦) adds to Priya's 9 page rows | **Reading rows: ✓ Priya p1 40 s … p6 250 s … p9 45 s** |
| 8 | 16:18 | **Stall:** Priya switches to email for 6 minutes | the reading timer (⑥) pauses while `visibilityState` is hidden and sends the 12 s still pending | Same as row 7 (+12 s on p.6) |
| 9 | 16:25 | Priya clicks **Download** | the stamped copy (⑤) copies the PDF without annotations and stamps "… 30/11/2026 16:25" on all 12 pages | **File saved: stamped on 12 pages** |
| 10 | 17:02 | Counsel opens the link | the document page (①) sees `@doc_share`, so the identity is "legal@abc-law.com". The reading timer (⑥) sends a reading token instead of a session | **Reading rows: ✓ s93 p1…** |
| 11 | 17:30 | **Failure:** counsel downloads, but the PDF cannot be stamped | the stamped copy (⑤) throws. No file is saved | **"This document could not be prepared for download. Please contact Golden Capital."** |

**Phase C — the fund manager checks**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 12 | 18:00 | Meera opens **Viewed by** | reading activity (⑧) runs one grouped query over the reading store (⑦) | Rows: legal@abc-law.com 12 of 12 · 41:00<br>**Priya Shah 9 of 12 · 14:00**<br>Arjun Mehta 5 of 12 · 6:00 |
| 13 | 18:01 | Meera clicks **Pages** on Priya's row | a nested frame of reading activity (⑧) lists Priya's 12 pages | p6 4:10 longest · pp.10–12 not opened |

**Key moment — Meera's Viewed by tab:**

```
Reading activity ⓘ
┌──────────────────┬────────────────┬──────────────┬──────────┬───────┬──────────────────┬─────────┐
│ Reader           │ Firm           │ Kind         │ Pages    │ Time  │ Last read        │         │
├──────────────────┼────────────────┼──────────────┼──────────┼───────┼──────────────────┼─────────┤
│ legal@abc-law.com│ —              │ Emailed link │ 12 of 12 │ 41:00 │ 30/11/2026 17:43 │ [Pages] │
│ Priya Shah       │ Sunrise Family │ LP           │  9 of 12 │ 14:00 │ 30/11/2026 16:24 │ [Pages] │
│   p1 0:40 p2 1:05 p3 1:10 p4 2:00 p5 1:30 p6 4:10 p7 1:45 p8 0:55 p9 0:45 · p10–12 not opened │
└──────────────────┴────────────────┴──────────────┴──────────┴───────┴──────────────────┴─────────┘
  40+65+70+120+90+250+105+55+45 = 840 s = 14:00
```

**What to notice**
- One rule (`fund_side?`) decided the tools in rows 1 and 6 and the notice in rows 6 and 10.
- The stored file never changed. Each download got its own stamp, with its own time (rows 9 and 11).
- A failed stamp gave nothing out (row 11). There is no fallback to the unstamped file.
- The background time in row 8 was never counted, because the timer pauses rather than estimating.
- Meera's reply alerted Arjun and not Meera (row 5), because the author is always left out.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | One fund-side rule | `DocumentPolicy#fund_side?` decides comments, the notice and the Viewed by tab | [①](#①-document-page) |
| 2 | Server identity, browser time | The server supplies "name · email"; the browser adds the time when the page opens, downloads or prints | [②](#②-viewer) |
| 3 | One annotation = one row | The author is checked per row; XFDF is cleaned and rewritten by the server | [③](#③-comment-store) |
| 4 | Stamp a copy in the browser | `PDFNet.Stamper` on an annotation-free copy; a failure refuses the download | [⑤](#⑤-stamped-copy) |
| 5 | Running totals, not a log | One row per reader per page, increased with `update_counters` | [⑦](#⑦-reading-store) |
| 6 | Nothing new in the request path is heavy | Alerts are built in a job; reading activity is one grouped query in a lazy frame | [④](#④-comment-alert), [⑧](#⑧-reading-activity) |

**FAQ**

| Question | Answer |
|---|---|
| Does anything need switching on? | No. All three features apply to every document shown in the viewer, from the deploy onwards. |
| Why not stamp on the server? | Office files are converted to PDF in the browser today, so the server has no PDF of them. See [D3](#d3-stamp-in-the-browser-with-pdfnet). |
| Can a reader dodge the watermark? | Not through the viewer. The stored-file routes (list icon, 7-day email links, bulk zip, the raw `viewer_link` URL) are out of scope, as the proposal says. |
| Why not keep one XFDF blob per document? | Two people saving at once would overwrite each other, and the server could not check who changed which annotation. See [D6](#d6-one-row-per-annotation). |
| Is a reading second exact? | It is whole seconds while the tab is in front. Idle time with the tab in front counts (proposal FAQ). |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    P["① DocumentsController#show<br/>DocSharesController#view<br/>documents/_pdf · DocumentViewerHelper<br/>DocumentPolicy#fund_side?<br/><i>works out who is reading</i>"]:::mod
    V["② pdf_controller.js<br/><i>shows pages, watermark, tools</i>"]:::mod
    C["③ review_comments.js<br/>DocumentCommentsController<br/>DocumentComment · DocumentCommentXfdf<br/>DocumentCommentPolicy<br/><i>keeps fund-side comments</i>"]:::new
    A["④ DocumentCommentNotificationJob<br/>DocumentCommentNotifier<br/><i>tells uploader + commenters</i>"]:::new
    S["⑤ stamped_copy.js<br/>PDFNet.Stamper<br/><i>watermarked file for Download / Print</i>"]:::new
    T["⑥ reading_timer.js<br/><i>counts foreground seconds per page</i>"]:::new
    R["⑦ DocumentPageReadsController#create<br/>DocumentPageReadRecorder<br/>DocumentPageRead · DocShareTokenService<br/><i>one running total per reader per page</i>"]:::new
    U["⑧ DocumentPageReadsController#index / #pages<br/>document_page_reads/_index · _pages<br/>documents/_document_details<br/><i>Reading activity on Viewed by</i>"]:::mod
    P -- "data-pdf-*-value" --> V
    V -- "POST xfdf" --> C
    C -- "GET .json" --> V
    C -- "after_create_commit<br/>perform_later(id)" --> A
    V -- "stampedCopy()" --> S
    V -- "pageNumberUpdated" --> T
    T -- "POST reads[page]<br/>sendBeacon" --> R
    R -- "group(:reader_key)" --> U
    click P "#①-document-page" "Open card ①"
    click V "#②-viewer" "Open card ②"
    click C "#③-comment-store" "Open card ③"
    click A "#④-comment-alert" "Open card ④"
    click S "#⑤-stamped-copy" "Open card ⑤"
    click T "#⑥-reading-timer" "Open card ⑥"
    click R "#⑦-reading-store" "Open card ⑦"
    click U "#⑧-reading-activity" "Open card ⑧"
```

The colour shows the footprint: **green** is new, **amber** is modified, **grey** is reused unchanged. `DocShareTokenService` and `PDFNet.Stamper` are reused inside new boxes. The exact files are listed in the [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Document page | `DocumentsController#show`, `DocSharesController#view`, `documents/_pdf`, `DocumentViewerHelper#pdf_viewer_values`, `DocumentPolicy#fund_side?` | Renders the viewer config and the reading notice | Each page view | Fund-side or outside, and the watermark identity | [card ①](#①-document-page) |
| ② | Viewer | `pdf_controller.js` | Loads the PDF, draws the watermark, adds Highlight / Note / Comments for fund-side users, and replaces Download and Print with our own | In the browser | Which tools and menu items appear | [card ②](#②-viewer) |
| ③ | Comment store | `review_comments.js`, `DocumentCommentsController`, `DocumentComment`, `DocumentCommentXfdf`, `DocumentCommentPolicy` | Sends each annotation change, checks it, cleans it and stores it, then serves the list back | On each annotation change and on open | Allowed? Valid? Who is the author? | [card ③](#③-comment-store) |
| ④ | Comment alert | `DocumentCommentNotificationJob`, `DocumentCommentNotifier` | Builds the recipient list and sends one in-app alert per comment | Sidekiq, after a comment is created | Who is told | [card ④](#④-comment-alert) |
| ⑤ | Stamped copy | `stamped_copy.js` (`PDFNet.Stamper`) | Makes an annotation-free copy, stamps every page and saves it; sets the print watermark | On Download or Print | Saves the file, or refuses | [card ⑤](#⑤-stamped-copy) |
| ⑥ | Reading timer | `reading_timer.js` | Counts seconds on the current page while the tab is visible, and sends them | In the browser, every 30 s and on hide | Nothing; it reports only | [card ⑥](#⑥-reading-timer) |
| ⑦ | Reading store | `DocumentPageReadsController#create`, `DocumentPageReadRecorder`, `DocumentPageRead`, `DocShareTokenService` | Checks the reader and caps the update, then adds to the rows | Each reading update | Accepted pages and seconds | [card ⑦](#⑦-reading-store) |
| ⑧ | Reading activity | `DocumentPageReadsController#index`, `#pages`, `document_page_reads/_index`, `_pages`, `documents/_document_details` | Shows the totals per reader and the time per page | When the Viewed by tab opens (lazy frame) | Nothing; it reads only | [card ⑧](#⑧-reading-activity) |

### One run, end to end

```mermaid
sequenceDiagram
    actor Ar as Arjun
    participant DP as ① DocumentsController
    participant V as ② pdf_controller.js
    participant CS as ③ DocumentCommentsController
    participant J as ④ NotificationJob
    actor Pr as Priya
    participant T as ⑥ reading_timer.js
    participant RS as ⑦ DocumentPageReadsController
    participant S as ⑤ stamped_copy.js
    Ar->>DP: GET /documents/13417
    DP-->>V: fundSide=true, identity "Arjun Mehta · arjun@goldencap.in"
    V->>CS: GET /documents/13417/document_comments.json
    CS-->>V: { authors, comments: [] }
    Ar->>V: highlight p.4 + note
    V->>CS: POST xfdf (annotation a1b2)
    CS->>J: perform_later(comment.id)
    J-->>J: recipients = [Meera] → DocumentCommentNotifier
    Pr->>DP: GET /documents/13417
    DP-->>V: fundSide=false, notice shown
    loop every 30 s while visible
        T->>RS: POST document_id, page_count=12, reads[6]=30
        RS-->>T: 204
    end
    Pr->>V: Download
    V->>S: stampedCopy(identity + 16:25)
    S-->>Pr: LPA - Ledger Showcase Fund.pdf (stamped)
```

### Lifecycles

**Review comment (stored as a `document_comments` row)**

```mermaid
stateDiagram-v2
    [*] --> Saved: POST by fund-side<br/>user
    Saved --> Saved: PATCH by author
    Saved --> [*]: DELETE by author
    Saved --> [*]: its root is<br/>deleted
```

- Saved = the row exists. There is no status column, and edits overwrite `xfdf`.
- An edit by anyone other than the author is refused (403), and the row stays as it was.

**Stamped download (derived, in the browser)**

```mermaid
stateDiagram-v2
    [*] --> Ready: document loaded
    Ready --> Stamping: Download clicked
    Stamping --> Ready: file saved
    Stamping --> Refused: stamping error
    Refused --> Ready: next click
```

- The button is disabled while stamping, so a double click cannot start two copies.

**Reading timer (derived, in the browser)**

```mermaid
stateDiagram-v2
    [*] --> Counting: document loaded<br/>tab visible
    Counting --> Paused: tab hidden
    Paused --> Counting: tab visible
    Counting --> Counting: 30 s tick<br/>sends update
    Paused --> [*]: page closed
    Counting --> [*]: page closed<br/>sendBeacon
```

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Document page › viewer toolbar | Full screen, gear; no comment tools | **Highlight**, **Note**, **Comments** buttons | Fund-side users |
| Document page › above the viewer | Resume bar (this branch) | + **Reading notice** line | Outside readers |
| Viewer pages | Watermark = reader's organisation name | Watermark = name · email · date-time | Everyone |
| Header **Download** / gear **Download** | Unwatermarked PDF | Stamped PDF; on failure, an error alert | Readers with Download allowed |
| Gear **Print** | WebViewer print modal (with its own watermark editor) | Prints at once, with the watermark and no annotations | Readers with Print allowed |
| Document › **Viewed by** tab | Opens list | + **Reading activity** table above it | Fund-side users (owning firm) |
| Bell | — | "Arjun Mehta commented on LPA – Ledger Showcase Fund (page 4)" | Uploader + earlier commenters |

**Main everyday journey — Meera checks who read the LPA** (approved [mock 3](mocks/viewed_by_reading.html))

```
Documents › Ledger Showcase Fund › LPA – Ledger Showcase Fund
[Access Rights] [Viewed By]① [Tasks]
 ⓘ Who has opened this document, and when.
 Reading activity ⓘ②
 ┌ Reader ─────────┬ Firm ─────────┬ Kind ───────┬ Pages read ┬ Time ──┬ Last read ───────┬────────┐
 │ Priya Shah      │ Sunrise FO    │ LP          │ 9 of 12    │ 14:00  │ 30/11/2026 16:24 │[Pages]③│
 │  └ p1 0:40 … p6 4:10 … p9 0:45 · p10–12 not opened                                  ④        │
 └─────────────────┴───────────────┴─────────────┴────────────┴────────┴──────────────────┴────────┘
 Opens (existing list, unchanged)
```

| Step | The user… | They see |
|---|---|---|
| ① | Clicks **Viewed By** | The tab, with the reading frame loading (spinner) |
| ② | Reads the table | One row per reader, newest first, 25 per page |
| ③ | Clicks **Pages** | The row expands in place (a lazy frame) |
| ④ | Reads the time per page | Time per page; pages never opened say "not opened" |

The journeys for the fund-side viewer and the outside reader are in card [②](#②-viewer). The messages users see are in the proposal.

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help (title ⓘ intro, field tooltips, empty state, What's next) | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Document page › viewer card | show (existing) | `documents/show` itself + this branch's `#viewer_resume_bar` alert | unchanged | n/a | none; the notice is server-rendered | none | none | Header Download unchanged (now stamped) | Notice as `alert alert-info` (needs attention) | unchanged |
| Viewed by › Reading activity | table in a tab pane | `viewed_bies/_index` table + `funds/_owner_fund_details` lazy turbo-frame with `layouts/loading` | unchanged | existing **Viewed By** pill; the frame is lazy | `turbo_frame_tag "reading_activity"` (lazy, `src` = index); pagy links stay in the frame | none (no totals shown) | none — one document, ≤ 25 rows per page | none | title ⓘ tooltip; a tooltip on every column header; empty state "No one has read this document in the viewer yet." | inherits the tab width |
| Reading activity › Pages | expanding row | the `capital_calls/show` inline frames | n/a | n/a | `turbo_frame_tag dom_id(…, :pages)`, lazy, opened by the **Pages** button | none | none | **Pages** button `btn btn-outline-primary btn-sm` | "not opened" rows in `text-muted` | row-wide `colspan` |
| Bell entry | existing bell | `SupportConsoleQueryFlaggedNotifier` entries | n/a | n/a | existing bell | n/a | n/a | click opens `document_path` | message names commenter, document, page | n/a |

- No action changes a row. Both frames are read-only, so no turbo streams are needed.
- One icon per concept: `ti-highlight` (Highlight), `ti-note` (Note), `ti-messages` (Comments), `ti-message-circle` (bell), `ti-info-circle` (notice).
- Badges: none new.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | One policy method `DocumentPolicy#fund_side?` | Comments, the notice and the Viewed by tab cannot disagree |
| D2 | The server supplies the identity and the browser adds the time | Each download and print gets its own time in the reader's date format |
| D3 | Stamp in the browser with PDFNet | Office files exist as PDF only in the browser; file-serving routes stay as they are |
| D4 | Our own Download and Print replace WebViewer's | WebViewer's print modal can replace the watermark, and its download is unstamped |
| D5 | A stamping failure refuses the download; the conversion-failure fallback stays | Never an unstamped copy from the viewer; the fallback is not a viewer download |
| D6 | One row per annotation | The author is checked per change and saves never collide |
| D7 | The server cleans and rewrites the XFDF | The browser is untrusted: it could forge the author, the type or the size |
| D8 | Authors are named by user id (`u<id>`) with a display-name map | Two people with the same name must not edit each other's notes |
| D9 | Deleting a root deletes its thread on the server | WebViewer deletes the replies too; the server must agree |
| D10 | Reading records are running totals with a reader key | Bounded rows; one unique index covers users and links |
| D11 | The browser times only foreground seconds; the server caps | Honest numbers, and a forged update can move only the sender's own row |
| D12 | Link readers send a 12-hour signed reading token | The 30-day share token is never echoed back to the server |
| D13 | Page count comes from the viewer and is stored on reading rows | There is no page count column, and adding one changes a large existing table |
| D14 | Reading activity is a lazy frame in the existing tab | The document page pays nothing until the tab is opened |
| D15 | Comment alerts are built in a job | The recipient checks run outside the request |
| D16 | Delivery is in three phases: watermark → reading → comments | Each phase ships alone; the riskiest browser work comes first |

**Changed during the build**

| Log # | What changed | Why |
|---|---|---|
| B1 | The Viewed By tab is now ONE table: the old "User · Views · On" list was merged into Reading activity as an **Opens** column (`DocumentReadingActivity` joins `viewed_bies`, `doc_shares.view_count` and `document_page_reads`); people who opened but never read in the viewer show "—" | Two tables listing the same people read as a duplicate (user review, 30/11/2026) |
| B2 | Time spent is shown as m:ss ("14:00"), not whole minutes | It must add up visibly to the per-page m:ss times (user review) |
| B3 | Highlight and Note sit just before Search, next to the Comments button, not after the select tool | WebViewer names tool buttons itself; next to Comments groups the comment controls |

#### D1. One fund-side rule

- **Problem:** three features ask "is this the owning firm's staff?" Today the Viewed by tab asks `document.entity_id == current_user&.entity_id`. That misses group-company parents and ignores the role.
- **Decision:** add `DocumentPolicy#fund_side?`: `curr_role_employee? && belongs_to_entity? && show?`. Use it for comments (through `DocumentCommentPolicy`), the reading notice and the gate on the Viewed by tab and pane in `_document_details`.
- **Why:**
  - One rule, as the proposal's risk note asks.
  - It reuses `belongs_to_entity?`, which already covers group companies.
  - Its cheap tests come first, so an LP costs nothing extra.
- **Not chosen:** keep the inline `entity_id ==` test for the tab and add a second test for comments. That gives two sources of truth.
- **Where:** `DocumentPolicy`, `documents/_document_details.html.erb`, `documents/_pdf.html.erb`, `DocumentCommentPolicy`, `DocumentPageReadPolicy`.

#### D2. Server identity, browser time

- **Problem:** the time in a download must be the download time (16:25), not the time the page opened (16:10), and it must use the reader's date format.
- **Decision:** `DocumentViewerHelper#viewer_watermark_identity` renders "full name · email" (or the share email). `pdf_controller.js` adds `formatLocaleDateTime(new Date())` from `custom/locale_date_format.js` on open, on download and on print.
- **Why:**
  - It is the one JS date formatter CLAUDE.md allows, so it matches Rails dates on the same page.
  - The time is local to the reader's device, which is what they read on screen.
- **Not chosen:** a server-rendered time. It would be stale at download time and would need a round trip.
- **Where:** `DocumentViewerHelper`, `pdf_controller.js`, the `#viewer_watermark` input (its value changes from the org name to the identity).

#### D3. Stamp in the browser with PDFNet

- **Problem:** a downloaded file must carry the watermark. Word and Excel documents are converted to PDF only inside the browser (`Core.officeToPDFBuffer`).
- **Decision:** `stamped_copy.js` does the work in the browser, wrapped in `PDFNet.runWithCleanup`:
  1. `documentViewer.getDocument().getFileData({ includeAnnotations: false })`
  2. `PDFNet.PDFDoc.createFromBuffer`
  3. two `PDFNet.Stamper` passes: diagonal centre, and small header
  4. `saveMemoryBuffer`
  5. a Blob download named `<document name>.pdf`
- **Why:**
  - It works the same for PDFs and converted Office files.
  - No server route changes (proposal principle).
  - `fullAPI: true` and the licence key are already loaded.
- **Not chosen:** a server endpoint stamping with HexaPDF. It would need a server-side Office conversion as well, and it belongs with the follow-up that hides the stored-file URL.
- **Where:** `custom/pdf_viewer/stamped_copy.js`, `pdf_controller.js#downloadStamped`.

#### D4. Our own Download and Print

- **Problem:** WebViewer's gear-menu Download is unstamped. Its print modal has a watermark editor that swaps the viewer watermark (seen in `webviewer-ui.min.js`).
- **Decision:**
  - Always `disableElements(['downloadButton', 'printButton', 'printModal'])`.
  - When allowed, add `settingsMenuOverlay` items `stampedDownloadButton` and `stampedPrintButton`.
  - Print calls `printInBackground({ includeAnnotations: false, includeComments: false })` after it refreshes the watermark time.
  - Ctrl/Cmd+P in the viewer is rebound to the same handler through `UI.hotkeys`, or switched off when Print is not allowed.
- **Why:**
  - Download and Print each go through one place.
  - The print modal can never be opened.
- **Not chosen:** keeping WebViewer's items and hooking their events. There is no public hook before its download.
- **Where:** `pdf_controller.js#replaceDownloadAndPrint`.

#### D5. A failure refuses; the conversion fallback stays

- **Problem:**
  - What happens if stamping throws?
  - Separately, when Office conversion fails, this branch's header button already falls back to `window.open(stored file)`.
- **Decision:**
  - A stamping failure shows "This document could not be prepared for download. Please contact <firm name>." in `#viewer_download_error` and saves nothing.
  - The conversion-failure fallback stays unchanged. With no viewer there is no viewer download, and the stored-file routes are out of scope.
- **Why:**
  - The user's approved rule is "never an unstamped copy from the viewer".
  - Removing the fallback would protect nothing, because the list's download icon serves the same file.
- **Not chosen:** falling back to the unstamped file on a stamping error. That breaks the rule.
- **Where:** `pdf_controller.js#downloadStamped`, `documents/_pdf.html.erb`.

#### D6. One row per annotation

- **Problem:** WebViewer can export every annotation as one XFDF document. Arjun and Meera saving at the same time would overwrite each other, and the server could not tell who changed what.
- **Decision:**
  - `annotationChanged` (not imported) → `exportAnnotations({ annotList: [annot] })`.
  - Then POST, PATCH or DELETE `/documents/:document_id/document_comments/:annotation_id`.
  - `document_comments` is unique on (document_id, annotation_id).
- **Why:**
  - The author is checked per row.
  - A notification goes out per comment.
  - The 1,000 limit is a simple count.
- **Not chosen:** one XFDF blob per document, because of lost updates and no per-author check. A WebViewer Collaboration server is a new service.
- **Where:** `review_comments.js`, `DocumentCommentsController`, `DocumentComment`.

#### D7. The server cleans and rewrites the XFDF

- **Problem:** the XFDF comes from the browser. It could claim another author, carry a `<link>` or a stamp image, be megabytes long or contain an XML entity.
- **Decision:** `DocumentCommentXfdf.call(xfdf:, annotation_id:, author_key:)` parses with Nokogiri (no DTD or network loading) and checks:
  - exactly one annotation;
  - it is a `highlight` or `text` element;
  - its `name` equals `annotation_id`;
  - it has a `page`;
  - its contents are ≤ 5,000 characters;
  - the snippet is ≤ 20 KB.

  It then sets `title` to `author_key`, drops `contents-richtext` and `apparance`, and returns the re-serialised snippet, the `page_number` (page + 1) and `in_reply_to`.
- **Why:**
  - Only the server's output is ever stored or served.
  - Every other reader imports what the server wrote.
- **Not chosen:** storing the XFDF as sent and trusting `setPermissionCheckCallback`. The callback is UI only.
- **Where:** `DocumentCommentXfdf`, `DocumentComment` validations.

#### D8. Authors by user id

- **Problem:** WebViewer compares the annotation `title` with `setCurrentUser` to allow edits. Two users named "Arjun Mehta" would be able to edit each other's notes.
- **Decision:**
  - `setCurrentUser('u<current user id>')`.
  - `setAnnotationDisplayAuthorMap(key => authors[key])`, from the `authors` hash in the JSON.
  - `setPermissionCheckCallback((user, annot) => annot.Author === currentKey)`.
- **Why:**
  - Ids are unique.
  - The names shown stay current, because the map is rebuilt on each load.
- **Not chosen:** full names as the author, which can collide and change.
- **Where:** `review_comments.js`, `DocumentCommentsController#index`.

#### D9. Deleting a root deletes its thread

- **Problem:** WebViewer deletes the replies with the root, including replies by other people, which the author check would otherwise refuse.
- **Decision:**
  - The browser sends only the DELETE for annotations whose parent is not in the same delete batch.
  - `DocumentComment#destroy_thread` deletes the root and every row with `in_reply_to` = its `annotation_id`, in one transaction.
  - A DELETE for a row already gone returns 204.
- **Why:**
  - The server matches what the viewer shows.
  - A DELETE is safe to repeat.
- **Not chosen:** refusing to delete a root that has replies from others. That would leave the author stuck with a note they wrote.
- **Where:** `DocumentComment`, `DocumentCommentsController#destroy`, `review_comments.js`.

#### D10. Running totals with a reader key

- **Problem:** a row needs one owner, which is a user or a share link. A unique index over two nullable columns does not stop duplicates in MySQL, because NULLs never collide.
- **Decision:**
  - `reader_key` is `u<user id>` or `s<doc share id>`, plus nullable `user_id` and `doc_share_id` for the joins.
  - Unique (document_id, reader_key, page_number).
  - The recorder does `find_or_create_by!` (rescuing `RecordNotUnique` once), then `update_counters(seconds:)` and `update_columns(last_read_at:, page_count:)`.
- **Why:**
  - `update_counters` is an atomic `SET seconds = seconds + n`.
  - It behaves the same on MySQL and on the SQLite test database.
- **Not chosen:**
  - A log row per update, which grows without bound.
  - `upsert_all` with `VALUES(seconds)`, which is MySQL-only SQL that SQLite rejects.
- **Where:** `DocumentPageRead`, `DocumentPageReadRecorder`.

#### D11. Foreground seconds, capped on the server

- **Problem:** the browser could send any number, for any page.
- **Decision:**
  - **Browser:** counts only while `document.visibilityState === 'visible'`, sends every 30 s, and flushes on hide or `pagehide` via `sendBeacon`.
  - **Server:** keeps at most 10 pages per update and 60 s per page, and only pages from 1 to min(`page_count`, 2,000). It drops zero, negative and non-numeric values.
  - A rack-attack throttle `page_reads/ip` allows 30 updates per minute.
- **Why:**
  - An honest reader sends about 2 updates a minute.
  - A forger can only inflate their own row, by at most 600 s per update.
- **Not chosen:** heartbeats ("still on page 6") with the server timing them. That costs more requests and is wrong when a beacon is lost.
- **Where:** `reading_timer.js`, `DocumentPageReadRecorder`, `config/initializers/rack_attack.rb`.

#### D12. A reading token for link readers

- **Problem:** link readers have no session. Sending the 30-day share-link token with every update would spread a bearer secret into more requests and logs.
- **Decision:**
  - The share page renders `DocShareTokenService.new(purpose: 'doc_share_reading').generate_token(@doc_share.id, expires_in: 12.hours)`.
  - The controller takes the document from that share only, and ignores any `document_id`.
- **Why:**
  - It reuses the existing signed-token service with its own purpose.
  - A reading token cannot open the document.
- **Not chosen:** reusing the share token, which is longer-lived and can open the document.
- **Where:** `DocumentViewerHelper`, `DocumentPageReadsController#create`.

#### D13. Page count from the viewer

- **Problem:** "9 of 12" needs the page count, but `documents` has no such column, and Office documents only become PDFs in the browser.
- **Decision:**
  - Every update carries `page_count` (≤ 2,000), stored on the rows it touches.
  - Reading activity shows the latest `page_count` for the document.
  - "Pages read" counts only pages ≤ that number.
- **Why:**
  - No change to `documents`, a large existing table.
  - A replaced file corrects itself on the next read.
- **Not chosen:** a `documents.page_count` column filled by a job. That changes an existing large model and needs server-side Office conversion.
- **Where:** `document_page_reads.page_count`, `DocumentPageRead.summary_for`.

#### D14. A lazy frame in the existing tab

- **Problem:** the Viewed by pane is rendered eagerly with the document page.
- **Decision:**
  - `turbo_frame_tag "reading_activity", src: document_page_reads_path(document_id:), loading: :lazy`.
  - **Pages** opens a nested lazy frame from `pages_document_page_reads_path(document_id:, reader_key:)`.
- **Why:**
  - The document page's query count does not change.
  - It is the same pattern as Access Rights in the same tab strip.
- **Not chosen:** rendering every reader's pages inline, which is readers × pages rows on every open.
- **Where:** `documents/_document_details`, `DocumentPageReadsController`.

#### D15. Comment alerts in a job

- **Problem:** the recipients (uploader plus earlier commenters, minus the author) must each be checked with `fund_side?`, because someone may have left the firm.
- **Decision:** `after_create_commit` → `DocumentCommentNotificationJob.perform_later(comment.id)`. The job:
  1. reloads the comment;
  2. drops it if it is gone;
  3. skips it if an event already exists;
  4. filters the recipients with `DocumentPolicy#fund_side?`;
  5. calls `DocumentCommentNotifier.with(record: comment, entity_id:).deliver(users)`.
- **Why:**
  - Policy checks per recipient stay out of the request.
  - It is safe to retry.
- **Not chosen:** delivering inline from the controller, which puts a per-recipient query in the request.
- **Where:** `DocumentCommentNotificationJob`, `DocumentCommentNotifier`.

#### D16. Three phases

- **Problem:** the three features share the viewer but nothing else.
- **Decision:**
  - **Phase 1:** watermark, stamped Download and Print. There are no tables. A licence and print spike comes first.
  - **Phase 2:** `fund_side?`, the reading records, the notice and reading activity.
  - **Phase 3:** review comments and alerts.
- **Why:**
  - Phase 1 carries the biggest unknown (does the licence cover `Stamper`, and does the print include the watermark?) and the most-asked fix.
  - Each phase ships alone.
- **Not chosen:** comments first, the largest phase, which would hold back the simple wins.
- **Where:** [tasks.md](tasks.md).

**FAQ**

| Question | Answer |
|---|---|
| Why is `fund_side?` on `DocumentPolicy` and not on `User`? | It depends on the document (its firm and `show?`). Authorization lives in policies (project rule). |
| Does changing the Viewed by gate change who sees it? | It adds parent group-company staff, and drops a same-firm user who is not in the employee role (none exist in practice). The pane already only renders for `update?` users. |
| Why not hide the stored file URL now? | That needs short-lived file links on every route. It is a separate follow-up, listed in the proposal. |
| Can an LP see comments by editing the page's JS? | No. `fund_side?` decides on the server whether comments are served (403 otherwise), not only whether tools are shown. |
| What happens to comments when the file is replaced? | They stay with the document. Page numbers may no longer match (proposal behaviour rule). |

---

## 3. One card per box

> Same order and numbers as the picture.

### ① Document page

The existing document page and share-link page. They now work out who is reading and hand the viewer its settings.

| Owns | Reads / receives | Produces |
|---|---|---|
| `DocumentPolicy#fund_side?`, `DocumentViewerHelper#pdf_viewer_values`, `#viewer_watermark_identity`, the reading-notice markup | `current_user`, `@document`, `@doc_share` | `data-pdf-*-value` attributes on `#pdf_viewer`; the notice; the `#viewer_watermark` identity |

**Values handed to the viewer**

| Stimulus value | Fund-side | Outside, signed in | Link reader |
|---|---|---|---|
| `fundSide` | `true` | `false` | `false` |
| `commentsUrl` | `/documents/13417/document_comments` | blank | blank |
| `authorKey` | `u4512` | blank | blank |
| `readingUrl` | `/document_page_reads` | same | same |
| `readingDocumentId` | `13417` | `13417` | blank |
| `readingToken` | blank | blank | 12-hour signed token |
| `firmName` | "Golden Capital" | same | same |

**Role → access**

| Reader | `fund_side?` | Notice | Comments served | Viewed by tab |
|---|---|---|---|---|
| Golden employee who can open it | true | no | yes | yes (if `update?`, as today) |
| Golden employee who cannot open it | — | — | — | page refused by `show?` (unchanged) |
| LP / advisor / other firm | false | yes | 403 | no |
| Share-link page | not asked | yes | not offered | no |

- `entity_id` scoping: `belongs_to_entity?` compares the user's firm (and its child firms) with `documents.entity_id`. No id from the request is used.

**Worked examples:** H1, H2, H10–H12, E2, E21, E22, E27, E29, E31–E33, E47 ([business-rules §1](business-rules.md#1-personal-watermark-and-stamped-copy--phase-1), [§2](business-rules.md#2-reading-records-notice-and-activity--phase-2), [§3](business-rules.md#3-review-comments-and-alerts--phase-3))

**FAQ**

| Question | Answer |
|---|---|
| Why Stimulus values instead of more hidden inputs? | Values are typed and live on the controller's element (the Hotwire standard). The existing hidden inputs stay as they are, to keep this change small. |
| Is the notice dismissible? | No. It is a fixed `alert alert-info` line (proposal UI behaviour). |
| Does a signed-in Golden employee on a share link get tools? | No. A share page is always the link reader (E2, E27). |

### ② Viewer

`pdf_controller.js`. It now draws the personal watermark, adds the comment tools for fund-side readers, wires our Download and Print, and starts the reading timer.

| Owns | Reads / receives | Produces |
|---|---|---|
| Header items, menu items, the watermark text, and starting the ③⑤⑥ modules | Stimulus values from ①; WebViewer `instance` | Calls into `review_comments.js`, `stamped_copy.js`, `reading_timer.js` |

**Toolbar per reader**

| Item | dataElement | Fund-side | Outside |
|---|---|---|---|
| Highlight | `toolButton` → `AnnotationCreateTextHighlight` | shown | absent |
| Note | `toolButton` → `AnnotationCreateSticky` | shown | absent |
| Comments | `toggleNotesButton` | shown | disabled (as on this branch) |
| Status menu | `notePopupState` | disabled | n/a |
| Gear › Download | `stampedDownloadButton` (ours) | if `download` | if `download` |
| Gear › Print | `stampedPrintButton` (ours) | if `printing` | if `printing` |
| WebViewer Download / Print / print modal | `downloadButton`, `printButton`, `printModal` | disabled | disabled |

**Secondary journey — Arjun comments** (approved [mock 1](mocks/viewer_fund_side.html))

| Step | The user… | They see |
|---|---|---|
| 1 | Clicks Highlight and selects "2.5%" | Yellow highlight and a note popup |
| 2 | Types "Should be 2%" and clicks away | The note in the Comments panel. It is saved at once, with no Save button |
| 3 | Opens ⋯ on Meera's reply | No Edit or Delete (not his) |

**Secondary journey — Priya downloads** (approved [mock 2](mocks/viewer_outside_reader.html))

| Step | The user… | They see |
|---|---|---|
| 1 | Opens the LPA | The notice line and her own watermark |
| 2 | Clicks Download | A spinner on the button, then the file is saved |
| 3 | Opens the file in Acrobat | Her watermark on all 12 pages, with the time she downloaded |

**Build notes**
- Every new WebViewer call is set up before `loadDocument`, as the quick wins on this branch are. Anything that needs the loaded document runs in `documentLoaded`.
- New logic lives in `app/javascript/custom/pdf_viewer/*.js` (pinned by `pin_all_from "app/javascript/custom"`). `pdf_controller.js` only wires them up.

**Worked examples:** H1–H6, E3, E4, E8, E9, E44 ([business-rules §1](business-rules.md#1-personal-watermark-and-stamped-copy--phase-1))

**FAQ**

| Question | Answer |
|---|---|
| Why not turn on the whole Annotate ribbon? | It has shapes, ink, stamps and signatures, which the server refuses. Two buttons in the top header match the approved mock. |
| Does an Office document get comments? | Yes. The converted PDF is loaded from a buffer, and annotations are page-based (E45). |
| What if WebViewer is off (`PDF_TRON` ≠ true)? | The page shows the stored-file Download as today. None of the three features apply. |

### ③ Comment store

`review_comments.js` in the browser, and `DocumentCommentsController`, `DocumentComment`, `DocumentCommentXfdf` and `DocumentCommentPolicy` on the server.

> New to XFDF and author keys? Read [Review comment](#review-comment--one-annotation-one-row) first.

| Owns | Reads / receives | Produces |
|---|---|---|
| `document_comments` rows; the author check; XFDF cleaning; the limits | Single-annotation XFDF from the viewer; `current_user` | JSON `{authors: {"u4512": "Arjun Mehta"}, comments: [{xfdf}]}`; 201/204/403/422 |

**Routes**

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/documents/:document_id/document_comments.json` | `index` | `authorize document, :fund_side?` → all rows plus the authors map | 200 JSON / 403 |
| POST `/documents/:document_id/document_comments` | `create` | clean → count < 1,000 → save as the current user; an existing own row with the same `annotation_id` is updated instead | 201 / 403 / 422 `{error}` |
| PATCH `/documents/:document_id/document_comments/:annotation_id` | `update` | author only → clean → save | 204 / 403 / 422 |
| DELETE `/documents/:document_id/document_comments/:annotation_id` | `destroy` | author only → `destroy_thread`; a missing row is fine | 204 / 403 |

**Decision — what happens to a POST**

```mermaid
flowchart TD
    A["POST xfdf"] --> B{"fund_side?"}
    B -- "no" --> X1["403 'You are not<br/>allowed to view<br/>comments…'"]
    B -- "yes" --> C{"DocumentCommentXfdf<br/>valid?"}
    C -- "no" --> X2["422 with reason"]
    C -- "yes" --> D{"row with this<br/>annotation_id?"}
    D -- "mine" --> U["update xfdf → 201"]
    D -- "someone else's" --> X3["403"]
    D -- "none" --> E{"count < 1,000?"}
    E -- "no" --> X4["422 'This document<br/>already has 1,000<br/>comments.'"]
    E -- "yes" --> S["insert → 201<br/>→ alert job ④"]
```

**Component responsibilities**

| Component | Transaction | Idempotency | Retry |
|---|---|---|---|
| `create` | single insert | same `annotation_id` + same author → update | the browser does not retry; it shows an error (X19) |
| `destroy` | `destroy_thread` in one transaction | a missing row → 204 | — |

**Role → access** (`DocumentCommentPolicy`, delegating to `DocumentPolicy#fund_side?` of `record.document`)

| Action | Rule |
|---|---|
| index?, create? | `fund_side?` |
| update?, destroy? | `fund_side?` and `record.user_id == user.id` |

- `entity_id` is copied from the document on create and is `attr_readonly`. It is never taken from params.

**Worked examples:** H14–H18, E30–E36, E40–E47, X10–X19 ([business-rules §3](business-rules.md#3-review-comments-and-alerts--phase-3))

**FAQ**

| Question | Answer |
|---|---|
| Why does a POST with an existing id update instead of failing? | A double click or a retry must not create a duplicate (E40). |
| Do two people see each other's new comments live? | Only on the next open. Live updates are out of scope (proposal). |
| Why 20 KB per snippet? | A highlight with a 5,000-character note is under 8 KB. The cap bounds a load at 1,000 × 20 KB. |
| Is `contents` stored separately? | No. It lives inside the XFDF and is checked by `DocumentCommentXfdf`, so there is one source. |

### ④ Comment alert

`DocumentCommentNotificationJob` and `DocumentCommentNotifier`. These are in-app only, following the pattern of `SupportConsoleQueryFlaggedNotifier`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Choosing the recipients; one Noticed event per comment | `comment_id` | Bell entries |

```mermaid
sequenceDiagram
    participant CS as ③ DocumentComment
    participant J as DocumentCommentNotificationJob
    participant N as DocumentCommentNotifier
    CS->>J: perform_later(42)
    J->>J: reload 42 (gone → stop)
    J->>J: event exists for 42? → stop
    J->>J: [uploader] ∪ earlier commenters − author
    J->>J: keep fund_side? users
    J->>N: with(record:, entity_id:).deliver(users)
```

| Component | Queue | Retry | Idempotency |
|---|---|---|---|
| `DocumentCommentNotificationJob` | `default` | Sidekiq default | skips if a `Noticed::Event` already exists with `record: comment, type: DocumentCommentNotifier` |

**Worked examples:** H19, H20, E37–E39, E46 ([business-rules §3](business-rules.md#3-review-comments-and-alerts--phase-3))

**FAQ**

| Question | Answer |
|---|---|
| Is anyone alerted on edit or delete? | No. Only new comments and replies alert people (spec). |
| Does a deleted comment leave a stale bell entry? | No. `DocumentComment has_many :noticed_events, as: :record, dependent: :destroy`, as `Document` has. |
| Why not email? | The user chose in-app only. `email_enabled` / `whatsapp_enabled` return false, as in the pattern. |

### ⑤ Stamped copy

`stamped_copy.js`. It builds the watermarked file for Download and sets the print-time watermark.

| Owns | Reads / receives | Produces |
|---|---|---|
| The stamp layout; error handling | The loaded `Core.Document`; identity + time text; file name | A Blob download, or a thrown error |

**Stamp layout** (it matches the on-screen `setWatermark` options)

| Pass | Stamper | Text | Look |
|---|---|---|---|
| Diagonal | `e_relative_scale` 0.6, rotation 45°, centre | identity · time | grey, 30% opacity, on top, not an annotation |
| Header | `e_font_size` 6, top centre | identity · time | grey, 40% opacity |

```mermaid
sequenceDiagram
    participant V as ② pdf_controller.js
    participant S as stamped_copy.js
    participant PN as PDFNet (worker)
    V->>S: stampedCopy(doc, "Priya Shah · priya@sunrise.in · 30/11/2026 16:25")
    S->>PN: getFileData({includeAnnotations:false})
    S->>PN: PDFDoc.createFromBuffer → Stamper × 2 → saveMemoryBuffer
    alt success
        S-->>V: Blob → a[download] click
    else any error
        S-->>V: throw → #viewer_download_error shown
    end
```

**Worked examples:** H3–H6, E1, E5–E7, E10, E11, E34, X1, X2 ([business-rules §1](business-rules.md#1-personal-watermark-and-stamped-copy--phase-1))

**FAQ**

| Question | Answer |
|---|---|
| Why stamp as page content and not as an annotation? | Annotations can be deleted in any PDF editor. A stamp in the content cannot be removed in one click. |
| How long does a 200-page PDF take? | It is measured in the Phase 1 spike. The button shows a spinner until it finishes. |
| Is print stamped the same way? | Print renders the viewer pages, which carry `setWatermark`, refreshed with the print time. The spike confirms this, and a fallback is in [Risks](#risks-and-open-questions). |

### ⑥ Reading timer

`reading_timer.js`. It counts seconds on the current page while the tab is visible.

| Owns | Reads / receives | Produces |
|---|---|---|
| Pending `{page: seconds}`; the 30 s timer | `pageNumberUpdated`, `visibilitychange`, `pagehide` | POST `reads[page]`, `page_count`, `authenticity_token`, plus `document_id` or `reading_token` |

- It ticks once a second. While visible, it adds 1 to the current page.
- Every 30 s it sends with `fetch(..., { keepalive: true })`. On hide or `pagehide` it uses `navigator.sendBeacon` with `FormData`, carrying the CSRF token from the `csrf-token` meta.
- It ignores responses and never shows an error.

**Worked examples:** H7, E12, E25 ([business-rules §2](business-rules.md#2-reading-records-notice-and-activity--phase-2))

**FAQ**

| Question | Answer |
|---|---|
| Does the timer run for fund-side users? | Yes. The user chose to record everyone (E21). |
| What if the beacon is lost? | Up to 30 s of that page are lost. A total is never inflated. |

### ⑦ Reading store

`DocumentPageReadsController#create`, `DocumentPageReadRecorder`, `DocumentPageRead`, and `DocShareTokenService` (reused).

| Owns | Reads / receives | Produces |
|---|---|---|
| `document_page_reads` rows; caps; who the reader is | A reading update | 204 (always, once authorised); 403/404/422/429 |

```mermaid
flowchart TD
    A["POST /document_page_reads"] --> B{"reading_token?"}
    B -- "yes" --> C{"valid, share<br/>email_sent?"}
    C -- "no" --> X1["404, nothing<br/>recorded"]
    C -- "yes" --> D["reader = s&lt;share id&gt;<br/>document = share's"]
    B -- "no" --> E{"signed in and<br/>show? on document_id"}
    E -- "no" --> X2["403"]
    E -- "yes" --> F["reader = u&lt;user id&gt;"]
    D --> G["Recorder: ≤10 pages,<br/>≤60 s, 1..page_count"]
    F --> G
    G --> H["find_or_create_by!<br/>+ update_counters"]
```

| Component | Transaction | Idempotency | Retry |
|---|---|---|---|
| `DocumentPageReadRecorder.call(document:, reader:, page_count:, reads:)` | one per page row | not idempotent by design (each update adds); the browser never resends | `RecordNotUnique` → reload the row once |

**Worked examples:** H7, H8, H13, E13–E20, E24, E26–E28, X3–X7 ([business-rules §2](business-rules.md#2-reading-records-notice-and-activity--phase-2))

**FAQ**

| Question | Answer |
|---|---|
| Why does a signed-in update use `show?` and not `fund_side?`? | Everyone who can view is recorded (D11). |
| Why 204 when every page was dropped? | The browser has nothing to do with the answer, and it does not tell a prober which rule fired. |
| Why does a deleted share keep its rows? | The rows are history. The reader shows as "Removed link" (E28). |

### ⑧ Reading activity

`DocumentPageReadsController#index` and `#pages`, the `document_page_reads/_index` and `_pages` partials, and the gate in `documents/_document_details`.

| Owns | Reads / receives | Produces |
|---|---|---|
| The summary query; the per-reader page list | `document_id`, `reader_key`, `page` (pagy) | The `reading_activity` frame and the pages frame |

**Routes**

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/document_page_reads?document_id=` | `index` | `authorize document, :fund_side?` → `DocumentPageRead.summary_for(document)`, paged 25 | turbo frame HTML / 403 |
| GET `/document_page_reads/pages?document_id=&reader_key=` | `pages` | same check → rows for that reader, plus the unopened pages up to `page_count` | turbo frame HTML / 403 |

**Columns** (from the approved mock 3)

| Column | Source |
|---|---|
| Reader | `user.full_name`, or `doc_share.email`, or "Removed link" / "Removed user" |
| Firm | `user.entity.name`; "—" for links |
| Kind | Staff (`user.entity_id` in the document's firms) · Emailed link (`s…`) · LP (anyone else, see the tooltip) |
| Pages read | count of pages with `seconds > 0` and ≤ the latest `page_count`, "n of N" |
| Opens | `viewed_bies.count` (users) or `doc_shares.view_count` (links) |
| Time spent | `sum(seconds)` as m:ss, like the per-page times ("14:00", "0:04") |
| Last read | `max(last_read_at)` via `l(…)` |

**Worked examples:** H9, E20, E21, E23, E24, X8, X9 ([business-rules §2](business-rules.md#2-reading-records-notice-and-activity--phase-2))

**FAQ**

| Question | Answer |
|---|---|
| Why "LP" for another firm's staff? | The approved mock labels it LP. Its column tooltip reads "LP = anyone outside your firm who opened it, e.g. an investor, an advisor or another firm". |
| Can Meera export it? | No. That is not asked for (YAGNI). |
| Does the Opens list change? | No. It is still `viewed_bies/_index`. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Policies {
        class DocumentPolicy {
            <<Policy>>
            +fund_side?() bool
        }
        class DocumentCommentPolicy {
            <<Policy>>
            +index?() bool
            +create?() bool
            +update?() bool
            +destroy?() bool
        }
        class DocumentPageReadPolicy {
            <<Policy>>
            +create?() bool
            +index?() bool
        }
    }
    namespace Comments {
        class DocumentComment {
            <<Model>>
            +document
            +user
            +destroy_thread()
        }
        class DocumentCommentXfdf {
            <<Service>>
            +call(xfdf, annotation_id, author_key) Result
        }
        class DocumentCommentsController {
            <<Controller>>
            +index()
            +create()
            +update()
            +destroy()
        }
        class DocumentCommentNotificationJob {
            <<Job>>
            +perform(comment_id)
        }
        class DocumentCommentNotifier {
            <<Notifier>>
            +message()
            +url()
        }
    }
    namespace Reading {
        class DocumentPageRead {
            <<Model>>
            +summary_for(document)$ Relation
        }
        class DocumentPageReadRecorder {
            <<Service>>
            +call(document, reader, page_count, reads)$
        }
        class DocumentPageReadsController {
            <<Controller>>
            +create()
            +index()
            +pages()
        }
    }
    namespace Viewer {
        class DocumentViewerHelper {
            <<Helper>>
            +pdf_viewer_values(document, doc_share) Hash
            +viewer_watermark_identity(user, doc_share) String
        }
        class Document {
            <<Model>>
            +document_comments
            +document_page_reads
        }
    }
    DocumentCommentsController --> DocumentCommentXfdf
    DocumentCommentsController --> DocumentComment
    DocumentComment --> DocumentCommentNotificationJob
    DocumentCommentNotificationJob --> DocumentCommentNotifier
    DocumentCommentPolicy --> DocumentPolicy
    DocumentPageReadPolicy --> DocumentPolicy
    DocumentPageReadsController --> DocumentPageReadRecorder
    DocumentPageReadRecorder --> DocumentPageRead
    Document "1" --> "*" DocumentComment
    Document "1" --> "*" DocumentPageRead
    DocumentViewerHelper --> DocumentPolicy
```

### Data model and schema changes

```mermaid
erDiagram
    entities ||--o{ document_comments : "owns"
    documents ||--o{ document_comments : "has"
    users ||--o{ document_comments : "writes"
    entities ||--o{ document_page_reads : "owns"
    documents ||--o{ document_page_reads : "has"
    users |o--o{ document_page_reads : "reads as"
    doc_shares |o--o{ document_page_reads : "reads as"
    document_comments {
        bigint id PK
        bigint entity_id FK "documents.entity_id, readonly"
        bigint document_id FK
        bigint user_id FK "author"
        string annotation_id "WebViewer Id, max 64"
        string in_reply_to "parent annotation_id, null for root"
        integer page_number "1-based"
        text xfdf "cleaned single-annotation XFDF"
        datetime created_at
        datetime updated_at
    }
    document_page_reads {
        bigint id PK
        bigint entity_id FK "documents.entity_id"
        bigint document_id FK
        string reader_key "u123 or s45"
        bigint user_id "null for links"
        bigint doc_share_id "null for users"
        integer page_number "1-based"
        integer seconds "running total"
        integer page_count "latest reported"
        datetime last_read_at
        datetime created_at
        datetime updated_at
    }
    documents {
        bigint id PK
        bigint entity_id
        bigint user_id "uploader"
    }
```

**Indexes:**
- `document_comments`: unique (document_id, annotation_id); (document_id, in_reply_to); (user_id); (entity_id).
- `document_page_reads`: unique (document_id, reader_key, page_number); (document_id, last_read_at); (user_id); (doc_share_id); (entity_id).

**Schema changes**

**`document_comments`** (new): stores each fund-side highlight, note or reply as its own row, so the author can be checked and each comment alerted on.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` | Added: bigint, FK, not null | Tenant scoping; copied from the document, `attr_readonly` |
| `document_id` | Added: bigint, FK, not null | The document the comment is on; deleted with it |
| `user_id` | Added: bigint, FK, not null | The author; drives the author-only rule and the `u<id>` key |
| `annotation_id` | Added: string(64), not null | WebViewer's annotation `Id`, used as the route param and to match updates |
| `in_reply_to` | Added: string(64), null | Threads replies; `destroy_thread` uses it |
| `page_number` | Added: integer, not null | "(page 4)" in the alert, without parsing the XFDF again |
| `xfdf` | Added: text, not null | The cleaned XFDF the viewer imports |
| `created_at`, `updated_at` | Added | Time shown in the panel (WebViewer reads the XFDF date) and auditing |
| unique (document_id, annotation_id) | Added | Makes create idempotent; finds the row on PATCH/DELETE |
| (document_id, in_reply_to) | Added | Thread delete without a scan |
| (user_id), (entity_id) | Added | FK lookups; deleting user/entity |

**`document_page_reads`** (new): one running total of seconds per reader per page, so reading activity is a single grouped query.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` | Added: bigint, FK, not null | Tenant scoping; copied from the document |
| `document_id` | Added: bigint, FK, not null | The document read; deleted with it |
| `reader_key` | Added: string(24), not null | One owner across users and links; makes the unique index work (D10) |
| `user_id` | Added: bigint, null, no FK | Name, firm and kind for signed-in readers; the row survives a removed user |
| `doc_share_id` | Added: bigint, null, no FK | Email for link readers; the row survives a deleted share (E28) |
| `page_number` | Added: integer, not null | The page |
| `seconds` | Added: integer, not null, default 0 | Running total, increased by `update_counters` |
| `page_count` | Added: integer, not null | The latest page count the viewer reported, for "n of N" (D13) |
| `last_read_at` | Added: datetime, not null | "Last read" and sorting |
| `created_at`, `updated_at` | Added | Rails timestamps |
| unique (document_id, reader_key, page_number) | Added | One row per reader per page; serves the GROUP BY reader_key |
| (document_id, last_read_at) | Added | Sorting newest first |
| (user_id), (doc_share_id), (entity_id) | Added | Lookups |

**Changes to existing models** (flagged for approval; each is additive only):
- `Document`: add `has_many :document_comments, dependent: :destroy` (destroy, so their Noticed events go too) and `has_many :document_page_reads, dependent: :delete_all`. No column changes.
- `DocumentPolicy`: add `fund_side?`. No existing method changes.
- `documents/_document_details.html.erb`: the Viewed By pill and pane gate changes from `document.entity_id == current_user&.entity_id` to `policy(document).fund_side?` (D1).
- `documents/_pdf.html.erb`: the `#viewer_watermark` value changes from `current_user.entity.name` to the identity; add the notice, the Stimulus values and `#viewer_download_error`.
- `pdf_controller.js`: as in card ②.
- `config/initializers/rack_attack.rb`: add one throttle.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `data-pdf-{fund-side,comments-url,author-key,reading-url,reading-document-id,reading-token,firm-name}-value`; `#viewer_watermark` = identity | Server → browser only; the browser never decides fund-side |
| ② → ③ | POST/PATCH `xfdf` (one annotation) + `annotation_id`; DELETE by `annotation_id`; header `X-CSRF-Token` | Browser proposes; the server cleans, rewrites the author, and may refuse |
| ③ → ② | `{authors: {key: name}, comments: [{annotation_id, xfdf}]}` | Server output only; imported with `importAnnotations` |
| ③ → ④ | `DocumentCommentNotificationJob.perform_later(comment.id)` in `after_create_commit` | An id only; the job reloads |
| ② → ⑤ | `stampedCopy({ documentViewer, PDFNet, text, filename })` → Promise | Rejects on any error; the caller shows the message |
| ② → ⑥ | `startReadingTimer({ documentViewer, url, documentId \| token, pageCount })` | Fire-and-forget |
| ⑥ → ⑦ | FormData `reads[<page>]=<seconds>`, `page_count`, `document_id` or `reading_token`, `authenticity_token` | Values are untrusted; the server caps them |
| ⑦ → ⑧ | `DocumentPageRead.summary_for(document)` → rows `reader_key, user_id, doc_share_id, pages_read, total_seconds, last_read_at` | Read-only |

### Cross-cutting concerns

#### Transactions and queries

- **Comment create:** one insert plus a count, with no transaction needed. The alert is queued in `after_create_commit`, so a rolled-back insert never alerts.
- **Comment delete:** `destroy_thread` runs in one transaction (the root plus replies, and their noticed events).
- **Reading update:** each page row is its own atomic `UPDATE … SET seconds = seconds + n`. There is no cross-page transaction, so a partial update loses at most one batch.
- **Reading activity:** one `GROUP BY reader_key` with `SUM`/`MAX`/`COUNT(CASE…)`, then `User.includes(:entity).where(id:)` and `DocShare.where(id:)` for the shown page of rows.
- No query touches `account_entries` or other large tables. `documents` is read by primary key only.

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| Stamping throws | The reader | `#viewer_download_error` alert | `console.error` keeps the cause; nothing is sent to the server |
| Comment save fails (network or 5xx) | The author | WebViewer `UI.displayErrorMessage` | "Your comment could not be saved. Reload the document and try again." |
| Comment 403/422 | The author | same | The server's `error` text |
| Reading update refused | No one | — | Dropped silently (D11) |
| Notification job error | Developers | Sidekiq retry, then the existing error reporting | Idempotent on retry |
| Throttle hit | Ops | existing `SecurityMetrics.event(:throttled)` | `page_reads/ip` |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All new Ruby lives in `app/packs/core/documents`; no new cross-pack calls (users and notifications are already its dependencies) | documents pack layout | ③④⑦⑧ |
| 2 | Thin controllers, skinny models | Controllers authorize, load and render; XFDF cleaning and reading caps are services with `.call`; models hold associations, validations and `summary_for` | `DocShareTokenService`, `DocumentPolicy.ids_user_can_open` | `DocumentCommentXfdf`, `DocumentPageReadRecorder` |
| 3 | Single responsibility, deep modules | Each JS module has one entry function; the controller only wires them | the quick-win methods on this branch | `custom/pdf_viewer/*` |
| 4 | Reuse before you add | `belongs_to_entity?`, `DocShareTokenService`, the Noticed in-app pattern, `formatLocaleDateTime`, `layouts/loading`, the lazy-frame tab pattern, WebViewer's own Comments panel; changes to `Document` are flagged above | `SupportConsoleQueryFlaggedNotifier`, `funds/_owner_fund_details` | ①④⑧ |
| 5 | Configuration as data | Not needed. No per-firm switch was asked for ("nothing new needs switching on") | — | — |
| 6 | Explicit state machines | Not needed. No status column: a comment exists or not; download and timer states are UI-only (drawn in Lifecycles) | — | — |
| 7 | Append-only audit records | Not needed. Comments are user content that the author edits; reading rows are totals. The XFDF keeps its own modified date | — | — |
| 8 | Background work | Alert recipients in `DocumentCommentNotificationJob` (idempotent). Stamping runs in the reader's browser, not a request | Noticed delivery jobs | ④ |
| 9 | Notifications | One Noticed notifier; recipients decided in one place (the job); in-app only, not customisable | `SupportConsoleQueryFlaggedNotifier` | ④ |
| 10 | UI | Turbo lazy frames; Stimulus values; WebViewer's built-in panels; existing Bootstrap classes, no new CSS | `viewed_bies/_index`, `#viewer_resume_bar` | ①②⑧ |
| 11 | Queries and data | Grouped SQL for totals, `update_counters`, no Ransack (no filters), no money | `group(...).count` pattern | ⑦⑧ |
| 12 | AI | Not needed. No AI in this change | — | — |
| 13 | Rollout | Three phases, each shippable alone (D16); no per-entity flag needed | — | tasks.md |
| 14 | YAGNI / DRY | No export, no live sync, no per-firm settings; one `fund_side?`; one stamp function for Download and the header button | — | — |

#### Performance

- **Volume:**
  - Comments: tens per document; hard cap 1,000.
  - Reading rows: readers × pages. For example, 200 LPs × 12 pages = 2,400 rows per document.
  - Reading updates: about 2 per minute per open viewer.
- **Inline vs background:**
  - Stamping and timing run in the browser.
  - The server does tiny writes per request.
  - Alerts run in a job.
- **Large tables:** none touched. `documents` is read by id only, and no column is added (D13).

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided | Asserted in |
|---|---|---|---|---|---|
| Document page (`documents#show`) | 1 document | today's count + ≤ 3 (one `fund_side?`) | `fund_side?` computed once in the helper and reused by the partials | none per row | H10 |
| Share page (`doc_shares#view`) | 1 document | today's count + 0 | token generation needs no query | — | H11 |
| Comments JSON (`index`) | up to 1,000 comments | ≤ 6 | one `pluck(:annotation_id, :xfdf, :user_id)`; one `User.where(id:).pluck(:id, :first_name, :last_name)` | author name per comment → one map | H15 (50 comments) |
| Comment create / update / delete | 1 (+ thread on delete) | ≤ 10 | one count; thread delete by `in_reply_to` | — | H14, H18 |
| Reading update (`create`) | ≤ 10 pages | ≤ 4 + 2 per page, so ≤ 24 at the 10-page cap | — | — | H7, E17 |
| Reading activity frame | 25 readers per page | ≤ 8 | one grouped summary; `User.includes(:entity)`; one `DocShare.where(id:)`; one pagy count | firm/kind per row → preloaded | H9 (30 readers) |
| Pages frame | ≤ 2,000 pages | ≤ 5 | one `where(reader_key:)` | — | H9 |
| `DocumentCommentNotificationJob` | ≤ 25 recipients | ≤ 6 + 3 per recipient | recipient ids in one `distinct.pluck(:user_id)` (with `unscope(:order)`) | — | E37 |

- The job's per-recipient `fund_side?` is bounded: recipients are capped at 25, the earliest commenters first. It is the one place a policy check runs in a loop, and it runs outside the request.
- Each phase gate runs its features with `PROSOPITE=1` and fixes any N+1 in the change's code and in the code its pages call.
- A new `DISTINCT` (recipient ids) is checked on the dev MySQL (SQLite hides ordering errors).

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Every new action calls `authorize`: comments → `DocumentCommentPolicy` (delegates to `DocumentPolicy#fund_side?`); reading → `DocumentPageReadPolicy` (delegates to `show?` / `fund_side?`). The document is loaded as `set_document` loads it (`Document.find` then authorize), because `show?` is the full rule and no scope expresses it. Comments are loaded through `@document.document_comments` | ③⑦⑧ | X3, X8–X12 |
| 2 | Tenant isolation | `entity_id` is copied from the document and `attr_readonly`; `fund_side?` uses `belongs_to_entity?`; a link token picks its own document and ignores `document_id` | ①③⑦ | X5, X9, X11 |
| 3 | Mass assignment | No `params.permit` into models: the controller passes the XFDF string to `DocumentCommentXfdf`, and the recorder gets typed integers. `user_id`, `entity_id` and `document_id` come from the server | ③⑦ | X16 |
| 4 | No code from data | No `send`/`constantize`; XFDF element names are checked against an allowlist (`highlight`, `text`) | `DocumentCommentXfdf` | X14 |
| 5 | Injection | Bound params only; Nokogiri XML with `nonet`, no DTD load or entity substitution; the stored XFDF is re-serialised; nothing is `html_safe` | `DocumentCommentXfdf` | X18, E43 |
| 6 | Background jobs | The job takes `comment_id`, reloads it and re-checks `fund_side?` per recipient at run time | ④ | E39, E46 |
| 7 | Files and documents | Stored files are untouched. The stamped copy is built from the file the reader already has. XFDF size is capped at 20 KB | ⑤③ | E11, X17 |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | The reading token has its own purpose (`doc_share_reading`) and a 12-hour expiry, and cannot open the document; no redirects | ①⑦ | X4, E26 |
| 10 | Rate limiting and cost | rack-attack `page_reads/ip` 30/min; comment count cap 1,000 | ⑦③ | X7, E36 |
| 11 | Audit and logging | Comments carry their author and timestamps; no PII is logged by the new code; the reading token is not logged (filter `reading_token`) | ③⑦ | Brakeman + log check in QA |
| 12 | Verification | Brakeman and bundler-audit clean; `features/security/document_viewer_isolation.feature` covers each new action: other firm refused, owner allowed, direct request refused | all | X3, X5, X8–X13 |
| 13 | Stored paths and merge fields | N/A — no user-saved paths or merge fields | — | — |
| 14 | File names from data | The download name comes from `document.name_with_extension` (server) with the extension swapped for `.pdf`; it is a browser download, not a server path | ⑤ | H3 |
| 15 | Hosts and URLs | All URLs come from route helpers; no server-side fetch | ① | — |
| 16 | Enforce at the endpoint, not the button | The hidden tools match a 403 at `DocumentCommentsController`; the hidden Viewed by tab matches a 403 at `DocumentPageReadsController#index/#pages` | ③⑧ | X10, X8 |
| 17 | Impersonation | Support signed in as a client acts as that user, so comments are authored as the impersonated user with `support_user_id` in the session. No new tokens or credentials | ③ | — (no new credential) |
| 18 | Second person on money | N/A — no money | — | — |
| 19 | Verification flags | N/A — no verified/approved fields | — | — |
| 20 | Security events | N/A — no role, credential or export change. Reading stats are a view, not an export | — | — |
| 21 | PII and secrets | New personal data: reading behaviour (who read what). Not secret; visible only to the owning firm; disclosed to outside readers by the notice. The new tables hold ids only (no names or emails), so `DevPiiScrubber` needs no change. `reading_token` is added to `filter_parameters` | ⑦⑧ | H10, H11 |
| 22 | Emails that carry access | N/A — no email is sent (in-app only) | ④ | — |
| 23 | Front end | Names go to WebViewer as text (watermark canvas, the display-author map, which React escapes); `textContent` for the error alert; no CDN scripts added | ②⑤ | E6, E43 |
| 24 | Inbound and switch-on | N/A — no inbound mail or webhook; no protection behind a flag | — | — |

### Worked examples

Every H/E/X row lives in [business-rules.md](business-rules.md), with the shared setup, the happy path, the edge and error cases, and the spec scenario and feature for each. There are four feature files and 86 rows:
- §1 Personal watermark and stamped copy: H1–H6, E1–E11, X1–X2.
- §2 Reading records, notice and activity: H7–H13, E12–E29, X3–X9.
- §3 Review comments and alerts: H14–H20, E30–E47, X10–X19.

The cards above cite these IDs, and the QA checklist and tasks reuse them.

### Testing

- Cucumber only. There are four feature files:
  - `features/documents/viewer_personal_watermark.feature`
  - `features/documents/viewer_reading_stats.feature`
  - `features/documents/viewer_review_comments.feature`
  - `features/security/document_viewer_isolation.feature`
- A new `features/step_definitions/pdf_viewer_steps.rb` waits for the WebViewer instance (`documentLoaded`), drives it through `page.evaluate_script` on the controller's `viewer_instance`, captures downloads through the Playwright download event, and reads the stamped text with `pdf-reader`.
- Server-only rows (policies, caps, JSON, frames) call the endpoints directly with `page.driver` requests or Rack::Test.
- Every scenario carries `# <ID> — <path>: …`. Code comments name the IDs of the paths they implement.

### Risks and open questions

- The OEM licence may not cover `PDFNet.Stamper`, which would put a trial watermark on downloads.
  - → The first task of Phase 1 is a spike: stamp a 12-page PDF on dev with the production key and check the output in Acrobat. If it fails, stop and raise it with the user before building on it.
- The printed pages might not include the `setWatermark` text.
  - → The Phase 1 spike prints to PDF and checks.
  - → Fallback: print a stamped copy instead (`saveMemoryBuffer` → Blob URL in a hidden iframe → `print()`).
- Large PDFs (200+ pages, 50 MB) may be slow or run out of memory when stamped in the browser.
  - → The spike measures it.
  - → A spinner is shown.
  - → If a size limit is needed, the button shows "Too large to stamp here — contact <firm>" rather than an unstamped file.
- Stored-file routes stay unstamped: the list icon, the 7-day email links, bulk zips, `viewer_link` in the page source, and the conversion-failure fallback (D5).
  - → Listed in the proposal's Does NOT Cover. The follow-up is short-lived file links.
- Privacy and law (DPDP and others) on tracking LPs.
  - → The notice on every outside view.
  - → Data visible to the owning firm only.
  - → Rows deleted with the document.
  - → The proposal flags it for the business.
- Reading time includes idle time with the tab in front.
  - → Stated in the proposal FAQ. No idle detection (YAGNI).
- A WebViewer upgrade could change the XFDF.
  - → XFDF is a standard. Snippets are imported through the public `importAnnotations`.
- Replacing a file shifts page numbers under old comments.
  - → Accepted (proposal behaviour rule).

| # | Open question | Current thinking | Status |
|---|---|---|---|
| — | None | All decisions were resolved with the user (proposal Resolved Design Decisions 1–8 and the mock approval, 30/11/2026) | — |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| viewer-qa-staging | staging_in | Run [qa-checklist.md](qa-checklist.md) sections 1–3 on a 12-page PDF and a Word document, as an employee, an LP and a share-link reader | Only a real browser shows the stamp, the print and the timer | Every QA row ticked |
| viewer-licence-check | production | Open any PDF with Download on, download it, and open the file in a desktop PDF reader | Confirms the production licence stamps without a trial mark (risk 1) | The file shows the reader's watermark and no "trial" text, in each region separately |
| viewer-cs-note | production | CS tells client firms that LPs now see "Your reading activity on this document is visible to <firm>." and that downloads carry the reader's name | Clients may get LP questions about the notice | The note is sent to the region's active clients |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | The Part 1 picture, then [D3](#d3-stamp-in-the-browser-with-pdfnet), [D7](#d7-the-server-cleans-and-rewrites-the-xfdf) and [D10](#d10-running-totals-with-a-reader-key), then the security table. |
| Do migrations need a manual step? | No. They are two new tables, run by the normal deploy. |
| What if the licence check fails in production? | Revert Phase 1's download wiring (the viewer goes back to its unstamped download). Comments and reading do not depend on it. |
| Why no business-rules rows for the query budgets? | Each budget is asserted inside an existing row's scenario (the "Asserted in" column), so no scenario lacks an H/E/X row. |
