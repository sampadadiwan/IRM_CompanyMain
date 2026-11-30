# Document Viewer: Review Comments, Personal Watermark, Reading Stats — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- **Fund teams review documents outside CapHive.** A draft capital call notice or Limited Partnership Agreement (LPA) is opened in the viewer, then discussed over email or chat ("page 4, the fee figure looks wrong"). The viewer shows a comments button, but it is switched off and always empty.
- **The watermark does not travel with the file.** Today the viewer paints the reader's *organisation name* on screen only. The document settings already promise that downloads are watermarked ("Original format — no PDF conversion or watermark" implies the opposite for everything else), yet a PDF saved with **Download** carries no watermark at all. A leaked copy cannot be traced to a person.
- **Fund managers cannot tell whether a document was actually read.** The **Viewed by** tab shows *that* someone opened the document, not whether they got past page 1 of a 12-page LPA.
- **Why now:** the quick viewer fixes on this branch (full-screen button, outline panel, resume reading) made the viewer the main way documents are read; these three gaps are the next most-asked-for.

---

## What Changes

- **A. Review comments (fund-side only).** Fund staff can highlight text and add sticky-note comments on a document, and reply to each other. Comments are saved and seen by every fund-side colleague who opens the document. LPs and emailed-link readers never see them.
- **B. Personal watermark, burned into downloads.** The watermark names the *person* reading (name, email, date and time) instead of their organisation, and the same text is stamped into the PDF produced by the viewer's **Download** and **Print**.
- **C. Reading stats.** For every reader the fund manager sees which pages were opened and for how long. LPs and emailed-link readers are told, in the viewer, that their reading activity is visible to the fund manager.

### Key concepts

```mermaid
flowchart LR
    D["Document<br/>(e.g. LPA, 12 pages)"]
    FS["Fund-side user<br/>(staff of the firm that owns the document)"]
    LP["Outside reader<br/>(LP, or emailed-link reader)"]
    C["Review comment<br/>(highlight / sticky note / reply)"]
    W["Personal watermark<br/>(name · email · date-time)"]
    R["Reading record<br/>(page, time spent)"]
    FS -- "adds / sees" --> C
    C -- "pinned to a page of" --> D
    FS -- "reads" --> D
    LP -- "reads" --> D
    D -- "every reader's view &<br/>download carries" --> W
    FS -- "reading creates" --> R
    LP -- "reading creates" --> R
    R -- "shown to" --> FS
```

| Concept | What it means for you | Example |
|---|---|---|
| Fund-side user | Staff of the firm that uploaded the document | Meera (CFO) and Arjun (analyst) at Golden Capital |
| Outside reader | Anyone else allowed to read it: an LP, or someone emailed a view-only link | Priya Shah (LP); legal@abc-law.com (link) |
| Review comment | A highlight or sticky note pinned to a spot on a page, with replies | Arjun on page 4: "Fee should be 2%, not 2.5%" |
| Personal watermark | Faint text across each page naming who is reading and when | "Priya Shah · priya@sunrise.in · 30/11/2026 16:10" |
| Burned-in | The watermark is part of the downloaded file, not just drawn on screen | The saved PDF still shows Priya's name when opened in any PDF reader |
| Reading record | Which pages a reader opened and how long each was on screen | Priya: pages 1–9 of 12, 14:00, longest on page 6 (4:10) |
| Reading notice | A one-line note in the viewer telling outside readers their reading is visible | "Your reading activity on this document is visible to Golden Capital." |

**Review comment — rules**
- **What:** a highlight, sticky note or reply, saved against one document.
- **Why:** keeps the review conversation on the page it is about.
- **Does NOT cover:** editing the document text; sending comments to LPs; comments in downloads or prints.
- **Example:** Meera replies "Fixed in v2" under Arjun's note; Arjun sees the reply the next time he opens the document.

**Reading record — rules**
- **What:** for each reader and page, the total seconds the page was on screen while the browser tab was in front.
- **Why:** shows whether a document was actually read, not just opened.
- **Does NOT cover:** what the reader did outside CapHive (a downloaded copy is not tracked); alerts when someone reads.
- **Example:** the 12-page LPA shows "Priya Shah — 9 of 12 pages · 14:00 · last read 30/11/2026 16:24".

