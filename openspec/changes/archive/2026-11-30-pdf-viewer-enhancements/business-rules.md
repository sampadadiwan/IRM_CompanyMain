# Document Viewer: Review Comments, Personal Watermark, Reading Stats — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Personal watermark and stamped copy — Phase 1](#1-personal-watermark-and-stamped-copy--phase-1)
- [2. Reading records, notice and activity — Phase 2](#2-reading-records-notice-and-activity--phase-2)
- [3. Review comments and alerts — Phase 3](#3-review-comments-and-alerts--phase-3)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1"]
        G1["1 Watermark +<br/>stamped copy"]
    end
    subgraph P2["Phase 2"]
        G2["2 Reading records,<br/>notice, activity"]
    end
    subgraph P3["Phase 3"]
        G3["3 Review comments<br/>+ alerts"]
    end
    G1 --> S1["viewer-personal-watermark"]
    G2 --> S2["viewer-reading-stats"]
    G3 --> S3["viewer-review-comments"]
```

- **ID legend:**
  - **H** = happy path.
  - **E** = edge case.
  - **X** = error (exception) case.
  - IDs run across the whole file and never restart per section.
- **Spec scenario** column uses short names for the specs:
  - **WM** = `viewer-personal-watermark`
  - **RS** = `viewer-reading-stats`
  - **RC** = `viewer-review-comments`
- **Feature** column, with these short names:
  - **watermark** = `features/documents/viewer_personal_watermark.feature`
  - **reading** = `features/documents/viewer_reading_stats.feature`
  - **comments** = `features/documents/viewer_review_comments.feature`
  - **security** = `features/security/document_viewer_isolation.feature`
- Every scenario carries a comment above it: `# E12 — Edge case: …`.
- **Times:**
  - Times are the reader's local time in the `en` format (`%d/%m/%Y %H:%M`) unless the row says otherwise.
  - Time spent is minutes:seconds, the same as each page's time (840 s = "14:00").
- **Separator:** the watermark separator is ` · ` (a middle dot with a space on each side).

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Firm (owner) | Golden Capital | entity 1; enable_documents on |
| Fund | Ledger Showcase Fund | Golden Capital's |
| Document | LPA – Ledger Showcase Fund | 12-page PDF with an outline; uploaded by Meera; folder not private; Download on; Print on; Original format off; shared with Sunrise Family Office |
| Document | Side Letter – Sunrise.docx | Word document, 3 pages after conversion; same settings |
| Document | Fund Factsheet | 2-page PDF; **public_visibility on** (another firm's staff can open it) |
| User | Meera Iyer | meera@goldencap.in; Golden employee, company_admin; the uploader |
| User | Arjun Mehta | arjun@goldencap.in; Golden employee |
| User | Ravi Kumar | ravi@goldencap.in; Golden employee |
| User | Arjun Mehta (2) | arjun.m@goldencap.in; Golden employee with the same name as Arjun |
| User | Neel Shah | neel@goldengroup.in; employee of Golden Group, the parent group company of Golden Capital |
| Investor | Sunrise Family Office | LP of Ledger Showcase Fund |
| User | Priya Shah | priya@sunrise.in; investor user of Sunrise Family Office |
| User | Rohan Gupta | rohan@banyantrust.in; LP user of Banyan Trust in the same fund |
| Firm (other) | Banyan Capital | a second tenant |
| User | Kavya Rao | kavya@banyan.in; Banyan Capital employee; cannot open the LPA |
| Doc share | s93 | legal@abc-law.com on the LPA; email_sent true |
| Doc share | s94 | audit@xyz.com on the Fund Factsheet; email_sent true |

---

## 1. Personal watermark and stamped copy — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | An LP sees her own watermark | Priya signed in, browser clock 30/11/2026 16:10 | She opens the LPA | The viewer watermark text is "Priya Shah · priya@sunrise.in · 30/11/2026 16:10", both diagonally and in the header | WM: Logged-in LP opens a document | watermark |
| H2 | A link reader sees the link email | Not signed in; share s93 | They open the share link at 17:02 | The watermark is "legal@abc-law.com · 30/11/2026 17:02" | WM: Emailed-link reader opens a document | watermark |
| H3 | The header Download is stamped | Priya on the LPA at 16:25 | She clicks the page header **Download** | One file `LPA – Ledger Showcase Fund.pdf`; `pdf-reader` finds "Priya Shah · priya@sunrise.in · 30/11/2026 16:25" on each of the 12 pages | WM: Download from the page header | watermark |
| H4 | The gear-menu Download is stamped | Priya on the LPA | She clicks gear › **Download** (`stampedDownloadButton`) | The same stamped file as H3 | WM: Download from the viewer menu | watermark |
| H5 | A Word document is downloaded as a stamped PDF | Priya on Side Letter – Sunrise.docx | She clicks **Download** | The file is `Side Letter – Sunrise.pdf`, and each of its 3 pages carries her watermark | WM: Converted Office document | watermark |
| H6 | Print carries the watermark | Priya on the LPA at 16:30 | She clicks gear › **Print** | `printInBackground` is called with `includeAnnotations: false, includeComments: false`; the viewer watermark at that moment is "… 30/11/2026 16:30" | WM: Print from the viewer | watermark |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Fund staff downloads are stamped too | Meera on the LPA | She downloads | The file carries "Meera Iyer · meera@goldencap.in · …" on 12 pages | WM: Download from the page header | watermark |
| E2 | A signed-in user on a share link is the link reader | Arjun signed in | He opens share link s93 | The watermark is "legal@abc-law.com · …"; no Highlight, Note or Comments buttons | WM: Emailed-link reader opens a document | watermark |
| E3 | Download not allowed | LPA with Download off | Priya opens it | No header Download button; no gear › Download item | WM: Download not allowed | watermark |
| E4 | Print not allowed | LPA with Print off | Priya opens it and presses Ctrl+P inside the viewer | No gear › Print item; nothing prints from the viewer | WM: Download not allowed | watermark |
| E5 | Original format on is unchanged | LPA with Original format on | Priya opens it | No viewer; the header Download links to the stored file, with no stamping | WM: Original format on | watermark |
| E6 | A name with special characters is shown literally | User "Seán O'Brien <CFO>" | He opens the LPA | The watermark shows `Seán O'Brien <CFO> · …` as text; no markup is interpreted; the page HTML has the escaped value | WM: Logged-in LP opens a document | watermark |
| E7 | The download time is used, not the open time | Priya opened the LPA at 16:10 | She downloads at 16:25 | The file says 16:25; the screen still says 16:10 | WM: Download from the page header | watermark |
| E8 | The reader's date format is used | Priya with locale `en-US` | She opens the LPA at 16:10 | The watermark is "… · 11/30/2026 16:10" | WM: Logged-in LP opens a document | watermark |
| E9 | WebViewer's own Download, Print and print modal are gone | Priya on the LPA | She opens the gear menu | Only our Download and Print items; `downloadButton`, `printButton` and `printModal` are disabled | WM: Download from the viewer menu | watermark |
| E10 | A double click gives one file | Priya on the LPA | She double-clicks **Download** | One download event; the button is disabled while stamping | WM: Download from the page header | watermark |
| E11 | The stored file never changes | Stored LPA checksum C | Priya and Meera each download | The stored blob checksum is still C | WM: Download from the page header | watermark |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Stamping fails | Priya on the LPA; `PDFNet.Stamper.create` made to throw | She clicks **Download** | No download event; `#viewer_download_error` reads "This document could not be prepared for download. Please contact Golden Capital."; no one else is alerted | WM: Stamping fails | watermark |
| X2 | Office conversion fails (known gap, unchanged) | Side Letter with a corrupt file | Priya opens it | The viewer is removed, and the header Download opens the stored file (the existing fallback, D5) | WM: Original format on | watermark |

---

## 2. Reading records, notice and activity — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H7 | An LP's page time adds up across visits | Priya on the LPA | Updates send `reads[6]` = 60, 60, 60 (visit 1) then 60, 10 (visit 2) | One row u<Priya> p6 = 250 s; reading update query budget ≤ 6 | RS: LP reads a page | reading |
| H8 | A link reader is recorded under the link | Share s93 | Updates send `reads[1]=30` with its reading token | Row `s93` p1 = 30; Viewed by shows "legal@abc-law.com", Kind "Emailed link" | RS: Emailed-link reader recorded | reading |
| H9 | Meera checks the 12-page LPA | Priya rows p1–p9 = 40, 65, 70, 120, 90, 250, 105, 55, 45 (840 s), last read 16:24, page_count 12; 29 other readers | Meera opens **Viewed By**, then **Pages** on Priya's row | Priya's row: "9 of 12", "14:00", "30/11/2026 16:24"; the pages list sums to 840 s; p10–p12 "not opened"; frame queries ≤ 8, pages frame ≤ 5 | RS: Fund manager checks a 12-page LPA | reading |
| H10 | An LP sees the notice | Priya | She opens the LPA | "Your reading activity on this document is visible to Golden Capital." above the viewer; page queries ≤ today's + 3 | RS: LP sees the notice | reading |
| H11 | A link reader sees the notice | Share s93 | They open the link | Same notice text | RS: LP sees the notice | reading |
| H12 | Fund staff see no notice | Meera | She opens the LPA | No reading notice | RS: Fund-side user does not see the notice | reading |
| H13 | Deleting the document deletes its rows | LPA with 9 reading rows | Meera deletes the LPA | `DocumentPageRead.where(document_id:)` is empty | RS: Document deleted | reading |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E12 | Background time is not counted | Priya on page 6 | The tab is hidden for 60 s (`visibilitychange`), then shown for 10 s | p6 gains 10 s, not 70 | RS: Background tab not counted | reading |
| E13 | An oversized update is capped | Priya | An update claims `reads[6]=600` | p6 gains 60 | RS: Oversized update capped | reading |
| E14 | The exact cap is kept; one over is capped | Priya | Updates `reads[2]=60` and `reads[3]=61` | p2 gains 60; p3 gains 60 | RS: Oversized update capped | reading |
| E15 | Zero, negative and text are ignored | Priya | Update `reads[4]=0`, `reads[5]=-20`, `reads[7]=abc` | No rows for p4, p5, p7 | RS: Oversized update capped | reading |
| E16 | Pages outside the document are ignored; valid pages kept | Priya; page_count 12 | Update `reads[0]=10`, `reads[13]=10`, `reads[2001]=10`, `reads[8]=10` | Only p8 gains 10 | RS: Oversized update capped | reading |
| E17 | Only 10 pages per update count | Priya | One update with pages 1–11 at 5 s each | Pages 1–10 gain 5 s; p11 has no row; queries ≤ 24 | RS: Oversized update capped | reading |
| E18 | Two updates race on a new page | No row for Priya p3 | Two updates of 20 s each arrive at once | One row, p3 = 40 | RS: LP reads a page | reading |
| E19 | One reader in two browsers | Priya in Chrome and Firefox | Each sends `reads[5]=30` | One row, p5 = 60 | RS: LP reads a page | reading |
| E20 | A very short read is still listed | Rohan read p1 for 4 s | Meera opens Viewed By | Rohan: "1 of 12", "0:04" | RS: Fund manager checks a 12-page LPA | reading |
| E21 | Fund staff reading is recorded | Arjun read pp.1–5 for 360 s | Meera opens Viewed By | Arjun: Kind "Staff", "5 of 12", "6:00" | RS: Fund manager checks a 12-page LPA | reading |
| E22 | Another firm's staff on a public document | Kavya opens the Fund Factsheet | She reads p1 for 30 s | She sees the notice naming Golden Capital; her row shows Firm "Banyan Capital", Kind "LP" | RS: LP sees the notice | reading |
| E23 | Many readers are sorted and paged | 30 readers with distinct last-read times | Meera opens Viewed By, then page 2 | Page 1 has the 25 newest, newest first; page 2 has the 5 oldest; paging stays inside the frame | RS: Fund manager checks a 12-page LPA | reading |
| E24 | The file was replaced with fewer pages | Priya has rows p1–p12; new file, latest page_count 10 | Meera opens Viewed By | Priya: "10 of 10" (p11, p12 not counted) | RS: Fund manager checks a 12-page LPA | reading |
| E25 | Closing the tab sends pending seconds | Priya on p9 with 12 s unsent | She closes the tab (`pagehide`) | A beacon arrives; p9 gains 12 | RS: LP reads a page | reading |
| E26 | An expired reading token is ignored quietly | Share s93 page open for 13 hours | An update arrives with the old token | 404; no row change; the viewer keeps working; a reload issues a new token | RS: Emailed-link reader recorded | reading |
| E27 | A signed-in user on a share link is recorded as the link | Arjun signed in | He reads p1 through share s93 | Row `s93` p1 gains time; no `u<Arjun>` row | RS: Emailed-link reader recorded | reading |
| E28 | A deleted share keeps its history | s93 rows exist | Meera deletes share s93 | Rows stay; Reader "Removed link" | RS: Fund manager checks a 12-page LPA | reading |
| E48 | Opened but not read is still listed (merged Viewed By table) | Arjun opened the LPA twice; s93 opened 4 times; neither read in the viewer | Meera opens Viewed By | One row each: Arjun "Staff · 2 · — · —", legal@abc-law.com "Emailed link · 4 · — · —"; no second list below | RS: Fund manager checks a 12-page LPA | reading |
| E29 | The parent group company counts as fund-side | Neel (Golden Group) | He opens the LPA | No notice; the Viewed By tab is shown | RS: Fund-side user does not see the notice | reading |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X3 | An update for an unviewable document is refused | Kavya signed in | She POSTs `/document_page_reads` with `document_id` = LPA | 403; no row | RS: Update for an unviewable document refused | security |
| X4 | A forged token is refused | Not signed in | POST with `reading_token=abc` | 404; no row | RS: Update for an unviewable document refused | reading |
| X5 | A token for one document cannot write to another | s94 token (Fund Factsheet) | POST with the s94 token and `document_id` = LPA | Recorded against the Fund Factsheet only; no LPA row | RS: Update for an unviewable document refused | security |
| X6 | A missing CSRF token is refused | Priya signed in | POST without `authenticity_token` | 422 (InvalidAuthenticityToken); no row | RS: Update for an unviewable document refused | reading |
| X7 | The throttle stops a flood | Priya | 31 updates within 60 s from one IP | The 31st gets 429; no row change from it | RS: Oversized update capped | reading |
| X8 | An LP cannot see reading activity | Priya on the LPA page | She looks for the tab, then GETs `/document_page_reads?document_id=` | No Viewed By tab; the direct GET gets 403 | RS: Outside reader cannot see stats | security |
| X9 | Another firm cannot read the pages frame | Kavya signed in | GET `/document_page_reads/pages?document_id=LPA&reader_key=u<Priya>` | 403; no names returned | RS: Outside reader cannot see stats | security |

---

## 3. Review comments and alerts — Phase 3

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H14 | Arjun adds a highlight note | Arjun on the LPA | He highlights "2.5%" on p.4 and enters "Should be 2%" | A row with page 4, author `u<Arjun>`, annotation type highlight; it is in the Comments panel with no Save step; create queries ≤ 10 | RC: Fund-side user adds a note | comments |
| H15 | A colleague sees the saved comment | H14 done; 50 comments on the LPA | Meera opens the LPA | The highlight on p.4; the panel shows "Arjun Mehta" and the time; the comments JSON takes ≤ 6 queries | RC: Colleague sees a saved comment | comments |
| H16 | A reply threads under the note | H14 done | Meera replies "Fixed in v2" | A row with `in_reply_to` = Arjun's annotation id; it shows under the note for Arjun too | RC: Reply threads under a comment | comments |
| H17 | The author edits his note | H14 done | Arjun changes the text to "Should be 2.0%" | The row's XFDF contents are "Should be 2.0%"; Meera sees the new text on her next open | RC: Fund-side user adds a note | comments |
| H18 | The author deletes his note | H16 done | Arjun deletes his note | His note and Meera's reply are gone; on Meera's next open, no highlight on p.4 | RC: Author deletes own note | comments |
| H19 | The uploader is alerted | Meera uploaded the LPA | Arjun adds the H14 note | Meera's bell: "Arjun Mehta commented on LPA – Ledger Showcase Fund (page 4)"; clicking it opens `/documents/<LPA>`; no email is sent | RC: Uploader notified of a new comment | comments |
| H20 | The author of a reply is not alerted | H14 done | Meera replies | Arjun gets 1 alert; Meera gets none for her own reply | RC: Author not notified of own comment | comments |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E30 | No edit or delete on another's note | H14 done | Meera opens ⋯ on Arjun's note | No Edit and no Delete; she can reply | RC: Colleague cannot edit another's note | comments |
| E31 | An LP gets nothing on a commented document | H14 done | Priya opens the LPA | No highlight, no Highlight / Note / Comments buttons; no request to `document_comments` is made | RC: LP opens a commented document | comments |
| E32 | A link reader gets nothing | H14 done | Share s93 is opened | No comments, tools or Comments button | RC: Emailed-link reader opens a commented document | comments |
| E33 | Another firm's staff are outside readers | A Golden comment on the Fund Factsheet | Kavya opens the Factsheet | No comments, tools or button | RC: Another firm's staff opens the document | comments |
| E34 | Copies never carry comments | H14 done | Arjun downloads and prints | `pdf-reader` finds no annotations and no "Should be 2%" in the file; print is called with `includeAnnotations: false` | RC: Fund-side user downloads a commented document | comments |
| E35 | 5,000 characters is the limit | Arjun | He saves notes of 5,000 and 5,001 characters | The first is saved; the second is refused with "Comments can be at most 5,000 characters." | RC: Comment too long | comments |
| E36 | 1,000 comments is the limit | LPA with 999 comments | Arjun adds two notes | The 1,000th is saved; the 1,001st is refused with "This document already has 1,000 comments." | RC: Comment too long | comments |
| E37 | Each person is alerted once | Arjun commented 3 times; Meera is the uploader | Ravi adds a note | Meera 1 alert, Arjun 1 alert, Ravi 0; job queries ≤ 12 | RC: Uploader notified of a new comment | comments |
| E38 | An uploader who comments is not alerted | Meera | Meera adds a note on her own LPA | No alerts (no other earlier commenters) | RC: Author not notified of own comment | comments |
| E39 | A commenter who left is not alerted | Ravi commented, then moved to Banyan Capital | Arjun adds a note | Meera is alerted; Ravi is not | RC: Uploader notified of a new comment | comments |
| E40 | A retried save makes one row | Arjun | The same annotation POST is sent twice | One row | RC: Fund-side user adds a note | comments |
| E41 | Deleting a root removes others' replies | Arjun's note with replies by Meera and Ravi | Arjun deletes it | All 3 rows gone; only the root DELETE was sent | RC: Author deletes own note | comments |
| E42 | Same name, different person | Arjun and Arjun (2) each have a note | Arjun opens ⋯ on Arjun (2)'s note | No Edit/Delete; each note shows "Arjun Mehta" | RC: Colleague cannot edit another's note | comments |
| E43 | HTML in a note is plain text | Arjun | He saves the note `<img src=x onerror=alert(1)>` | The text shows literally; no script runs; the stored XFDF has no `contents-richtext` | RC: Fund-side user adds a note | comments |
| E44 | No status marks | H14 done | Meera opens the note's menu | No Accepted / Rejected / Completed options | RC: Reply threads under a comment | comments |
| E45 | A Word document takes comments | Side Letter (converted) | Arjun notes p.2 | Row page 2; shown on p.2 on the next open | RC: Fund-side user adds a note | comments |
| E46 | A comment deleted before its alert | Note created, then deleted before the job runs | The job runs | No alert, no error | RC: Uploader notified of a new comment | comments |
| E47 | The parent group company can comment | Neel (Golden Group) | He opens the LPA and adds a note | Tools are shown; the row is saved | RC: Fund-side user adds a note | comments |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X10 | An LP's direct request is refused | Priya signed in | GET `/documents/<LPA>/document_comments.json` | 403 `{"error":"You are not allowed to view comments on this document."}`; no comment content | RC: Direct request refused | security |
| X11 | Another firm cannot post | Kavya signed in | POST a note to the LPA | 403; no row | RC: Direct request refused | security |
| X12 | A non-author cannot change or delete | H14 done | Meera PATCHes and then DELETEs Arjun's annotation directly | 403 both times; the row is unchanged | RC: Colleague cannot edit another's note | security |
| X13 | A link reader cannot reach comments | Not signed in | GET and POST `document_comments` for the LPA | Sign-in redirect / 401; nothing returned or saved | RC: Direct request refused | security |
| X14 | A disallowed annotation type is refused | Arjun | POST an XFDF with `<stamp>` (or `<link>`, `<ink>`) | 422 "This kind of comment is not supported."; no row | RC: Fund-side user adds a note | comments |
| X15 | A malformed snippet is refused | Arjun | POST with two annotations, a `name` ≠ `annotation_id`, or no `page` | 422 each; no row | RC: Fund-side user adds a note | comments |
| X16 | A forged author is overwritten | Arjun | POST with `title="u<Meera>"` | Stored with `user_id` = Arjun and title `u<Arjun>`; Arjun can edit it, Meera cannot | RC: Colleague cannot edit another's note | comments |
| X17 | An oversized snippet is refused | Arjun | POST an XFDF of 21 KB | 422 "This comment is too large."; no row | RC: Comment too long | comments |
| X18 | Bad XML or an XML entity is refused | Arjun | POST invalid XML, or a DOCTYPE with an entity reading `/etc/passwd` | 422; the entity is never expanded; no row | RC: Direct request refused | comments |
| X19 | A failed save is reported | Arjun; the server returns 500 | He adds a note | The viewer shows "Your comment could not be saved. Reload the document and try again."; no row | RC: Fund-side user adds a note | comments |

---

## Coverage

```mermaid
flowchart LR
    S["32 spec scenarios<br/>(3 specs)"] --> R["Every scenario named in<br/>≥ 1 Spec scenario cell"]
    R --> F["87 rows → 87 Cucumber scenarios<br/>with '# ID — path' comment"]
```

| Group | H | E | X | Total |
|---|---|---|---|---|
| 1 Watermark and stamped copy | 6 | 11 | 2 | 19 |
| 2 Reading records, notice, activity | 7 | 19 | 7 | 33 |
| 3 Review comments and alerts | 7 | 18 | 10 | 35 |
| **Total** | 20 | 48 | 19 | **87** |

| Spec | Scenarios | Rows naming each |
|---|---|---|
| WM | 9 | H1, H2, H3, H4, H5, X1, H6, E3, E5 |
| RS | 10 | H7, E12, H8, E13, X3, H9, X8, H10, H12, H13 |
| RC | 13 | H14, H15, H16, H18, E30, E31, E32, E33, X10, E34, H19, H20, E35 |

- `features/security/document_viewer_isolation.feature` gathers the refusal rows: X3, X5, X8, X9, X10, X11, X12 and X13. In each, the other firm or role is refused, the owner is allowed, and a direct request is refused.
- An edge case found during apply gets a new row here **and** a scenario, never a scenario alone.
