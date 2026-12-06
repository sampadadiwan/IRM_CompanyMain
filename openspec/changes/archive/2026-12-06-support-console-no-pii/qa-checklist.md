# Support Console: no personal data to the AI — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match [business-rules.md](business-rules.md) (H/E/X) and the
> design's UI journey (J), so a failure maps straight to the automated test that should have caught it.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey
step (J1.2 = journey 1, step 2) · **R** = Role sweep · **C** = Cross-cutting check

- **Developer-assisted rows:** most lookup rules live on the support machine. For those rows, a
  developer runs the named machine test (`no-pii <ID>`) on the build and the tester records the
  result. Rows marked with steps in the console can also be seen live.
- **Where to look:** answers in Support Console › Golden Angels; every lookup in Admin › Support
  Console queries (outcome, reason, Hidden values); alerts in the bell as Arjun.

---

## Contents

- [Test Setup](#test-setup)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [UI Journeys](#ui-journeys)
- [Role Sweep](#role-sweep)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | staging_in (52.66.163.132), Support Console machine running |
| Accounts | Meera and Ravi — Support role, mapped to Golden Angels; Arjun — super user; a fund user of Golden Angels (no Support role) |
| Second entity | Beta Capital with KYC 880 "Sunil Kapoor"; Meera is **not** mapped to it |
| Seed data | Everything in [business-rules › Shared setup](business-rules.md#shared-setup), with the same names, PANs, emails and ids (ask a developer to load the seed script) |
| Background work | Questions run in the background by themselves; machine tests (`no-pii <ID>`) and the machine check (`support_console:machine_check[staging_in]`) are run by a developer |
| Old conversation | At least one Golden Angels conversation started before deploying the build (for E57) |

---

## Happy Path


**1. Personal-fields list**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | List generated into the archive | the YAML lists `investor_kycs.PAN: pan`, `import_uploads.error_text` cleaned | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii H1`, or its Cucumber scenario).<br>2. Read the pass/fail line. | `personal_fields.json` has `investor_kycs.PAN` "personal:pan" and `import_uploads.error_text` "text:cleaned" | | |
| ☐ | H2 | Machine check reports the list | an archive with the list | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii H2`, or its Cucumber scenario).<br>2. Read the pass/fail line. | "✓ Personal-fields list: N columns" and "✓ No unlisted personal-looking or text columns" | | |

**2. Lookup check**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H3 | Duplicate search | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii H3`, or its Cucumber scenario).<br>2. Read the pass/fail line. | runs; one row `‹PAN·c1›`, n 2 | | |
| ☐ | H4 | Blank check | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii H4`, or its Cucumber scenario).<br>2. Read the pass/fail line. | runs; 2 (KYCs 502 and 503) | | |
| ☐ | H5 | Equality of two personal fields | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii H5`, or its Cucumber scenario).<br>2. Read the pass/fail line. | runs; pair (501, 502) | | |
| ☐ | H6 | IN a personal sub-select | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii H6`, or its Cucumber scenario).<br>2. Read the pass/fail line. | runs; investor 1368 | | |