### Flow Diagram

**Reviewing a draft document — before:** the discussion happens outside CapHive.

```mermaid
flowchart LR
    A["Arjun opens the draft LPA"] --> B["Emails Meera: 'page 4, fee %'"]:::manual
    B --> C["Meera finds page 4 herself"]:::manual
    C --> D["Fixes and re-uploads"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
```

**Reviewing a draft document — after:** the comment is on the page.

```mermaid
flowchart LR
    A["Arjun opens the draft LPA"] --> B["Highlights the fee on page 4,<br/>adds a note"]:::new
    B --> C["Meera opens the LPA,<br/>sees the note on page 4"]:::new
    C --> D["Fixes, replies 'Fixed in v2'"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
```

**Downloading a document — before:** the saved file has no watermark.

```mermaid
flowchart LR
    A["Priya opens the LPA"] --> B["Sees 'Sunrise Family Office'<br/>on screen only"] --> C["Clicks Download"] --> D["PDF with NO watermark"]:::manual
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
```

**Downloading a document — after:** the saved file names the reader.

```mermaid
flowchart LR
    A["Priya opens the LPA"] --> B["Sees 'Priya Shah · priya@sunrise.in ·<br/>30/11/2026 16:10' on screen"]:::new --> C["Clicks Download"] --> D["PDF stamped with the same text,<br/>download time"]:::new
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
```

**Checking who read a document — before / after.**

```mermaid
flowchart LR
    A["Meera opens Viewed by tab"] --> B["'Priya Shah — opened 3 times'"] --> C{"Did she read<br/>the fee clause?"}
    C --> D["Unknown — has to ask"]:::manual
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
```

