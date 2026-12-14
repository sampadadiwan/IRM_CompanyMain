# Template Check — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match [business-rules.md](business-rules.md), so a failure
> maps straight to its automated test.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey
step · **R** = Role sweep · **C** = Cross-cutting check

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
| Environment | staging_in (dev.altconnects.com) |
| Accounts | Meera Iyer (Golden Angels, may edit templates); Priya Nair (Golden Angels, uploaded the templates); Arjun Rao (Golden Angels, view-only on documents) |
| Second entity | Omar Khan, company admin of Northwind Capital |
| Seed data | Fund Alpha AIF I; commitments D1234 (Delta LLP, KYC "UBO No" = 2) and K5678 (Kappa Trust, "UBO No" = 3); 10 more commitments; template files from the developer's fixture folder (`fatca_broken.docx`, `fatca_fixed.docx`, `clean.docx`, `no_end.docx`, one file per rule) |
| "FATCA check" | Uploaded by Priya **before** the release (ask a developer to load it without the check, as it would have been before the release), with 12 documents generated, 2 sent for e-signature |
| Support Assistant | On for Golden Angels; Meera uses the web chat ("Need help?") |
| Background work | Check now = button on the template page. Backfill = ask a developer to run the backfill task (dry run, then with EXECUTE=1) |
| Templates with problems | Uploads are always checked. For rows that need a stored template with problems, ask a developer to load it without the check (as before the release) |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Broken template refused | Meera signed in | 1. Alpha AIF I › Documents › New Document 2. Template on 3. Choose `fatca_broken.docx` 4. Save | Not saved; red box "This template has 7 problems the merge engine cannot handle."; 7 rows with Where / Field / Fix | | |
| ☐ | H2 | Clean template saved | — | Same with `clean.docx` | Saved; Template check card "✓ No problems found", checked time, "20 values, 1 condition, 1 loop" | | |
| ☐ | H3 | FATCA problems are right | — | Read H1's rows | 4 rows "Delete the =" (warning, auto-fix); 1 row on "Date: Place:" two block fields (stops generation, auto-fix); 2 rows text beside a block field ("…Entity 2", "Date: Place:") | | |
| ☐ | H4 | Check now | "FATCA check" shows "Not checked yet" | 1. Open it 2. Click Check now | Card shows "Checking…", then "⚠ 7 problems found" without reloading | | |
| ☐ | H5 | Clean template generates quietly | `clean.docx` template on Alpha AIF I | Generate for the 10 commitments | 10 documents; no extra message | | |
| ☐ | H6 | Warning template warns once | Template with 4 "=" problems (loaded by a developer, as before the release) | Generate for 10 commitments | 10 documents; ONE message "Template '<name>' has 4 problems that can put wrong content in documents — open its Template check." | | |
| ☐ | H7 | Stop template skipped | `no_end` template (loaded by a developer) + a clean template | Generate for 10 commitments | No document from `no_end`; ONE message "'<name>' was not generated: the section starting «investor_kyc.individual?:if» has no end"; 10 documents from the clean one | | |
| ☐ | H8 | Never-checked template | "FATCA check" not checked | Generate for D1234 | Document generated; one warning; the template's card now shows a result | | |
| ☐ | H9 | FATCA fixed by the assistant | After H14 | Download "FATCA check"; open in Word; Alt+F9 | No field starts "=…:if/endIf"; "Entity 2" heading and "Date: Place:" each on their own line, fields on lines of their own; wording identical | | |
| ☐ | H10 | Every fixable kind | Template with one of each fixable problem | Ask the assistant to fix; "yes, overwrite" | 7 changes listed; card ✓ | | |
| ☐ | H11 | Assistant checks a template | Meera in the chat | Ask "What's wrong with the FATCA check template?" | Answer lists the problems and quotes `=investor_kyc.custom_fields.compare_ubo_no_gteq_3:if` | | |
| ☐ | H12 | Why a page printed | — | Ask "Why did the UBO 3 page print for Delta LLP?" | Answer: UBO 2 condition Yes, UBO 3 condition No, and the "=" / shared line explains why it printed; no KYC values (PAN etc.) quoted | | |
| ☐ | H13 | Overwrite warning | — | Ask "Fix the FATCA check template" | Template unchanged; warning names the template and folder, 6 changes, 55 words before and after, 12 generated, 2 out for e-signature or signed (won't change), copy "FATCA check (before fix <date time>)", ends Reply "yes, overwrite" | | |
| ☐ | H14 | Confirmed fix | H13 just shown | Reply "yes, overwrite" within 2 minutes | Answer lists 6 changes with links to the template and the copy; card ✓; template History shows "Fixed by Meera Iyer via the Support Assistant"; copy is in the same folder and not a template | | |
| ☐ | H15 | Uploader told | H14 | Sign in as Priya | Bell: "Meera Iyer fixed 'FATCA check' through the Support Assistant" with a link to the copy | | |
| ☐ | H16 | Copy never used | H14 | Generate FATCA documents for Alpha AIF I | Only "FATCA check" used; the copy is never offered | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Replace with broken file | Template "Clean T" with `clean.docx` | Edit; choose `fatca_broken.docx`; Save | Refused; downloading "Clean T" still gives the clean file; card still ✓ | | |
| ☐ | E2 | Rename only | "FATCA check" card ⚠ 7 | Rename to "FATCA check v1"; Save | Saved; card unchanged | | |
| ☐ | E3 | PDF template | — | New Document, Template on, a PDF; Save | Saved; no card | | |
| ☐ | E4 | Non-template Word | — | New Document, Template off, `fatca_broken.docx` | Saved; no card | | |
| ☐ | E5 | 50 problems | — | Upload `fifty.docx` as template | 50 rows, no "more" line | | |
| ☐ | E6 | 51 problems | — | Upload `fifty_one.docx` | 50 rows + "…and 1 more problem" | | |
| ☐ | E7 | Over 25 MB | — | Upload a 26 MB .docx as template | Refused: "too large to check (over 25 MB)" | | |
| ☐ | E8 | Markup shows as text | — | Upload the "<b>Total</b>" fixture | Row shows `<b>Total</b>` literally, not bold | | |
| ☐ | E9 | :elsif and :elsIf | — | Upload the else-if fixture | No problems | | |
| ☐ | E10 | :elseIf | — | Upload | Rule-2 row "Use :elsif", auto-fix | | |
| ☐ | E11 | :unless | — | Upload | Rule-2 row "Use the opposite condition with :if", not auto-fix | | |
| ☐ | E12 | :endif lowercase | — | Upload | One rule-2 row; no "no end" row | | |
| ☐ | E13 | Bare field | — | Upload `investor_kyc.PAN` fixture | Rule-3 row "Add = at the start" | | |
| ☐ | E14 | No format switch | — | Upload | Rule-4 row, auto-fix | | |
| ☐ | E15 | Space in name | — | Upload `"=collected amount"` fixture | Rule-4 row, not auto-fix | | |
| ☐ | E16 | Typed «…» | — | Upload | Rule-5 row, auto-fix | | |
| ☐ | E17 | No end | — | Upload `no_end.docx` | Rule-6 row, stops generation | | |
| ☐ | E18 | Stray end | — | Upload | Rule-7 row, warning | | |
| ☐ | E19 | Crossed sections | — | Upload | Rule-8 row, stops generation | | |
| ☐ | E20 | End name differs | — | Upload | One row "«y:endIf» does not match the open section «x:if»" | | |
| ☐ | E21 | Same-line section | — | Upload "Dear «x:if»Mr «x:endIf»Rao" | No problems | | |
| ☐ | E22 | Every keyword | — | Upload `clean.docx` | No problems | | |
| ☐ | E23 | Header field | — | Upload header fixture | Row's Where starts "Header:" | | |
| ☐ | E24 | Table-row line | — | Upload row fixture | Rule-10 row, not auto-fix ("table row") | | |
| ☐ | E25 | Backfill dry run | 3 Golden Angels templates, none checked | Developer runs the dry run for Golden Angels | Report "3 checked, 1 with problems (rule 1: 1)"; cards still "Not checked yet" | | |
| ☐ | E26 | Backfill execute | Same | Developer runs with EXECUTE=1 | All 3 cards show a result; no file changed; no notification | | |
| ☐ | E27 | Two warning templates | Two templates with problems | One run | Two warnings, one per template | | |
| ☐ | E28 | Stop × 10 | `no_end` + 10 commitments | Run | Exactly one message | | |
| ☐ | E29 | Replaced with clean file | Checked ⚠ template replaced with `clean.docx` | Run | No warning | | |
| ☐ | E30 | Check now twice | Card open | Click Check now twice within a minute | One new result only | | |
| ☐ | E31 | Evergreen order template | `no_end` as order template | Generate the order document | Fails with the plain problem text | | |
| ☐ | E32 | Fixed FATCA end to end | `fatca_fixed.docx` | Generate for D1234 and K5678 | D1234: no "Entity 3" heading; K5678: has it | | |
| ☐ | E33 | Text-beside-field only | "Date:" on an endIf line | Generate for D1234 | Generated; one warning | | |
| ☐ | E34 | Unreadable stored file | Developer stores a broken file | Run | Behaves as before (engine's own error) | | |
| ☐ | E35 | Numbered line split | "5.2 Date: «x:endIf»" | Fix + confirm | "5.2 Date:" keeps its number | | |
| ☐ | E36 | Two fields + text | "Date: Place: «a:endIf» «b:if»" | Fix + confirm | Three lines: text / «a:endIf» / «b:if» | | |
| ☐ | E37 | :unless left | "=" problem + :unless | Fix + confirm | "=" fixed; :unless listed "needs a person" | | |
| ☐ | E38 | Space name left | Bare field + space name | Fix + confirm | Bare field fixed; space name listed | | |
| ☐ | E39 | Row line left | "=" + table-row line | Fix + confirm | "=" fixed; row listed | | |
| ☐ | E40 | Only unfixable | `no_end.docx` | Ask to fix | No warning; explains adding the end in Word | | |
| ☐ | E41 | Field code in pieces | Fixture with split field code | Fix + confirm | Field reads `x:if` | | |
| ☐ | E42 | Header fix | Header "=" field | Fix + confirm | Header field fixed | | |
| ☐ | E43 | Missing field | `ubo_nmbr` fixture | Ask with D1234 | "does not exist on this record — prints blank" | | |
| ☐ | E44 | KYC and fund records | KYC and fund templates | Ask with Delta LLP's KYC; with Alpha AIF I | Conditions shown for each | | |
| ☐ | E45 | Other record type | Call notice template | Ask with a capital call | "a record check is not available for this kind of template"; problems still listed | | |
| ☐ | E46 | Non-template question | — | Ask about a call amount | Normal answer (developer confirms the guide was not loaded in the read log) | | |
| ☐ | E47 | Other internal names removed | — | H11 | No code names other than the field names | | |
| ☐ | E48 | Not yet checked | "FATCA check" not checked | H11 | Card now shows ⚠ 7 | | |
| ☐ | E49 | Declines | H13 shown | Reply "no, leave it" | "OK, I've left the template as it is."; nothing changes | | |
| ☐ | E50 | Partly fixable | 2 "=" + 1 no-end | Fix + confirm | 2 fixed; answer says the no-end section needs a person; card ⚠ 1 | | |
| ☐ | E51 | Nothing fixable | `no_end.docx` | Ask to fix | No warning, no copy | | |
| ☐ | E52 | Already clean | `clean.docx` | Ask to fix | "This template has no problems to fix"; no copy | | |
| ☐ | E53 | Two previews | Ask to fix twice | Confirm the first, then the second | First applied; second refused and a fresh warning shown | | |
| ☐ | E54 | Just inside 15 minutes | Preview at 14:20:00 | Confirm at 14:34:59 | Applied | | |
| ☐ | E55 | WhatsApp | Meera on WhatsApp | Ask to fix | Explains the fix and that fixing is done in the web chat; nothing changes | | |
| ☐ | E56 | External AI client | Golden Angels AI client connected | List tools; check "FATCA check" | Check lookup works; no fix tool listed | | |
| ☐ | E57 | PDF template | — | Ask to check a PDF template | "This is not a Word template; only Word templates are checked" | | |
| ☐ | E58 | Same name twice | "FATCA check" on Fund I and Fund II | Ask by name | Both listed with fund; asks which | | |
| ☐ | E59 | Fix Me refuses "=…:if" | Developer, rails console | `DocxWorkspace.new(doc).insert_merge_field_paragraph!("word/document.xml", 0, position: "after", expression: "=x:if", display_text: "x")` | ArgumentError: "block fields never start with \"=\"" | | |
| ☐ | E60 | Fix Me draft checked | Template with a bare field | Run Fix Me | Result shows "Template check: 1 problem" | | |
| ☐ | E61 | Fixer is the uploader | Meera uploaded the template | Meera fixes it | No bell for Meera | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Not a Word file | Text file renamed .docx | Upload as template | Refused: "The file is not a readable Word document" | | |
| ☐ | X2 | Stored template, same broken file again | "FATCA check" card ⚠ 7 | Edit; upload `fatca_broken.docx` again; Save | Refused with the 7 rows; stored file unchanged | | |
| ☐ | X3 | Zip with no body | Developer's fixture | Upload as template | Refused: "The file is not a readable Word document" | | |
| ☐ | X4 | Engine behaves as the rules say | Developer runs the drift feature | — | Green | | |
| ☐ | X5 | View-only Check now | Arjun | Open "FATCA check"; paste the Check now URL as a POST (developer) | No button; refused | | |
| ☐ | X6 | Other firm | Omar | Paste Golden Angels' template URL / Check now | Not found | | |
| ☐ | X7 | Rights removed before job | Developer removes Meera's edit right after she clicks | — | Card unchanged; no new result | | |
| ☐ | X8 | Error email | H7 | Check Meera's email | Error email lists "'<name>' was not generated: …" | | |
| ☐ | X9 | Unsafe split | "Place:«a:endIf»Mumbai" + an "=" problem | Fix + confirm | "=" fixed; that line "could not be fixed safely"; words unchanged | | |
| ☐ | X10 | Template not visible | Arjun, template in a folder he can't open | Ask about it | Fixed access reply | | |
| ☐ | X11 | Field that would write | `=capital_commitment.touch` fixture | Ask with D1234 | "could not be evaluated"; D1234's "updated" time unchanged | | |
| ☐ | X12 | Record not visible | Arjun, D1234 in a fund he can't see | Ask with D1234 | Fixed access reply | | |
| ☐ | X13 | View-only fix | Arjun | Ask to fix "FATCA check" | Fixed access reply; no change | | |
| ☐ | X14 | Reference used in another chat | Developer scripts it | — | Refused; nothing changes | | |
| ☐ | X15 | Other firm's template | Omar's chat | Ask to fix Golden Angels' template by id | Not found or no access | | |
| ☐ | X16 | Expired | Preview at 14:20:00 | Confirm at 14:35:01 | Nothing changes; fresh warning | | |
| ☐ | X17 | File changed | Priya replaces the file after Meera's preview | Meera confirms | Nothing changes; fresh warning for the new file | | |
| ☐ | X18 | Support signed in as Meera | Support impersonates Meera | Open the chat | Support Assistant refused | | |
| ☐ | X19 | Apply in the same answer | Developer scripts it | — | Only the warning shown; template unchanged | | |
| ☐ | X20 | Apply twice | After H14, developer replays the confirmation | — | "That fix was already applied."; no second copy | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Template page | Open "FATCA check" | ① "checked <date time>" or "Not checked yet" | | |
| ☐ | J1.2 | Template check card | Read the summary | ② ✓ green or ⚠ amber with counts | | |
| ☐ | J1.3 | Card rows | Hover the ⓘ on title and each column | ③ Where / Field / Fix with tooltips | | |
| ☐ | J1.4 | Card footer | Click Check now (Meera) | ④ "Checking…", then the result without reload | | |
| ☐ | J2.1 | New Document form | Save a broken template | Red box + problem rows + "Alt+F9 shows field codes" | | |
| ☐ | J3.1 | Generation result | Run with a warning template | Toast + one warning | | |
| ☐ | J4.1 | Chat | Ask why a page printed | Explanation with field names | | |
| ☐ | J4.2 | Chat | Ask to fix | Overwrite warning, unchanged template | | |
| ☐ | J4.3 | Chat | Reply "yes, overwrite" | Changes + links; card ✓ | | |
| ☐ | J4.4 | Bell (Priya) | Open notifications | "Template fixed" with copy link | | |

---

## Role Sweep

| ID | Screen / action | Meera (may edit) | Arjun (view only) | Priya (uploader) | Omar (other firm) |
|---|---|---|---|---|---|
| R1 | See the Template check card | | | | |
| R2 | Click Check now | | | | |
| R3 | Upload / replace a template (check runs) | | | | |
| R4 | Ask the assistant to check a template | | | | |
| R5 | Ask with a record (record check) | | | | |
| R6 | Ask the assistant to fix (preview) | | | | |
| R7 | Confirm the fix | | | | |

- Expected: Meera ✓ all; Arjun ✓ R1, R4, R5 (records he can see), ✗ R2, R3, R6, R7; Priya as Meera if
  she may edit; Omar ✗ all.

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Error email from a skipped template | Correct recipient; dates shown as `Dec 08, 2026` | | |
| ☐ | C2 | Dates on the card and copy name | Locale format (e.g. `08/12/2026 14:35` for en) | | |
| ☐ | C3 | Narrow / mobile width | Card rows wrap; no horizontal scroll; Check now reachable | | |
| ☐ | C4 | Tenant isolation | Omar can't see Golden Angels' cards, results or copies by any URL or chat | | |
| ☐ | C5 | Regression | Document page, document form, Fix Me, generation, Support Assistant answers all work as before for clean templates | | |
| ☐ | C6 | Empty state | Never-checked template shows "Not checked yet" and What's next | | |
| ☐ | C7 | Looks like CapHive | Card matches the Fix Me card style; form errors match existing form errors | | |
| ☐ | C8 | Direct link without the role | Arjun's direct Check now POST refused | | |
| ☐ | C9 | Support signed in as a client | Support Assistant not available (X18); Check now allowed | | |
| ☐ | C10 | Maker can't approve own change | N/A — no money or payout details | | |
| ☐ | C11 | Names with HTML | A template named `<b>Test</b>` shows the tags as text on the card, in the chat and in the copy name | | |
| ☐ | C12 | Security events | N/A — no credential/role/access change; the template's History shows the fix | | |
| ☐ | C13 | No full page reloads | Check now updates only the card | | |
| ☐ | C14 | Explains itself | Card title ⓘ, column tooltips, What's next line | | |
| ☐ | C15 | Speed | Template page opens as fast as before; upload of FATCA takes < 2 s more | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