**3. Stand-ins and text groups**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H7 | PAN as a stand-in | Golden Angels KYC 501 exists | 1. Support Console › Golden Angels.<br>2. Ask "Show KYC 501's PAN and whether it is verified".<br>3. Admin › Support Console queries › newest row.<br>Developer check: `no-pii H7` passes. | The answer shows a **hidden PAN** badge, never `ABCPM1234K`; the query row's Hidden values ≥ 1 | | |
| ☐ | H8 | Duplicate PAN visible | KYCs 501 and 502 share a PAN | 1. Ask "Do any of investor 1368's KYCs share a PAN?"<br>Developer check: `no-pii H8` passes. | Answer: KYCs 501 and 502 share a PAN (links to both); no PAN printed | | |
| ☐ | H9 | Tidy code | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii H9`, or its Cucumber scenario).<br>2. Read the pass/fail line. | 503 is `‹PAN·c2›` with `tidy: "c1"`, `len: 11` | | |
| ☐ | H10 | Cleaned text | Import upload 77 has the error text in setup | 1. Ask "Why did import 77 fail?"<br>Developer check: `no-pii H10` passes. | Answer quotes the error with a **hidden name** and **hidden email** badge; nobody is alerted | | |
| ☐ | H11 | Reply key | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii H11`, or its Cucumber scenario).<br>2. Read the pass/fail line. | "failed" | | |
| ☐ | H12 | Figures-only lookup unchanged | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii H12`, or its Cucumber scenario).<br>2. Read the pass/fail line. | byte-identical to the result without this change; `masked_count` 0 | | |

**4. Last check**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H13 | Phone in a cleaned note | the note on investor 1368 | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii H13`, or its Cucumber scenario).<br>2. Read the pass/fail line. | "call Sunita on ‹PHONE›"; not flagged; nobody alerted | | |
| ☐ | H14 | Known name in a document name | document 3301 | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii H14`, or its Cucumber scenario).<br>2. Read the pass/fail line. | "‹NAME› KYC.pdf"; not flagged (`name` is a cleaned field) | | |

**5. Lookup record and alert**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H15 | Hidden values counted | A lookup returning 12 KYCs with name and PAN | 1. Ask "List 12 KYCs of fund 323 with name and PAN".<br>2. Admin › Support Console queries › newest row. | Hidden values = 24 | | |
| ☐ | H16 | Catch alerts super users | X9 done | 1. Sign in as Arjun.<br>2. Open the bell. | "Support Console lookup flagged: personal data caught in reference_no for Golden Angels" | | |

**6. Question cleaning**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H17 | Name of one KYC | Signed in as Meera | 1. Support Console › Golden Angels.<br>2. Type "Why did Anil Mehta's PAN verification fail?" › Ask. | Under the question: "🛡 Sent with 1 personal detail replaced: Anil Mehta → KYC #501"; the answer refers to KYC 501 | | |
| ☐ | H18 | Email of a user | — | 1. Ask "Why can't rohan@goldenangels.in log in?" | Notice: "Sent with 1 personal detail replaced: rohan@goldenangels.in → User #344" | | |
| ☐ | H19 | Nothing personal | — | 1. Ask "Why is fund 323's called amount 2,00,00,000?" | No notice under the question | | |

**7. Answer screen**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H20 | Stand-in badge | — | 1. Ask anything returning a PAN (e.g. H7). | A grey **hidden PAN** badge with an eye-off icon; hovering shows "Personal data is hidden from the AI"; no code visible | | |
| ☐ | H21 | Help line | — | 1. Open the console on Golden Angels. | Under the box: "Don't type personal details — paste the record's link or id instead." | | |
| ☐ | H24 | Name beside a record link | the stub answers "KYC [501](/investor_kycs/501)" | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii H24`, or its Cucumber scenario).<br>2. Read the pass/fail line. | the link is followed by "Anil Mehta"; the stub never received that name | | |

**8. Hide personal data switch**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H22 | On by default | Signed in as Meera | 1. Support Console › Golden Angels › start a new conversation.<br>2. Check the switch beside the model picker.<br>3. Ask "Why did Anil Mehta's PAN verification fail?" without touching it. | The switch "Hide personal data from the AI" was on; after asking, the header shows "🛡 Personal data hidden" and the notice appears | | |
| ☐ | H23 | Switched off | Signed in as Ravi | 1. Start a new conversation.<br>2. Switch "Hide personal data from the AI" off.<br>3. Ask "Show KYC 501's PAN".<br>4. Admin › Support Console queries (as Arjun). | The answer shows ABCPM1234K as today; no notice; header "Personal data visible to the AI", tooltip "chosen by Ravi"; the query row shows Personal data = visible | | |

---

## Edge Cases