```mermaid
flowchart LR
    A["Meera opens Viewed by tab"] --> B["Reading activity:<br/>'Priya — 9 of 12 pages · 14:00'"]:::new --> C["Expands Priya's row:<br/>page 6 (waterfall) 4:10"]:::new
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | CFO, Golden Capital (fund-side, can upload) | Uploads the LPA, reads comments, checks reading stats |
| Arjun | Analyst, Golden Capital (fund-side) | Reviews the draft and comments |
| Priya Shah | LP, Sunrise Family Office | Reads and downloads the final LPA |
| legal@abc-law.com | Outside counsel, emailed a view-only link | Reads the LPA through the link |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["LPA uploaded to Ledger Showcase Fund<br/>Download allowed · shared with LPs"]
    end
    subgraph PA["Part A — internal review (each draft)"]
        A1["A1 Arjun opens the LPA"] --> A2["A2 Highlights page 4, adds a note"]
        A2 --> A3["A3 Meera gets an in-app notification"]
        A3 --> A4["A4 Meera opens, sees the note, replies"]
        A4 --> A5{"A5 Draft OK?"}
        A5 -- "no — fix & re-upload" --> A1
    end
    subgraph PB["Part B — outside readers (every time)"]
        B1["B1 Priya opens the LPA"] --> B2["B2 Sees her own name watermarked<br/>+ reading notice"]
        B2 --> B3["B3 Reads pages 1–9"]
        B3 --> B4{"B4 Downloads?"}
        B4 -- "yes" --> B5["B5 Saved PDF carries her watermark"]
        B6["B6 Counsel opens the emailed link<br/>— watermark shows the link's email"]
    end
    subgraph PC["Part C — fund manager checks reading (any time)"]
        C1["C1 Meera opens Viewed by tab"] --> C2["C2 Reading activity table:<br/>pages read, time, last read"]
        C2 --> C3["C3 Expands Priya: time per page"]
    end
    P0 --> A1
    A5 -- "yes — share with LPs" --> B1
    A5 -- "yes" --> B6
    B3 --> C1
    classDef review fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef check fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2,A3,A4,A5 review
    class B1,B2,B3,B4,B5,B6 every
    class C1,C2,C3 check
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| A PDF or Office document in CapHive | The viewer only opens uploaded files | Documents › Upload (exists today) |
| "Original format" left **off** on the document | With it on, the file is downloaded as uploaded — no viewer, no watermark (unchanged) | Document › Edit |
| "Download" / "Print" allowed on the document | Without them the buttons stay hidden (unchanged) | Document › Edit |
| Readers given access | LPs through the fund; outside counsel through an emailed link | Fund access rights / Share by email (exists today) |

Nothing new needs switching on — all three features apply to every document opened in the viewer.

### Part A — internal review (each draft)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Arjun | Documents › LPA | Opens the document | Loads the viewer with the **Comment** tools (fund-side only) and any saved comments | Toolbar shows Highlight, Note and the Comments panel button |
| A2 | Arjun | Viewer › Highlight | Selects "2.5% management fee" on page 4, types "Should be 2%" | Saves the comment against the document, under Arjun's name | Yellow highlight on page 4; note in the Comments panel |
| A3 | System | — | — | Sends an in-app notification to the document's uploader (Meera) and anyone who commented before | Meera's bell: "Arjun commented on LPA – Ledger Showcase Fund (page 4)" |
| A4 | Meera | Notification › LPA | Opens, clicks the note, replies "Fixed in v2" | Saves the reply under Meera's name | Reply threaded under Arjun's note |
| A5 | Meera | — | Decides the draft is final | — | — |
| — | Priya (LP) | Same document | Opens it | Comment tools and saved comments are **not** loaded for outside readers | No highlight, no Comments button |

### Part B — outside readers (every time)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Priya | Investor portal › Documents › LPA | Opens the document | Builds the watermark from Priya's name, email and the current date-time | Viewer loads |
| B2 | Priya | Viewer | — | Shows the watermark and the reading notice | Diagonal "Priya Shah · priya@sunrise.in · 30/11/2026 16:10"; note above the viewer |
| B3 | Priya | Viewer | Scrolls to page 9 over 14 minutes | Records time per page while the tab is in front | Nothing extra |
| B4–B5 | Priya | Page header › **Download** | Downloads | Stamps the watermark (with the *download* time) into a copy and saves it | `LPA - Ledger Showcase Fund.pdf`, stamped on every page |
| B5′ | Priya | Viewer › gear › **Print** | Prints | Prints with the watermark on every page | Printed pages carry her name |
| B6 | Counsel | Emailed link | Opens | Watermark uses the link's email address | "legal@abc-law.com · 30/11/2026 17:02" + reading notice |

### Part C — fund manager checks reading (any time)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Meera | Documents › LPA › **Viewed by** tab | Opens the tab | Sums each reader's reading records | "Reading activity" table above the existing opens list |
| C2 | Meera | Viewed by › Reading activity | Reads the table | — | One row per reader: pages read, total time, last read |
| C3 | Meera | Reading activity › Priya › **Pages** | Expands the row | Lists time per page | Page 6 — 4:10 (longest) |

### What you see

**Priya's viewer (outside reader):**

```
┌ Viewing: LPA – Ledger Showcase Fund ─────────────────────────────────────┐
│ ⓘ Your reading activity on this document is visible to Golden Capital.  │
│ [≡] [−] 100% [+]                                         [🔍] [⛶] [⚙]   │
│ ┌──────────────────────────────────────────────────────────────────────┐ │
│ │         Priya Shah · priya@sunrise.in · 30/11/2026 16:10 (header)   │ │
│ │  7. Management Fee                                                   │ │
│ │  7.1 The Manager shall receive a fee of 2% per annum ...             │ │
│ │                  ⟋ Priya Shah · priya@sunrise.in · 30/11/2026 16:10 │ │
│ └──────────────────────────────────────────────────────────────────────┘ │
└──────────────────────────────────────────────────────────────────────────┘
```

**Arjun's viewer (fund-side):** the same, without the reading notice, plus comment tools:

```
│ [≡] [−] 100% [+]  [🖍 Highlight] [🗒 Note]          [🔍] [💬] [⛶] [⚙] │
│   ...the Manager shall receive ▓2.5%▓ of commitments...   ┌─ Comments ──────────┐
│                                                           │ Arjun · p.4 · 16:05 │
│                                                           │ "Should be 2%"      │
│                                                           │  ↳ Meera · 16:20    │
│                                                           │    "Fixed in v2"    │
│                                                           └─────────────────────┘
```

**Meera's Viewed by tab — Reading activity** (12-page LPA):

```
Reading activity  ⓘ Pages opened and time on screen, per reader. Readers are told this is recorded.
┌──────────────────────┬──────────────┬────────────┬───────────────────┬────────┐
│ Reader               │ Pages read   │ Time spent │ Last read         │        │
├──────────────────────┼──────────────┼────────────┼───────────────────┼────────┤
│ Priya Shah (LP)      │ 9 of 12      │ 14:00      │ 30/11/2026 16:24 │ [Pages]│
│ legal@abc-law.com    │ 12 of 12     │ 41:00      │ 30/11/2026 17:43 │ [Pages]│
│ Arjun (Golden Cap.)  │ 5 of 12      │ 6:00       │ 30/11/2026 16:06 │ [Pages]│
└──────────────────────┴──────────────┴────────────┴───────────────────┴────────┘
 Priya — time per page (pages 1–9 read; 10–12 never opened)
   p1 0:40  p2 1:05  p3 1:10  p4 2:00  p5 1:30  p6 4:10  p7 1:45  p8 0:55  p9 0:45
   40+65+70+120+90+250+105+55+45 s = 840 s = 14:00  ✓ matches "14:00"
