# Support Console: no personal data to the AI — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/support-console/spec.md)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Personal-fields list — Phase 1](#1-personal-fields-list--phase-1)
- [2. Lookup check — Phase 1](#2-lookup-check--phase-1)
- [3. Stand-ins and text groups — Phase 1](#3-stand-ins-and-text-groups--phase-1)
- [4. Last check — Phase 1](#4-last-check--phase-1)
- [5. Lookup record and alert — Phase 1](#5-lookup-record-and-alert--phase-1)
- [6. Question cleaning — Phase 2](#6-question-cleaning--phase-2)
- [7. Answer screen — Phase 2](#7-answer-screen--phase-2)
- [8. Hide personal data switch — Phase 2](#8-hide-personal-data-switch--phase-2)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1 — lookups"]
        G1["1 Personal-fields list"]
        G2["2 Lookup check"]
        G3["3 Stand-ins and text groups"]
        G4["4 Last check"]
        G5["5 Lookup record and alert"]
    end
    subgraph P2["Phase 2 — questions and screen"]
        G6["6 Question cleaning"]
        G7["7 Answer screen"]
    end
    subgraph P2b["Phase 2 — the switch"]
        G8["8 Hide personal data switch"]
    end
    G1 & G2 & G3 & G4 & G5 & G6 & G7 & G8 --> S["support-console<br/>(delta)"]
```

- **ID legend:** **H** = happy path · **E** = edge case · **X** = error (exception) case. IDs run across the
  whole file, never restarting per section.
- **Spec scenario** column: `SC: <scenario name>` from [the delta spec](specs/support-console/spec.md).
- **Feature** column, under `features/support_console/`:
  - `no_pii_lookups.feature` — machine rows, run through "the support machine tests matching {string} run";
    each node test is named `no-pii <ID> — …`;
  - `no_pii_question.feature` — browser rows, the relay stub asserting what it received;
  - `no_pii_rollout.feature` — archive, record and alert rows.
- Every scenario carries a comment `# E12 — Edge case: …`.
- Stand-in codes are shown as `‹PAN·c1›`, `‹PAN·c2›`: same label = same code within one conversation.

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Client | Golden Angels | entity 18 |
| Other client | Beta Capital | entity 31 |
| Support user | Meera | mapped to Golden Angels |
| Super user | Arjun | receives flagged alerts |
| Client staff user | Rohan Shah | user 344, entity 18, `rohan@goldenangels.in`, phone `+91 98450 11111` |
| Investor | Anil Mehta | investor 1368, entity 18, `pan` `ABCPM1234K`, `json_fields` `{"class_of_units":"A","father_name":"Ramesh Mehta"}` |
| Investor access | Anil Mehta | investor access 9021, investor 1368, `anil@gmail.com`, phone `98450 12345` |
| KYC 501 | Anil Mehta | investor 1368, PAN `ABCPM1234K`, bank `50100234567812`, IFSC `HDFC0001234`, `pan_verified` false, `pan_verification_status` "name mismatch", `pan_verification_response` `{"status":"failed","message":"Name mismatch","name":"ANIL K MEHTA","dob":"1975-01-01"}` |
| KYC 502 | Anil & Kavya Mehta | investor 1368, PAN `ABCPM1234K`, bank `""`, `pan_verified` true |
| KYC 503 | A. Mehta | investor 1368, PAN `" abcpm1234k"`, bank NULL |
| KYC 504 | Sunil Rao | PAN `""`, bank NULL, IFSC `HDFC000123` (10 characters) |
| KYCs 610, 611 | Priya Nair | two different investors (1701, 1702) |
| KYCs 620–626 | Rahul Jain | seven KYCs of seven investors |
| KYC 630 | Asha Rao | one investor; `investor_name` "Asha Rao HUF" |
| LP firm | Ravi Family Office | entity 55, `pan` `AAACR1234F`, linked from investor 1400 |
| Beta Capital KYC | Sunil Kapoor | KYC 880, entity 31 |
| Import upload | 77 | entity 18, `error_text` "Row 14: investor Anil Mehta (anil@gmail.com) not found" |
| Remittance payments | 9001, 9002 | `reference_no` "UPI/anil.mehta@okhdfc" and "NEFT 4471" |
| Note | on investor 1368 | `notes.details` "call Sunita on 98450 12345" (group: cleaned) |
| Document | 3301 | entity 18, `name` "Anil Mehta KYC.pdf" |
| Account entry | 70001 | `explanation` "Pro-rata on committed 50,00,000 of 5,00,00,000" (group: safe) |
| Support user | Ravi | Support role, mapped to Golden Angels |
| Conversations | 4102, 4410 | 4102 started before the release (has `claude_session_id`, no `hide_pii` key); 4410 after, hidden |

---

## 1. Personal-fields list — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | List generated into the archive | the YAML lists `investor_kycs.PAN: pan`, `import_uploads.error_text` cleaned | `support_console:publish_code` builds the archive | `personal_fields.json` has `investor_kycs.PAN` "personal:pan" and `import_uploads.error_text` "text:cleaned" | SC: KYC PAN shown as a stand-in | `no_pii_rollout.feature` |
| H2 | Machine check reports the list | an archive with the list | `machine_check` runs | "✓ Personal-fields list: N columns" and "✓ No unlisted personal-looking or text columns" | SC: KYC PAN shown as a stand-in | `no_pii_rollout.feature` |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Unlisted personal-looking column | schema gains `investors.nominee_name` | publish | JSON has it "personal:name" and in `unlisted`; machine check lists it | SC: Unlisted personal-looking field | `no_pii_rollout.feature` |
| E2 | Name-pattern false positive listed plain | the YAML marks `investor_kycs.pan_verified` plain | publish | not in the JSON (plain); not in `unlisted` | SC: Figures and statuses are unchanged | `no_pii_rollout.feature` |
| E3 | Ungrouped text column | schema gains `investors.remarks_internal` (text) | publish | JSON has it "text:never" | SC: Ungrouped text field | `no_pii_rollout.feature` |
| E4 | Ungrouped json column | schema gains `deals.extra` (json) | publish | "text:never" | SC: Ungrouped text field | `no_pii_rollout.feature` |
| E5 | DevPiiScrubber in step | the real list and `DevPiiScrubber::COLUMNS` | the list is resolved against the schema | every scrubbed column is personal or never shown | SC: Raw verification reply refused | `no_pii_rollout.feature` |
| E6 | YAML names a dropped column | the YAML lists `offers.old_pan` as a field of its own, not in the schema | publish | ignored | SC: Unlisted personal-looking field | `no_pii_rollout.feature` |
| E71 | Personal details in the published code | a file holding "ravi@gmail.com", "support@caphive.com" and "ABCPM1234K" | the archive is built | the Gmail address and the PAN are placeholders; the CapHive address stays | SC: Email in the published code | `no_pii_rollout.feature` |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | List missing on the machine | an archive built before this change | any lookup | refused "personal-fields list missing"; machine check "✗ Personal-fields list missing" | SC: KYC PAN shown as a stand-in | `no_pii_rollout.feature` |
| X2 | Malformed YAML | a syntax error in the YAML | publish | raises before anything is uploaded; the machine keeps the previous archive (the deploy hook never fails the deploy) | SC: Unlisted personal-looking field | `no_pii_rollout.feature` |
| X3 | DevPiiScrubber out of step | a scrubbed column the list treats as plain | compared | reported by name | SC: Raw verification reply refused | `no_pii_rollout.feature` |

---

## 2. Lookup check — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H3 | Duplicate search | setup | `SELECT PAN, COUNT(*) n FROM investor_kycs WHERE entity_id = 18 GROUP BY PAN HAVING COUNT(*) > 1` | runs; one row `‹PAN·c1›`, n 2 | SC: Duplicate search allowed | `no_pii_lookups.feature` |
| H4 | Blank check | setup | `SELECT COUNT(*) FROM investor_kycs WHERE entity_id = 18 AND investor_id = 1368 AND (bank_account_number IS NULL OR bank_account_number = '')` | runs; 2 (KYCs 502 and 503) | SC: Blank check allowed | `no_pii_lookups.feature` |
| H5 | Equality of two personal fields | setup | `… FROM investor_kycs a JOIN investor_kycs b ON b.PAN = a.PAN AND b.id > a.id WHERE a.entity_id = 18 AND b.entity_id = 18` | runs; pair (501, 502) | SC: Duplicate search allowed | `no_pii_lookups.feature` |
| H6 | IN a personal sub-select | setup | `… WHERE entity_id = 18 AND pan IN (SELECT PAN FROM investor_kycs WHERE entity_id = 18 AND pan_verified = 0)` on investors | runs; investor 1368 | SC: Duplicate search allowed | `no_pii_lookups.feature` |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E7 | LIKE | setup | `… WHERE entity_id = 18 AND full_name LIKE 'Anil%'` | refused "personal field used to search" | SC: Search by pattern refused | `no_pii_lookups.feature` |
| E8 | REGEXP | setup | `… AND PAN REGEXP '^A'` | refused "personal field used to search" | SC: Search by pattern refused | `no_pii_lookups.feature` |
| E9 | Range | setup | `… AND full_name > 'M'` | refused "personal field used to search" | SC: Search by pattern refused | `no_pii_lookups.feature` |
| E10 | Equals a typed value | setup | `… AND PAN = 'ABCPM1234K'` | refused "personal field used to search" | SC: Search by pattern refused | `no_pii_lookups.feature` |
| E11 | IN a typed list | setup | `… AND email IN ('anil@gmail.com')` on investor_accesses | refused "personal field used to search" | SC: Search by pattern refused | `no_pii_lookups.feature` |
| E12 | Part of a value | setup | `SELECT SUBSTRING(PAN, 1, 5) …` | refused "personal field transformed" | SC: Part of a value refused | `no_pii_lookups.feature` |
| E13 | Whole names joined | setup | `SELECT CONCAT(first_name, ' ', last_name) n FROM users WHERE entity_id = 18` | runs; one name stand-in per row | SC: KYC PAN shown as a stand-in | `no_pii_lookups.feature` |
| E14 | Length function | setup | `SELECT LENGTH(PAN) …` | refused "personal field transformed" (length is a fact already) | SC: Part of a value refused | `no_pii_lookups.feature` |
| E15 | Conversion | setup | `SELECT HEX(PAN) …`, `CAST(PAN AS BINARY)` | refused "personal field transformed" | SC: Part of a value refused | `no_pii_lookups.feature` |
| E16 | List of values in one cell | setup | `SELECT GROUP_CONCAT(full_name) … GROUP BY investor_id` | refused "personal field transformed" | SC: Part of a value refused | `no_pii_lookups.feature` |
| E17 | Sort | setup | `SELECT id FROM investors WHERE entity_id = 18 ORDER BY investor_name` | refused "personal field used to sort" | SC: Sorting refused | `no_pii_lookups.feature` |
| E18 | Rename through a derived table | setup | `SELECT x.e FROM (SELECT primary_email AS e FROM investors WHERE entity_id = 18) x` | runs; `e` is `‹EMAIL·c3›` | SC: Renamed through a sub-query | `no_pii_lookups.feature` |
| E19 | Rename through a CTE | setup | `WITH k AS (SELECT id, PAN AS p FROM investor_kycs WHERE entity_id = 18) SELECT p FROM k` | runs; `p` stand-ins | SC: Renamed through a sub-query | `no_pii_lookups.feature` |
| E20 | UNION mixing a plain and a personal arm | setup | `SELECT name FROM funds … UNION ALL SELECT investor_name FROM investors …` | refused "personal field transformed" (a typed guess could be compared by its code) | SC: Renamed through a sub-query | `no_pii_lookups.feature` |
| E21 | `*` on a plain table | setup | `SELECT * FROM capital_calls WHERE entity_id = 18` | runs; values as stored | SC: Figures and statuses are unchanged | `no_pii_lookups.feature` |
| E22 | Hook bypassed | the statement of E7 sent straight to the data tool | `runLookup` | refused by the data tool too | SC: Search by pattern refused | `no_pii_lookups.feature` |
| E23 | MIN or MAX of a personal field | setup | `SELECT MIN(PAN) …`, `… PAN = (SELECT MAX(PAN) …)` | refused "personal field used to sort" (the first of two says which comes first); `ANY_VALUE(PAN)` runs: one stand-in | SC: Sorting refused | `no_pii_lookups.feature` |
| E63 | Compared with a typed value dressed as a column | setup | `… JOIN (SELECT 'ABCPM1234K' AS p) g ON g.p = k.PAN …` | refused "personal field used to search" | SC: Search by pattern refused | `no_pii_lookups.feature` |
| E64 | Sorted inside a window function | setup | `SELECT RANK() OVER (ORDER BY full_name) …` | refused "personal field used to sort" | SC: Sorting refused | `no_pii_lookups.feature` |
| E65 | Same email ignoring case | setup | `… ON LOWER(u.email) = LOWER(a.email) …` | runs | SC: Duplicate search allowed | `no_pii_lookups.feature` |
| E77 | Text cut up or converted | setup | `SELECT SUBSTRING(details, 1, 8), CAST(details AS BINARY), details + 0 …` on notes | refused "text cut up or converted" | SC: Part of a value refused | `no_pii_lookups.feature` |
| E79 | Sort inside a UNION | setup | `(SELECT id, PAN … ORDER BY PAN LIMIT 1) UNION ALL (…)`, or `ORDER BY PAN` after the brackets | refused "personal field used to sort" | SC: Sorting refused | `no_pii_lookups.feature` |
| E80 | Personal field as a yes or no | setup | `… AND PAN`, `IF(PAN, 1, 0)`, `JSON_VALID(PAN)` | refused "personal field used to search" / "transformed" | SC: Search by pattern refused | `no_pii_lookups.feature` |
| E83 | Text joined to a letter or an id | setup | `SELECT CONCAT('x', name) FROM documents …` | refused "text cut up or converted"; `CONCAT(id, ': ', name)` runs | SC: Part of a value refused | `no_pii_lookups.feature` |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X4 | `*` on a table with personal fields | setup | `SELECT * FROM investor_kycs WHERE entity_id = 18` | refused "list the columns you need"; recorded `blocked` | SC: Search by pattern refused | `no_pii_lookups.feature` |
| X5 | Untraceable output | a column of a sub-query that the sub-query does not return | lookup | refused "unreadable"; recorded `blocked` | SC: Renamed through a sub-query | `no_pii_lookups.feature` |

---

## 3. Stand-ins and text groups — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H7 | PAN as a stand-in | setup, conversation 4410 | `SELECT id, PAN, pan_verified FROM investor_kycs WHERE entity_id = 18 AND id = 501` | `PAN` = `{stand_in: "‹PAN·c1›", tidy: "c1", len: 10, format: "valid"}`; `ABCPM1234K` nowhere in the result | SC: KYC PAN shown as a stand-in | `no_pii_lookups.feature` |
| H8 | Duplicate PAN visible | setup | KYCs 501 and 502 returned | both `‹PAN·c1›` | SC: Duplicate PAN is visible | `no_pii_lookups.feature` |
| H9 | Tidy code | setup | KYCs 501 and 503 returned | 503 is `‹PAN·c2›` with `tidy: "c1"`, `len: 11` | SC: Value differing only by spaces and case | `no_pii_lookups.feature` |
| H10 | Cleaned text | setup | `SELECT error_text FROM import_uploads WHERE entity_id = 18 AND id = 77` | "Row 14: investor ‹NAME› (‹EMAIL›) not found"; not flagged | SC: Import error text cleaned | `no_pii_lookups.feature` |
| H11 | Reply key | setup | `SELECT JSON_UNQUOTE(JSON_EXTRACT(pan_verification_response, '$.status')) FROM investor_kycs WHERE entity_id = 18 AND id = 501` | "failed" | SC: Status inside a provider reply readable | `no_pii_lookups.feature` |
| H12 | Figures-only lookup unchanged | setup | `SELECT id, call_amount_cents, status FROM capital_remittances WHERE entity_id = 18 LIMIT 5` | byte-identical to the result without this change; `masked_count` 0 | SC: Figures and statuses are unchanged | `no_pii_lookups.feature` |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E24 | Another conversation | the H7 lookup in conversation 4410 and in conversation 4411 | compare | codes differ; within each, 501 and 502 still equal | SC: Another conversation gets other codes | `no_pii_lookups.feature` |
| E25 | Blank and NULL | KYC 504 | `SELECT PAN, bank_account_number …` | PAN `{stand_in: "‹PAN›", blank: true}`; bank `null` | SC: KYC PAN shown as a stand-in | `no_pii_lookups.feature` |
| E26 | Malformed IFSC | KYC 504 | `SELECT ifsc_code …` | `format: "invalid"`, `len: 10` | SC: KYC PAN shown as a stand-in | `no_pii_lookups.feature` |
| E27 | Non-personal custom field | investor 1368 | `JSON_EXTRACT(json_fields, '$.class_of_units')` | "A" (cleaned) | SC: Figures and statuses are unchanged | `no_pii_lookups.feature` |
| E28 | Column name shared by two tables | `users u` and `investors i` joined, `primary_email` without a table name | lookup | masked | SC: Renamed through a sub-query | `no_pii_lookups.feature` |
| E29 | `describe_tables` labels | setup | `describe_tables(["investor_kycs"])` | `PAN` has `personal: "pan"`; `pan_verification_response` `text: "never"`; `pan_verified` neither | SC: KYC PAN shown as a stand-in | `no_pii_lookups.feature` |
| E30 | Safe text | account entry 70001 | `SELECT explanation …` | as stored | SC: Figures and statuses are unchanged | `no_pii_lookups.feature` |
| E31 | Key stays with the data tool | a turn is built | `buildClaudeRun` | `SUPPORT_PII_KEY` in `mcp.json`'s db env only; not in Claude's env | SC: Another conversation gets other codes | `no_pii_lookups.feature` |
| E32 | LP firm's PAN and name | investor 1400 | `SELECT e.name, e.pan FROM investors i JOIN entities e ON e.id = i.investor_entity_id WHERE i.entity_id = 18` | `pan` a stand-in; the name, being an investor's, "‹NAME›"; not flagged | SC: KYC PAN shown as a stand-in | `no_pii_lookups.feature` |
| E66 | Custom field with a harmless "name" | `json_fields` `{"bank_name":"HDFC Bank"}` | `JSON_EXTRACT(json_fields, '$.bank_name')` | "HDFC Bank" | SC: Figures and statuses are unchanged | `no_pii_lookups.feature` |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X6 | Raw reply | setup | `SELECT pan_verification_response FROM investor_kycs WHERE entity_id = 18 AND id = 501` | refused "text field not readable" | SC: Raw verification reply refused | `no_pii_lookups.feature` |
| X7 | Personal custom-field key | investor 1368 | `JSON_EXTRACT(json_fields, '$.father_name')` | refused "text field not readable" | SC: Custom field with a personal-looking key | `no_pii_lookups.feature` |
| X8 | Reply key not listed | setup | `JSON_EXTRACT(pan_verification_response, '$.name')` | refused "text field not readable" | SC: Raw verification reply refused | `no_pii_lookups.feature` |

---

## 4. Last check — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H13 | Phone in a cleaned note | the note on investor 1368 | lookup returns `details` | "call Sunita on ‹PHONE›"; not flagged; nobody alerted | SC: Phone in a cleaned note | `no_pii_lookups.feature` |
| H14 | Known name in a document name | document 3301 | `SELECT id, name FROM documents WHERE entity_id = 18 AND id = 3301` | "‹NAME› KYC.pdf"; not flagged (`name` is a cleaned field) | SC: Known name in a document title | `no_pii_lookups.feature` |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E33 | Another client's name is not a known name | Beta Capital's "Sunil Kapoor"; a Golden Angels document named "Sunil Kapoor intro.pdf" | lookup | unchanged (known names are per client) | SC: Known name in a document title | `no_pii_lookups.feature` |
| E34 | Numbers are not phones | `call_amount_cents` 9845012345 | lookup | unchanged (numeric column) | SC: Figures and statuses are unchanged | `no_pii_lookups.feature` |
| E35 | Single-word name | an investor named "Infosys" | a document "Infosys deck.pdf" | unchanged (two-word minimum) | SC: Known name in a document title | `no_pii_lookups.feature` |
| E67 | Amounts and references kept | a total `1000000000.0000`, reference "NEFT 987654321012" | lookup | both unchanged; not flagged | SC: Amounts are untouched | `no_pii_lookups.feature` |
| E68 | The client's own name | Golden Angels is also an investor in its own fund | a record named "Golden Angels" | unchanged | SC: Business names are untouched | `no_pii_lookups.feature` |
| E75 | Text that starts like a stand-in | a note "call Anil Mehta anil@gmail.com" | `SELECT CONCAT('‹', details) …` | "‹call ‹NAME› ‹EMAIL›" | SC: Phone in a cleaned note | `no_pii_lookups.feature` |
| E76 | Text returned as bytes | payment 9001 | `SELECT CAST(reference_no AS BINARY) …` | "UPI/‹EMAIL›"; flagged | SC: Email in a field not in the list | `no_pii_lookups.feature` |
| E78 | LEFT of a text | import 77 | `SELECT LEFT(error_text, 25) …` | "Row 14: investor ‹NAME› (": cut after the check, so half a name never shows | SC: Import error text cleaned | `no_pii_lookups.feature` |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X9 | Catch outside the list | payment 9001 | `SELECT id, reference_no FROM capital_remittance_payments WHERE entity_id = 18` | 9001 "UPI/‹EMAIL›", 9002 "NEFT 4471"; event `ran`, flagged, reason "personal data caught: reference_no" | SC: Email in a field not in the list | `no_pii_lookups.feature` |
| X10 | Value in a MySQL error | a lookup whose error quotes `'anil@gmail.com'` | lookup fails | the AI receives the error with `‹EMAIL›`; the events file holds the marker, not the value | SC: Value echoed in a database error | `no_pii_lookups.feature` |
| X11 | Known names unavailable | the name load times out | any lookup returning strings | refused "names unavailable"; nothing returned unchecked | SC: Known name in a document title | `no_pii_lookups.feature` |

---

## 5. Lookup record and alert — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H15 | Hidden values counted | a lookup returning 12 rows each with a name and a PAN | the turn job records the event | `SupportConsoleQuery.masked_count` 24 | SC: Lookup with stand-ins recorded | `no_pii_rollout.feature` |
| H16 | Catch alerts super users | the X9 event | recorded | Arjun's bell: "Support Console lookup flagged: personal data caught in reference_no for Golden Angels" | SC: Email in a field not in the list | `no_pii_rollout.feature` |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E36 | Same event read twice | the X9 event re-sent | recorded again | no second record, no second alert | SC: Lookup recorded | `no_pii_rollout.feature` |
| E37 | Event without the count | an event from an older machine | recorded | `masked_count` 0 | SC: Lookup recorded | `no_pii_rollout.feature` |
| E38 | Dashboard column | H15's record | Arjun opens Admin › Support Console queries | "Hidden values" shows 24 | SC: Lookup recorded | `no_pii_rollout.feature` |
| E39 | Cross-client alert unchanged | a held-back lookup (tenant scope) | recorded | the existing "…read another client's rows" text | SC: Lookup recorded | `no_pii_rollout.feature` |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X12 | Not a super user | Meera | opens the bell | no catch alert (super users only) | SC: Email in a field not in the list | `no_pii_rollout.feature` |

---

## 6. Question cleaning — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H17 | Name of one KYC | setup | Meera asks "Why did Anil Mehta's PAN verification fail?" | the relay stub receives "Why did KYC #501's PAN verification fail?"; the bubble shows "Sent with 1 personal detail replaced: Anil Mehta → KYC #501" | SC: Name of one KYC | `no_pii_question.feature` |
| H18 | Email of a user | setup | "Why can't rohan@goldenangels.in log in?" | stub receives "Why can't User #344 log in?" | SC: Email of a user | `no_pii_question.feature` |
| H19 | Nothing personal | setup | "Why is fund 323's called amount 2,00,00,000?" | stub receives the same text; no notice | SC: Nothing personal | `no_pii_question.feature` |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E40 | Name of several KYCs | KYCs 610, 611 | "Check Priya Nair's commitments" | stub receives "Check one of KYC #610, #611's commitments" | SC: Name of several KYCs | `no_pii_question.feature` |
| E41 | More than five matches | KYCs 620–626 | "Why is Rahul Jain missing?" | "one of KYC #620, #621, #622, #623, #624" | SC: Name of several KYCs | `no_pii_question.feature` |
| E42 | Unknown PAN | — | "Who has PAN ZZZPZ9999Z?" | "Who has PAN ‹PAN›?" | SC: Unknown PAN | `no_pii_question.feature` |
| E43 | Known PAN | setup | "Which KYC has ABCPM1234K?" | "Which KYC has one of KYC #501, #502?" (503's PAN differs as typed) | SC: Name of several KYCs | `no_pii_question.feature` |
| E44 | Another client's name | Beta Capital KYC 880 | "Why did Sunil Kapoor fail?" in Golden Angels | sent as typed; no notice | SC: Nothing personal | `no_pii_question.feature` |
| E45 | Case and spacing | setup | "why did anil  mehta fail" | "why did KYC #501 fail" | SC: Name of one KYC | `no_pii_question.feature` |
| E46 | KYC and its own investor | investor 1368 and KYC 501 both "Anil Mehta" | H17's question | one match: KYC #501 (not "one of") | SC: Name of one KYC | `no_pii_question.feature` |
| E81 | KYC known by a second name | KYC 630: full name "Asha Rao", investor name "Asha Rao HUF" | "Why did Asha Rao HUF's PAN check fail?" | "Why did KYC #630's PAN check fail?" | SC: Name of one KYC | `no_pii_question.feature` |
| E47 | Follow-up cleaned too | conversation 4410 after H17 | "And Anil Mehta's bank?" | "And KYC #501's bank?"; notice on the follow-up | SC: Name of one KYC | `no_pii_question.feature` |
| E48 | Notice cut at five | a question with 7 replacements | asked | five listed, then "and 2 more" | SC: Name of one KYC | `no_pii_question.feature` |
| E49 | Phone with prefix and spaces | investor access 9021 | "Is +91 98450-12345 the right number?" | "Is Investor access #9021 the right number?" | SC: Email of a user | `no_pii_question.feature` |
| E50 | Query budget | Golden Angels with 500 KYCs and 50 users | H17 | cleaning runs at most 9 database queries | SC: Name of one KYC | `no_pii_question.feature` |
| E51 | Question shown as typed | after H17 | Meera reloads the page | her bubble still reads "Why did Anil Mehta's PAN verification fail?" | SC: Name of one KYC | `no_pii_question.feature` |
| E69 | The client's own name in a question | investor "Golden Angels" in Golden Angels | "Why is Golden Angels missing a call?" | sent as typed; no notice | SC: Nothing personal | `no_pii_question.feature` |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X13 | Cleaner fails | the cleaner raises | Meera asks | "The Support Console is unavailable right now. Try again in a few minutes."; the stub received nothing; error reported | SC: Name of one KYC | `no_pii_question.feature` |
| X14 | Access ended | Meera's mapping disabled after queueing | the job runs | "Your support access to Golden Angels has ended."; cleaning not run; nothing sent | SC: Nothing personal | `no_pii_question.feature` |

---

## 7. Answer screen — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H20 | Stand-in badge | the stub answers "KYC 501 holds ‹PAN·a91c0b7e›" | the answer renders | a "hidden PAN" badge; the code is not on the page | SC: Stand-in in an answer | `no_pii_question.feature` |
| H21 | Help line | the console open on Golden Angels | look at the question box | "Don't type personal details — paste the record's link or id instead." | SC: Nothing personal | `no_pii_question.feature` |
| H24 | Name beside a record link | the stub answers "KYC [501](/investor_kycs/501)" | the answer renders | the link is followed by "Anil Mehta"; the stub never received that name | SC: Name beside a KYC link | `no_pii_question.feature` |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E52 | Marker badge | the answer holds "‹EMAIL›" | renders | "hidden email" badge | SC: Stand-in in an answer | `no_pii_question.feature` |
| E53 | Answer fakes a badge | the answer holds `<span class="badge">hidden PAN</span>` | renders | the class is stripped (strict mode) | SC: Stand-in in an answer | `no_pii_question.feature` |
| E54 | Other chat screens unchanged | a fund assistant answer containing "‹x›" | renders | shown as text; no badge | SC: Stand-in in an answer | `no_pii_question.feature` |
| E55 | Stand-in in a table | the answer's markdown table has a cell "‹NAME·3f9a21c4›" | renders | the badge inside the table cell | SC: Stand-in in an answer | `no_pii_question.feature` |
| E70 | Another client's record linked | the stub answers with a link to Beta Capital's KYC 880 | renders | no name beside it | SC: Name beside a KYC link | `no_pii_question.feature` |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E72 | Steps say what is happening | a turn that searches code, thinks, remarks and looks up calls and funds | it runs | the steps name each, ending "Looking up capital calls, funds"; the answer is not repeated as a step | SC: Steps name what is read | `no_pii_lookups.feature` |
| E73 | An older Claude Code | it does not know how to summarise its reasoning | the machine starts | questions run without the summaries | SC: Steps name what is read | `no_pii_lookups.feature` |
| E74 | Thinking between steps | the relay says the assistant is thinking | the page updates | "Thinking…", not the last step | SC: Between steps | `no_pii_question.feature` |
| X19 | Names beside links unavailable | the name lookup fails | the answer completes | the answer is kept, without names; the error is reported | SC: Name beside a KYC link | `no_pii_question.feature` |
| X15 | Broken stand-in text | the answer holds "‹PAN·" without a closing mark | renders | shown as plain text; no badge, no error | SC: Stand-in in an answer | `no_pii_question.feature` |

---

## 8. Hide personal data switch — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H22 | On by default | Meera starts a new conversation | she asks H17's question without touching the switch | the switch was shown checked; the relay stub receives the cleaned question and `hide_pii: true`; header "🛡 Personal data hidden" | SC: On by default | `no_pii_question.feature` |
| H23 | Switched off | Ravi starts a new conversation | he switches it off and asks "Show KYC 501's PAN" | the stub receives the question as typed and `hide_pii: false`; no notice; header "Personal data visible to the AI", tooltip "chosen by Ravi"; the lookup record shows Personal data = visible | SC: Switched off | `no_pii_question.feature` |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E56 | Forged switch on a follow-up | Meera's hidden conversation | a direct POST of a follow-up with `hide_pii=0` | still hidden: the stub receives `hide_pii: true` and a cleaned question | SC: Follow-up cannot change it | `no_pii_question.feature` |
| E57 | Pre-release conversation | conversation 4102 (no `hide_pii` key) | Meera follows up | the stub receives `hide_pii: false` and 4102's `resume_id`, as today; header "…started before this option existed" | SC: Conversation from before the change | `no_pii_question.feature` |
| E58 | Another support user follows up when off | Ravi's visible conversation | Meera asks a follow-up | still visible; no switch shown; tooltip still "chosen by Ravi" | SC: Follow-up cannot change it | `no_pii_question.feature` |
| E59 | Choice missing on the machine | a turn request without `hide_pii` | the relay builds the run | `SUPPORT_HIDE_PII=1`; lookups masked | SC: Choice missing on the machine | `no_pii_lookups.feature` |
| E60 | No switch on an existing conversation | Meera's hidden conversation | she opens it | the composer shows no switch; the help line shows | SC: Follow-up cannot change it | `no_pii_question.feature` |
| E82 | Conversation without a question | storing the first question failed, so the conversation is empty | Meera opens it and asks | the switch is shown, on; the question is cleaned and hidden | SC: On by default | `no_pii_question.feature` |
| E61 | Visible mode: search by name runs as today | `SUPPORT_HIDE_PII=0` | `… WHERE full_name LIKE 'Anil%'` | runs; real names returned; `masked_count` 0 | SC: Switched off | `no_pii_lookups.feature` |
| E62 | Visible mode: no last check | `SUPPORT_HIDE_PII=0`, payment 9001 | the X9 lookup | "UPI/anil.mehta@okhdfc" returned; not flagged; nobody alerted | SC: Switched off | `no_pii_lookups.feature` |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X16 | Unreadable choice on the machine | `SUPPORT_HIDE_PII` = "maybe" | a lookup | treated as hidden; masked | SC: Choice missing on the machine | `no_pii_lookups.feature` |
| X17 | Not a support user | a fund user of Golden Angels | a direct POST starting a conversation with `hide_pii=0` | "Not authorized." (unchanged policy); nothing stored or sent | SC: Switched off | `no_pii_question.feature` |
| X18 | Machine still on the previous release | the machine does not know hidden questions | Meera asks in a hidden conversation | "The Support Console is unavailable right now…"; the question is back in the box; the old address got nothing | SC: Machine not updated yet | `no_pii_question.feature` |

---

## Coverage

| Spec scenario | Rows |
|---|---|
| KYC PAN shown as a stand-in | H1, H2, X1, E13, H7, E25, E26, E29, E32 |
| Unlisted personal-looking field | E1, E6, X2 |
| Figures and statuses are unchanged | E2, E21, H12, E27, E30, E66, E34 |
| Ungrouped text field | E3, E4 |
| Raw verification reply refused | E5, X3, X6, X8 |
| Email in the published code | E71 |
| Duplicate search allowed | H3, H5, H6, E65 |
| Blank check allowed | H4 |
| Search by pattern refused | E7, E8, E9, E10, E11, E22, E63, X4, E80 |
| Part of a value refused | E12, E14, E15, E16, E77, E83 |
| Sorting refused | E17, E23, E64, E79 |
| Renamed through a sub-query | E18, E19, E20, X5, E28 |
| Duplicate PAN is visible | H8 |
| Value differing only by spaces and case | H9 |
| Import error text cleaned | H10, E78 |
| Status inside a provider reply readable | H11 |
| Another conversation gets other codes | E24, E31 |
| Custom field with a personal-looking key | X7 |
| Phone in a cleaned note | H13, E75 |
| Known name in a document title | H14, E33, E35, X11 |
| Amounts are untouched | E67 |
| Business names are untouched | E68 |
| Email in a field not in the list | X9, H16, X12, E76 |
| Value echoed in a database error | X10 |
| Lookup with stand-ins recorded | H15 |
| Lookup recorded | E36, E37, E38, E39 |
| Name of one KYC | H17, E45, E46, E47, E48, E50, E51, X13, E81 |
| Email of a user | H18, E49 |
| Nothing personal | H19, E44, E69, X14, H21 |
| Name of several KYCs | E40, E41, E43 |
| Unknown PAN | E42 |
| Stand-in in an answer | H20, E52, E53, E54, E55, X15 |
| Name beside a KYC link | H24, E70, X19 |
| On by default | H22, E82 |
| Switched off | H23, E61, E62, X17 |
| Follow-up cannot change it | E56, E58, E60 |
| Conversation from before the change | E57 |
| Choice missing on the machine | E59, X16 |
| Machine not updated yet | X18 |
| Steps name what is read | E72, E73 |
| Between steps | E74 |

**Counts:** 24 happy · 80 edge · 19 error · 126 scenarios across 3 feature files.