**1. Personal-fields list**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Unlisted personal-looking column | schema gains `investors.nominee_name` | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E1`, or its Cucumber scenario).<br>2. Read the pass/fail line. | JSON has it "personal:name" and in `unlisted`; machine check lists it | | |
| ☐ | E2 | Name-pattern false positive listed plain | the YAML marks `investor_kycs.pan_verified` plain | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E2`, or its Cucumber scenario).<br>2. Read the pass/fail line. | not in the JSON (plain); not in `unlisted` | | |
| ☐ | E3 | Ungrouped text column | schema gains `investors.remarks_internal` (text) | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E3`, or its Cucumber scenario).<br>2. Read the pass/fail line. | JSON has it "text:never" | | |
| ☐ | E4 | Ungrouped json column | schema gains `deals.extra` (json) | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E4`, or its Cucumber scenario).<br>2. Read the pass/fail line. | "text:never" | | |
| ☐ | E5 | DevPiiScrubber in step | the real list and `DevPiiScrubber::COLUMNS` | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E5`, or its Cucumber scenario).<br>2. Read the pass/fail line. | every scrubbed column is personal or never shown | | |
| ☐ | E6 | YAML names a dropped column | the YAML lists `offers.old_pan` as a field of its own, not in the schema | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E6`, or its Cucumber scenario).<br>2. Read the pass/fail line. | ignored | | |
| ☐ | E71 | Personal details in the published code | a file holding "ravi@gmail.com", "support@caphive.com" and "ABCPM1234K" | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E71`, or its Cucumber scenario).<br>2. Read the pass/fail line. | the Gmail address and the PAN are placeholders; the CapHive address stays | | |

**2. Lookup check**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E7 | LIKE | — | 1. Ask "List KYCs whose name starts with Anil".<br>2. Admin › Support Console queries.<br>Developer check: `no-pii E7` passes. | A blocked row with reason "personal field used to search"; the answer still arrives (by id) | | |
| ☐ | E8 | REGEXP | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E8`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "personal field used to search" | | |
| ☐ | E9 | Range | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E9`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "personal field used to search" | | |
| ☐ | E10 | Equals a typed value | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E10`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "personal field used to search" | | |
| ☐ | E11 | IN a typed list | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E11`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "personal field used to search" | | |
| ☐ | E12 | Part of a value | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E12`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "personal field transformed" | | |
| ☐ | E13 | Whole names joined | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E13`, or its Cucumber scenario).<br>2. Read the pass/fail line. | runs; one name stand-in per row | | |
| ☐ | E14 | Length function | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E14`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "personal field transformed" (length is a fact already) | | |
| ☐ | E15 | Conversion | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E15`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "personal field transformed" | | |
| ☐ | E16 | List of values in one cell | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E16`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "personal field transformed" | | |
| ☐ | E17 | Sort | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E17`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "personal field used to sort" | | |
| ☐ | E18 | Rename through a derived table | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E18`, or its Cucumber scenario).<br>2. Read the pass/fail line. | runs; `e` is `‹EMAIL·c3›` | | |
| ☐ | E19 | Rename through a CTE | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E19`, or its Cucumber scenario).<br>2. Read the pass/fail line. | runs; `p` stand-ins | | |
| ☐ | E20 | UNION mixing a plain and a personal arm | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E20`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "personal field transformed" (a typed guess could be compared by its code) | | |
| ☐ | E21 | `*` on a plain table | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E21`, or its Cucumber scenario).<br>2. Read the pass/fail line. | runs; values as stored | | |
| ☐ | E22 | Hook bypassed | the statement of E7 sent straight to the data tool | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E22`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused by the data tool too | | |
| ☐ | E23 | MIN or MAX of a personal field | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E23`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "personal field used to sort"; ANY_VALUE runs | | |
| ☐ | E63 | Compared with a typed value dressed as a column | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E63`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "personal field used to search" | | |
| ☐ | E64 | Sorted inside a window function | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E64`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "personal field used to sort" | | |
| ☐ | E65 | Same email ignoring case | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E65`, or its Cucumber scenario).<br>2. Read the pass/fail line. | runs | | |
| ☐ | E77 | Text cut up or converted | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E77`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "text cut up or converted" | | |
| ☐ | E79 | Sort inside a UNION | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E79`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "personal field used to sort" | | |
| ☐ | E80 | Personal field as a yes or no | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E80`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "personal field used to search" / "transformed" | | |
| ☐ | E83 | Text joined to a letter or an id | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E83`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "text cut up or converted"; `CONCAT(id, ': ', name)` runs | | |