```

- **"Pages read"** = pages with any recorded time ÷ the document's page count.
- **"Time spent"** = the sum of that reader's per-page times, shown as minutes:seconds, like each page's time.

### What goes wrong

- **An LP tries to load comments directly.** Priya's browser asks CapHive for the LPA's comments (e.g. by editing the page). CapHive refuses: "You are not allowed to view comments on this document." Nothing is shown; fund-side comments never reach outside readers.
- **The stamping fails on a damaged PDF.** Priya clicks **Download** and the file cannot be stamped. The download is **not** given out unstamped. She sees "This document could not be prepared for download. Please contact Golden Capital." Fix: Meera re-uploads a clean PDF (or turns on "Original format" if an unwatermarked copy is intended).
- **Time is not counted while the tab is in the background.** Priya opens the LPA and switches to email for an hour. That hour is not recorded; the page's timer only runs while the tab is in front.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Highlight / note on the page | Fund-side reviewer | Each review comment |
| 2 | Reply in the Comments panel | Fund-side colleague | As needed |
| 3 | Open Viewed by › Reading activity | Fund manager | Whenever checking |
| — | Watermark and reading notice | System | Automatic, every view |

---

## User Stories

### US-1: Comment on a document during internal review

**As a** fund-side user,
**I want** to highlight text and add notes on a document,
**So that** my colleagues see the issue on the page it is about.

**Acceptance criteria:**
- Fund-side users see **Highlight** and **Note** tools and the **Comments** panel button on the viewer toolbar.
- A saved comment shows the author's full name and time; it is visible to every fund-side user who opens the document later.
- Replies thread under the comment they answer.
- A user can edit or delete only their own comments.
- Comments never appear in a downloaded or printed copy.

### US-2: Outside readers never see internal comments

**As a** fund manager,
**I want** comments kept to my own firm,
**So that** internal remarks on a draft never reach an LP or outside counsel.

**Acceptance criteria:**
- For LPs, advisors and emailed-link readers the viewer has no comment tools and loads no comments.
- A direct request for a document's comments by anyone not fund-side is refused.
- Fund-side users of **another** firm (e.g. a co-investor's staff who can see the document) are outside readers too.

### US-3: Be told when someone comments

**As** the person who uploaded a document,
**I want** an in-app notification when a colleague comments on it,
**So that** I can respond without checking every document.

**Acceptance criteria:**
- The uploader and every earlier commenter (except the author of the new comment) get an in-app notification naming the commenter, document and page.
- Clicking it opens the document.
- No emails are sent; outside readers are never notified.

### US-4: Watermark names the reader

**As a** fund manager,
**I want** every page a reader sees to carry their name, email and the date-time,
**So that** a screenshot or photo can be traced to the person.

**Acceptance criteria:**
- Logged-in reader: "Full name · email · date-time" (date-time in the reader's date format).
- Emailed-link reader: "link email · date-time".
- Shown diagonally across the middle of each page and small in the page header, as today.

### US-5: Watermark survives download and print

**As a** fund manager,
**I want** downloaded and printed copies to carry the same watermark,
**So that** a leaked copy can be traced.

**Acceptance criteria:**
- **Download** (page header and viewer menu) saves a PDF with the watermark stamped on every page, using the download date-time.
- **Print** prints the watermark on every page.
- If stamping fails, no file is given out and the reader sees an error message.
- Documents with **Original format** on are unchanged: downloaded as uploaded, no watermark.

### US-6: See how far each reader got

**As a** fund manager,
**I want** to see which pages each reader opened and for how long,
**So that** I know whether the key clauses were read.

**Acceptance criteria:**
- The **Viewed by** tab shows a **Reading activity** table: reader, pages read (n of total), time spent, last read.
- **Pages** expands a reader's row into time per page.
- Readers include fund staff, LPs and emailed-link readers.
- Only fund-side users of the owning firm see the tab (as today).

### US-7: Outside readers are told

**As an** LP,
**I want** to be told that my reading is visible to the fund manager,
**So that** I am not tracked without knowing.

**Acceptance criteria:**
- LPs and emailed-link readers see, above the viewer: "Your reading activity on this document is visible to <firm name>."
- Fund-side users do not see this line.

---

## UI Behavior

### Viewer — fund-side user

```
┌ Viewing: LPA – Ledger Showcase Fund ───────────────────────────────────┐
│ [≡] [−] 100% [+]  [🖍] [🗒]                          [🔍] [💬] [⛶] [⚙] │
└────────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- 🖍 Highlight and 🗒 Note appear only for fund-side users; 💬 opens the Comments panel.
- Saved comments load with the document; a new one is saved when it is created (no Save button).
- Others' comments can be read and replied to but not edited or deleted.