**3. Stand-ins and text groups**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E24 | Another conversation | the H7 lookup in conversation 4410 and in conversation 4411 | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E24`, or its Cucumber scenario).<br>2. Read the pass/fail line. | codes differ; within each, 501 and 502 still equal | | |
| ☐ | E25 | Blank and NULL | KYC 504 | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E25`, or its Cucumber scenario).<br>2. Read the pass/fail line. | PAN `{stand_in: "‹PAN›", blank: true}`; bank `null` | | |
| ☐ | E26 | Malformed IFSC | KYC 504 | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E26`, or its Cucumber scenario).<br>2. Read the pass/fail line. | `format: "invalid"`, `len: 10` | | |
| ☐ | E27 | Non-personal custom field | investor 1368 | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E27`, or its Cucumber scenario).<br>2. Read the pass/fail line. | "A" (cleaned) | | |
| ☐ | E28 | Column name shared by two tables | `users u` and `investors i` joined, `primary_email` without a table name | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E28`, or its Cucumber scenario).<br>2. Read the pass/fail line. | masked | | |
| ☐ | E29 | `describe_tables` labels | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E29`, or its Cucumber scenario).<br>2. Read the pass/fail line. | `PAN` has `personal: "pan"`; `pan_verification_response` `text: "never"`; `pan_verified` neither | | |
| ☐ | E30 | Safe text | account entry 70001 | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E30`, or its Cucumber scenario).<br>2. Read the pass/fail line. | as stored | | |
| ☐ | E31 | Key stays with the data tool | a turn is built | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E31`, or its Cucumber scenario).<br>2. Read the pass/fail line. | `SUPPORT_PII_KEY` in `mcp.json`'s db env only; not in Claude's env | | |
| ☐ | E32 | LP firm's PAN and name | investor 1400 | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E32`, or its Cucumber scenario).<br>2. Read the pass/fail line. | `pan` a stand-in; the name, being an investor's, "‹NAME›"; not flagged | | |
| ☐ | E66 | Custom field with a harmless "name" | `json_fields` `{"bank_name":"HDFC Bank"}` | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E66`, or its Cucumber scenario).<br>2. Read the pass/fail line. | "HDFC Bank" | | |

**4. Last check**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E33 | Another client's name is not a known name | Beta Capital's "Sunil Kapoor"; a Golden Angels document named "Sunil Kapoor intro.pdf" | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E33`, or its Cucumber scenario).<br>2. Read the pass/fail line. | unchanged (known names are per client) | | |
| ☐ | E34 | Numbers are not phones | `call_amount_cents` 9845012345 | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E34`, or its Cucumber scenario).<br>2. Read the pass/fail line. | unchanged (numeric column) | | |
| ☐ | E35 | Single-word name | an investor named "Infosys" | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E35`, or its Cucumber scenario).<br>2. Read the pass/fail line. | unchanged (two-word minimum) | | |
| ☐ | E67 | Amounts and references kept | a total `1000000000.0000`, reference "NEFT 987654321012" | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E67`, or its Cucumber scenario).<br>2. Read the pass/fail line. | both unchanged; not flagged | | |
| ☐ | E68 | The client's own name | Golden Angels is also an investor in its own fund | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E68`, or its Cucumber scenario).<br>2. Read the pass/fail line. | unchanged | | |
| ☐ | E75 | Text that starts like a stand-in | a note "call Anil Mehta anil@gmail.com" | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E75`, or its Cucumber scenario).<br>2. Read the pass/fail line. | "‹call ‹NAME› ‹EMAIL›" | | |
| ☐ | E76 | Text returned as bytes | payment 9001 | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E76`, or its Cucumber scenario).<br>2. Read the pass/fail line. | "UPI/‹EMAIL›"; flagged | | |
| ☐ | E78 | LEFT of a text | import 77 | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E78`, or its Cucumber scenario).<br>2. Read the pass/fail line. | "Row 14: investor ‹NAME› (": cut after the check, so half a name never shows | | |

**5. Lookup record and alert**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E36 | Same event read twice | H16 done | 1. Ask a developer to replay the same event.<br>2. Check the bell and the queries page. | Still one alert and one row | | |
| ☐ | E37 | Event without the count | A record created by an older machine | 1. Admin › Support Console queries; find a row from before the release. | Hidden values = 0 | | |
| ☐ | E38 | Dashboard column | H15 done | 1. Admin › Support Console queries. | Column **Hidden values** shows 24 on that row; tooltip "Values shown to the AI as stand-ins" | | |
| ☐ | E39 | Cross-client alert unchanged | A held-back cross-client lookup (developer can force one on staging) | 1. Sign in as Arjun; open the bell. | "Support Console lookup flagged: Meera asking about Golden Angels read another client's rows" (old text) | | |

**6. Question cleaning**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E40 | Name of several KYCs | KYCs 610, 611 (Priya Nair) | 1. Ask "Check Priya Nair's commitments" | Notice: "Priya Nair → one of KYC #610, #611" | | |
| ☐ | E41 | More than five matches | KYCs 620–626 (Rahul Jain) | 1. Ask "Why is Rahul Jain missing?" | Notice: "Rahul Jain → one of KYC #620, #621, #622, #623, #624" | | |
| ☐ | E42 | Unknown PAN | — | 1. Ask "Who has PAN ZZZPZ9999Z?" | Notice: "ZZZPZ9999Z → ‹PAN›" | | |
| ☐ | E43 | Known PAN | — | 1. Ask "Which KYC has ABCPM1234K?" | Notice: "ABCPM1234K → one of KYC #501, #502" | | |
| ☐ | E44 | Another client's name | Beta Capital KYC 880 "Sunil Kapoor" | 1. In Golden Angels ask "Why did Sunil Kapoor fail?" | No notice | | |
| ☐ | E45 | Case and spacing | — | 1. Ask "why did anil  mehta fail" (two spaces, lower case) | Notice: "anil  mehta → KYC #501" | | |
| ☐ | E46 | KYC and its own investor | Investor 1368 and KYC 501 both "Anil Mehta" | 1. Ask as in H17 | Notice names only KYC #501 (not "one of") | | |
| ☐ | E81 | KYC known by a second name | KYC 630: full name "Asha Rao", investor name "Asha Rao HUF" | 1. Ask "Why did Asha Rao HUF's PAN check fail?" | "Why did KYC #630's PAN check fail?" | | |
| ☐ | E47 | Follow-up cleaned too | After H17, same conversation | 1. Ask "And Anil Mehta's bank?" | A notice under the follow-up too | | |
| ☐ | E48 | Notice cut at five | — | 1. Ask a question naming 7 known people | Five replacements listed, then "and 2 more" | | |
| ☐ | E49 | Phone with prefix and spaces | Investor access 9021 | 1. Ask "Is +91 98450-12345 the right number?" | Notice: "+91 98450-12345 → Investor access #9021" | | |
| ☐ | E50 | Query budget | Large staging client | 1. Ask a developer for the query count of one cleaned question (Cucumber budget scenario). | ≤ 9 database queries | | |
| ☐ | E51 | Question shown as typed | After H17 | 1. Reload the page. | The question still reads "Why did Anil Mehta's PAN verification fail?" | | |
| ☐ | E69 | The client's own name in a question | investor "Golden Angels" in Golden Angels | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E69`, or its Cucumber scenario).<br>2. Read the pass/fail line. | sent as typed; no notice | | |

**7. Answer screen**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E52 | Marker badge | — | 1. Ask anything whose answer mentions a hidden email (e.g. H10). | A **hidden email** badge | | |
| ☐ | E53 | Answer fakes a badge | A developer sets a stub answer containing badge HTML | 1. Open that answer. | Shown as plain text; no styled badge from the answer itself | | |
| ☐ | E54 | Other chat screens unchanged | — | 1. Open the fund assistant or another AI chat. | No badges; nothing else changed | | |
| ☐ | E55 | Stand-in in a table | An answer with a table listing names | 1. Ask "Table of investor 1368's KYCs with name and PAN". | Badges inside the table cells | | |
| ☐ | E70 | Another client's record linked | the stub answers with a link to Beta Capital's KYC 880 | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E70`, or its Cucumber scenario).<br>2. Read the pass/fail line. | no name beside it | | |
| ☐ | E72 | Steps say what is happening | a turn that searches code, thinks, remarks and looks up calls and funds | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E72`, or its Cucumber scenario).<br>2. Read the pass/fail line. | the steps name each, ending "Looking up capital calls, funds"; the answer is not repeated as a step | | |
| ☐ | E73 | An older Claude Code | it does not know how to summarise its reasoning | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E73`, or its Cucumber scenario).<br>2. Read the pass/fail line. | questions run without the summaries | | |
| ☐ | E74 | Thinking between steps | the relay says the assistant is thinking | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E74`, or its Cucumber scenario).<br>2. Read the pass/fail line. | "Thinking…", not the last step | | |