### Viewer — outside reader

```
┌ Viewing: LPA – Ledger Showcase Fund ───────────────────────────────────┐
│ ⓘ Your reading activity on this document is visible to Golden Capital.│
│ [≡] [−] 100% [+]                                       [🔍] [⛶] [⚙]   │
└────────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- No comment tools, no Comments button, no comments loaded.
- The notice is a plain info line, always shown, not dismissible.

### Document › Viewed by tab

```
Viewed by
 ⓘ Who has opened this document, and when.
 Reading activity — pages opened and time on screen, per reader
 [table as in "What you see"]
 Opens (existing list, unchanged)
```

**Behavior notes:**
- Reading activity is sorted by last read, newest first.
- **Pages** expands inline (no page reload) to time per page; pages never opened are listed as "not opened".
- A reader with under 5 seconds in total is still listed (they opened it), with its seconds, e.g. "0:04".

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Other download routes: document list download icon, emailed 7-day links, bulk/zip downloads, API | Follow-up change — they serve the stored file |
| Hiding the stored file's address from a determined user (it is in the page today) | Follow-up change (short-lived file links) |
| Comments for LPs or outside readers | Not planned |
| Live updates while two people comment at once | Follow-up — comments show on next open |
| Email notifications for comments; alerts when someone reads | Not planned |
| Tracking reading of a downloaded copy | Not possible |
| Jump-to-page links, document comparison, redaction | Dropped from this round |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Comment text | Up to 5,000 characters | — |
| Comments per document | Up to 1,000 | — |
| Reading time per page update | Counted only while the tab is in front; at most 60 s per update | — |
| Watermark text | Built by the system; not editable | Name · email · date-time |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Fund-side user opens a document | Comment tools + saved comments; no reading notice |
| LP opens the same document | No comment tools/comments; reading notice; own name watermarked |
| Emailed-link reader opens it | As LP, watermark uses the link email |
| Staff of another firm with access | Treated as an outside reader |
| Download allowed, stamping works | Stamped PDF saved, named after the document |
| Download allowed, stamping fails | "This document could not be prepared for download. Please contact <firm>." |
| Download not allowed | No Download button (unchanged) |
| Original format on | No viewer; file downloaded as uploaded (unchanged) |
| Word/Excel document | Converted to PDF in the viewer (as today); comments, watermark and stats apply to the converted pages |
| Document replaced with a new file | Old comments and reading records stay with the document; page numbers may no longer match |
| Document deleted | Its comments and reading records are deleted with it |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Whose reading is recorded? | Everyone — fund staff, LPs, emailed-link readers |
| 2 | Are LPs told? | Yes — a fixed notice above the viewer for outside readers |
| 3 | Who can comment? | Fund-side users of the firm that owns the document |
| 4 | Comments in downloads/prints? | Never |
| 5 | Comment notifications | In-app only, to the uploader and earlier commenters |
| 6 | Watermark content | Name · email · date-time (link: email · date-time); organisation name dropped |
| 7 | Stamping fails | Refuse the download, show an error — never fall back to an unstamped file |
| 8 | Where reading stats appear | New section at the top of the existing **Viewed by** tab |

---

## Capabilities

### New Capabilities

- `documents/viewer-review-comments`: fund-side highlights, notes and replies on a document, hidden from outside readers, with in-app notifications.
- `documents/viewer-personal-watermark`: per-reader watermark on screen, stamped into viewer downloads and prints.
- `documents/viewer-reading-stats`: per-reader, per-page reading time, shown on the Viewed by tab, with a notice to outside readers.

### Modified Capabilities

- None (no existing spec covers the document viewer).

---

## Impact

- **Document page and its viewer** — new tools, notice, watermark and download behaviour.
- **Document › Viewed by tab** — new Reading activity section.
- **Emailed-link (doc share) viewer page** — watermark and reading notice.
- **Notifications** — one new in-app notification type.
- **Data** — two new kinds of stored record (comments, reading records); existing records unchanged.

---

## Benefits

1. Draft reviews happen on the page, with a history of who said what.
2. A leaked download or print names the person it came from.
3. Fund managers see who actually read the key pages before a deadline.
4. LPs are told up front what is recorded.

---

## FAQ

| Question | Answer |
|---|---|
| Who can comment? | Staff of the firm that owns the document, when they can open it. |
| Can an LP ever see a comment? | No — not on screen, not in a download, not in a print. |
| Does anything need switching on? | No. All three apply to every document shown in the viewer. |
| What about existing documents? | They get all three features at once; there are no old comments or reading records. |
| Does the watermark change what is stored? | No. The stored file is untouched; each download gets its own stamped copy. |
| Why does a download take a moment longer? | The copy is stamped in the reader's browser before it is saved. |
| Can a reader avoid the watermark? | Not through the viewer. Other download routes (listed under Does NOT Cover) are a follow-up. |
| Is reading time exact? | Close: it counts while the tab is in front and pages are on screen; idle time with the tab in front counts. |
| Are LPs notified when they are tracked? | They see a fixed notice each time they open a document. |
| Does this cost more / change pricing? | No. |
| How does it work under the hood? | See [design.md](design.md). |

---

## Design Principle for the Next Phase

- **Reuse, don't rebuild.** The viewer's own comment tools, comment panel, print and stamping functions do the heavy lifting; CapHive stores and authorises.
- **Risk — two sources of truth for "fund-side".** The same test must decide comment access, the reading notice and the Viewed by tab. Design must use one policy rule, not three copies.
- **Risk — high-volume reading records.** Records must be one row per reader per page (added to), not one row per update, or the table grows like a log.
- **Risk — emailed-link readers are not logged in.** Comments are irrelevant to them, but reading records and the watermark must work from the link alone without opening other access.
- **Risk — stamping and existing download paths.** Keep the stamped download inside the viewer; do not change the server's file-serving routes in this change.