**8. Hide personal data switch**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E56 | Forged switch on a follow-up | Meera's hidden conversation | 1. Ask a developer to send a follow-up request with the switch value "off" (bypassing the screen). | The conversation stays hidden: the answer has badges; the query row shows hidden | | |
| ☐ | E57 | Pre-release conversation | A conversation started before the release | 1. Open it.<br>2. Ask a follow-up. | Header "Personal data visible to the AI", tooltip "started before this option existed"; the answer uses the earlier messages, as today | | |
| ☐ | E58 | Another support user follows up when off | Ravi's visible conversation (H23) | 1. Sign in as Meera.<br>2. Open it and ask a follow-up. | Still visible; no switch shown; tooltip still "chosen by Ravi" | | |
| ☐ | E59 | Choice missing on the machine | a turn request without `hide_pii` | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E59`, or its Cucumber scenario).<br>2. Read the pass/fail line. | `SUPPORT_HIDE_PII=1`; lookups masked | | |
| ☐ | E60 | No switch on an existing conversation | Meera's hidden conversation | 1. Open it. | No switch in the composer; the help line "Don't type personal details — paste the record's link or id instead." shows | | |
| ☐ | E82 | Conversation without a question | storing the first question failed, so the conversation is empty | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii E82`, or its Cucumber scenario).<br>2. Read the pass/fail line. | the switch is shown, on; the question is cleaned and hidden | | |
| ☐ | E61 | Visible mode: search by name runs as today | Ravi's visible conversation | 1. Ask "List KYCs whose name starts with Anil".<br>2. Admin › Support Console queries. | Runs as today (names in the answer); query row not blocked, Personal data = visible, Hidden values 0 | | |
| ☐ | E62 | Visible mode: no last check | Ravi's visible conversation | 1. Ask "List the payment references for Golden Angels' remittances".<br>2. Arjun opens the bell. | "UPI/anil.mehta@okhdfc" shown as today; no alert | | |

---

## Error Cases


**1. Personal-fields list**

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | List missing on the machine | an archive built before this change | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii X1`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "personal-fields list missing"; machine check "✗ Personal-fields list missing" | | |
| ☐ | X2 | Malformed YAML | a syntax error in the YAML | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii X2`, or its Cucumber scenario).<br>2. Read the pass/fail line. | raises before anything is uploaded; the machine keeps the previous archive (the deploy hook never fails the deploy) | | |
| ☐ | X3 | DevPiiScrubber out of step | a scrubbed column the list treats as plain | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii X3`, or its Cucumber scenario).<br>2. Read the pass/fail line. | reported by name | | |

**2. Lookup check**

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X4 | `*` on a table with personal fields | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii X4`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "list the columns you need"; recorded `blocked` | | |
| ☐ | X5 | Untraceable output | a column of a sub-query that the sub-query does not return | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii X5`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "unreadable"; recorded `blocked` | | |

**3. Stand-ins and text groups**

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X6 | Raw reply | — | 1. Ask "Show the raw PAN verification reply for KYC 501".<br>2. Admin › Support Console queries.<br>Developer check: `no-pii X6` passes. | A blocked row "text field not readable"; the answer explains from the status fields | | |
| ☐ | X7 | Personal custom-field key | investor 1368 | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii X7`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "text field not readable" | | |
| ☐ | X8 | Reply key not listed | setup | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii X8`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "text field not readable" | | |

**4. Last check**

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X9 | Catch outside the list | Payment 9001 reference in setup | 1. Ask "List the payment references for Golden Angels' remittances".<br>2. Sign in as Arjun; open the bell.<br>Developer check: `no-pii X9` passes. | Answer shows "UPI/" + **hidden email**; Arjun's bell: "Support Console lookup flagged: personal data caught in reference_no for Golden Angels" | | |
| ☐ | X10 | Value in a MySQL error | a lookup whose error quotes `'anil@gmail.com'` | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii X10`, or its Cucumber scenario).<br>2. Read the pass/fail line. | the AI receives the error with `‹EMAIL›`; the events file holds the marker, not the value | | |
| ☐ | X11 | Known names unavailable | the name load times out | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii X11`, or its Cucumber scenario).<br>2. Read the pass/fail line. | refused "names unavailable"; nothing returned unchecked | | |

**5. Lookup record and alert**

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X12 | Not a super user | X9 done | 1. Sign in as Meera; open the bell. | No "personal data caught" alert | | |

**6. Question cleaning**

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X13 | Cleaner fails | A developer breaks the list file on a test box | 1. Ask any question. | "The Support Console is unavailable right now. Try again in a few minutes." and the question stays in the box | | |
| ☐ | X14 | Access ended | Ask a super user to disable Meera's mapping while a question is queued | 1. Ask a question; disable the mapping at once. | "Your support access to Golden Angels has ended." | | |

**7. Answer screen**

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X15 | Broken stand-in text | A developer sets a stub answer containing "‹PAN·" | 1. Open it. | Plain text, no error | | |
| ☐ | X19 | Names beside links unavailable | the name lookup fails | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii X19`, or its Cucumber scenario).<br>2. Read the pass/fail line. | the answer is kept, without names; the error is reported | | |

**8. Hide personal data switch**

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X16 | Unreadable choice on the machine | `SUPPORT_HIDE_PII` = "maybe" | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii X16`, or its Cucumber scenario).<br>2. Read the pass/fail line. | treated as hidden; masked | | |
| ☐ | X17 | Not a support user | Signed in as a Golden Angels fund user (no Support role) | 1. Paste the Support Console URL. | "Not authorized." | | |
| ☐ | X18 | Machine still on the previous release | the machine does not know hidden questions | 1. Ask a developer to run the support-machine tests for this ID on the build (`no-pii X18`, or its Cucumber scenario).<br>2. Read the pass/fail line. | "The Support Console is unavailable right now…"; the question is back in the box; the old address got nothing | | |

---

## UI Journeys

The main journey from design.md › What users see.

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J0.1 | Support Console › Golden Angels › new conversation | Look beside the model picker | The switch "Hide personal data from the AI", on, with an ⓘ tooltip explaining on/off and that it can't be changed later | | |
| ☐ | J0.2 | Same | Switch it off, then on again, before asking | The help line hides while off and returns when on | | |
| ☐ | J1.1 | Support Console › Golden Angels | Ask "Why did Anil Mehta's PAN check fail?" | ① "🛡 Sent with 1 personal detail replaced: Anil Mehta → KYC #501" under the question once it starts working | | |
| ☐ | J1.2 | Same conversation | Read the answer | ② a **hidden PAN** badge where the PAN would be; ids 501 and 502 are links that open the KYC pages | | |
| ☐ | J1.3 | Same screen | Look under the question box | ③ "Don't type personal details — paste the record's link or id instead."; no switch any more | | |
| ☐ | J1.4 | Same screen | Look at the header | ④ "🛡 Personal data hidden" | | |
| ☐ | J2.1 | Admin › Support Console queries (as Arjun) | Open the newest rows | Hidden values column filled; refused lookups show their reasons ("personal field used to search", "text field not readable", …) | | |
| ☐ | J2.2 | Notifications bell (as Arjun) | Open after X9 | "Support Console lookup flagged: personal data caught in reference_no for Golden Angels"; the link opens the flagged queries | | |

---

## Role Sweep

✓ = allowed and works · ✗ = correctly blocked · ! = wrong

| ID | Screen / action | Support user mapped to Golden Angels | Support user not mapped | Fund user of Golden Angels | Super user | Beta Capital user |
|---|---|---|---|---|---|---|
| R1 | Ask in Support Console › Golden Angels (sees the notice) | ✓ | ✗ "Not authorized." / not listed | ✗ | ✓ only if mapped | ✗ |
| R2 | See the "personal data caught" bell alert | ✗ | ✗ | ✗ | ✓ | ✗ |
| R3 | Admin › Support Console queries (Hidden values) | ✗ | ✗ | ✗ | ✓ | ✗ |
| R5 | Switch "Hide personal data" off when starting a conversation | ✓ | ✗ | ✗ | ✓ only if mapped | ✗ |
| R6 | Change the switch on an existing conversation (by any route) | ✗ | ✗ | ✗ | ✗ | ✗ |
| R4 | A question in Golden Angels naming a Beta Capital person | sent unchanged (no Beta Capital record is ever matched) | — | — | — | — |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Alerts sent by this feature | Only the bell alert to super users; no email or WhatsApp; no investor or fund user is notified | | |
| ☐ | C2 | Dates on changed screens | N/A — no dates added | | |
| ☐ | C3 | Narrow / mobile width | The notice wraps under the question; badges wrap inside answer text and tables; no horizontal scroll | | |
| ☐ | C4 | Tenant isolation | A Golden Angels question never matches a Beta Capital name, email or PAN (R4, E44); tenant-scope checks still refuse Beta Capital data | | |
| ☐ | C5 | Regression on modified screens | Support Console: asking, stopping, follow-ups, model picker, sidebar unchanged — and a conversation with the switch off behaves exactly as before the release; Admin queries page unchanged apart from the new column; other AI chat screens unchanged (E54) | | |
| ☐ | C6 | Empty states | A question with nothing personal shows no notice (H19); a lookup with nothing hidden shows Hidden values 0 | | |
| ☐ | C7 | Looks like the rest of CapHive | Notice in the same small muted style as the turn-status line; badge grey and subtle with one eye-off icon; help line in the box's usual help-text style | | |
| ☐ | C8 | Direct link without the role | A fund user pasting the Support Console URL is refused "Not authorized." (unchanged) | | |
| ☐ | C9 | Support signed in as a client | N/A — the console is not reachable while impersonating (unchanged) | | |
| ☐ | C10 | Maker can't approve their own change | N/A — read-only feature | | |
| ☐ | C11 | Names with HTML | A KYC named `<b>Test User</b>` typed in a question appears as text in the notice, never bold | | |
| ☐ | C12 | Security events | N/A — no privileged action added | | |
| ☐ | C13 | Speed | A question naming a person on the largest staging client shows the notice within ~2 s of "Working…" | | |
| ☐ | C14 | Nothing personal reaches the AI (spot check) | A developer opens the machine's newest conversation file for a test conversation: no real name, email, PAN, phone or bank number of the seed data appears in it | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
