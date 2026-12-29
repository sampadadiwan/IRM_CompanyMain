# Brakeman triage

**Date:** 2026-12-29 · **Code:** `main`, in branch `security-scan-triage` · **Status:** F1, F2, F3 (log mode only), H4 and both items in section 6 are fixed. See section 8. Sections 1–7 describe the code before the fixes.

## 1. The answer

- **Nothing found lets an outsider run code or inject SQL.**
- **Two real faults**, both in the warnings Brakeman rates as least certain: script injection through page links, and report links that accept any address.
- **One real remaining risk:** older formulas are still evaluated without the strict check.
- **Waived findings:** none is exploitable by an ordinary user. The waiver file needs a clean-up.

| Set | Count | Real | Worth hardening | False alarm or valid |
|---|---|---|---|---|
| High | 12 | 1 (formulas) | 2 | 9 |
| Medium | 37 | 0 | 2 | 35 |
| Weak | 49 | 2 | 1 (covers 2 warnings) | the rest |
| Waived, still matching code | 14 | 1 (same formula risk) | 1 | 12 |
| Waived, matching nothing | 48 | delete | — | — |

**How this was checked:** by reading code. Nothing was run in a browser and no Cucumber was run, so the two real faults are not yet reproduced.

## 2. Key terms

| Term | Meaning |
|---|---|
| Brakeman | A tool that reads the code and warns about risky patterns |
| Confidence | How sure Brakeman is about the pattern, not how bad the damage is |
| Waiver | An entry in `config/brakeman.ignore` that hides a warning |
| XSS (script injection) | An attacker's script runs in another user's browser |
| Eval | Running stored text as Ruby code |

## 3. Fix list, in order

```mermaid
flowchart LR
    F1["F1 page link injection"] --> F2["F2 report links"]
    F2 --> F3["F3 formula check"]
    F3 --> H["H1–H6 hardening"]
    H --> W["W1 waiver clean-up"]
```

| # | Fix | Severity | What a user notices | Effort |
|---|---|---|---|---|
| F1 | Escape the frame id in page links | High | Nothing | 2–3 h |
| F2 | Only link report addresses that are safe | High | Nothing for normal reports | 1–2 h |
| F3 | Move formulas to the strict check | Medium | Nothing, if the log stays clean | 1 h + a month and quarter end of logs |
| H1–H6 | Small hardening | Low | Nothing | 3–4 h |
| W1 | Clean the waiver file | Low | Nothing | 1–2 h |

Effort is Claude's working time including test runs. Paths below are under `app/packs/`.

### F1. Script injection through page links

| | |
|---|---|
| **Fault** | `params[:frame]`, `params[:widget_id]` and `params[:report_id]` go unescaped into the HTML of the page number links |
| **Where** | `core/access_rights/views/access_rights/_index.html.erb`; `core/documents/views/documents/index.html.erb` and `_tree_view.html.erb`; `with_frame` in `core/base/helpers/reports_helper.rb`, used by `funds/funds/views/fund_units/_index.html.erb` and the KYC list |
| **Attack** | A user clicks a crafted link; the script runs as that user. The content security policy only reports, so it does not block it |
| **Fix** | One helper that HTML-escapes the value, used by every `anchor_string`. Also check the other places that build a turbo frame id from the address |
| **Why nothing breaks** | Normal ids contain no special characters, so the HTML is identical |
| **Proof** | New scenario in `features/security/` with a hostile frame value; run `core/access_rights.feature`, the documents features, `security/lp_lists_only_own_rows.feature` |
| **Also** | `features/security/allowlists/raw_output_of_dynamic_values.yml` waives these lines as "no user text". Correct that reason |

### F2. Report links accept any address

| | |
|---|---|
| **Fault** | `core/base/views/reports/show.html.erb` links `@report.url` with no check; any member of the firm can create a report |
| **Attack** | A `javascript:` address runs when a colleague clicks it |
| **Fix** | Show a link only when the address starts with a single `/`, `http://` or `https://`; otherwise plain text. Validate only when the address changes |
| **Why nothing breaks** | Existing reports stay editable; normal links look the same |
| **Proof** | Scenarios in `features/reports/report.feature` |
| **Check first** | Count stored reports whose address has another form |

### F3. Older formulas are still evaluated on a blocklist

| | |
|---|---|
| **Fault** | `FormulaSandbox.mode` is `off` unless `FORMULA_SANDBOX` is set; no setting found in the repo (servers not checked) |
| **Already safe** | New and edited formulas are checked against the strict list; only support staff can write fund formulas |
| **Fix** | Run `formula_sandbox:audit` (dry run), set `log` through a month end and a quarter end, then `enforce`. This is the plan in `post_deploy_steps/owasp-top10-2026-11.md` |
| **Why nothing breaks** | `enforce` is set only after the log shows no `would_reject` |
| **Proof** | `security/formula_sandbox.feature`, `formula_sandbox_new_and_edited.feature` |

### Hardening

| # | Item | Fix | Proof |
|---|---|---|---|
| H1 | Report grid turns the report address into a class (`reports_controller.rb`); a bad value gives an error page | `ApplicationRecord.model_class_from_param`, 404 when unknown | No scenario found; add one |
| H2 | A free-text form type name gives an error page (`FormTypePolicy#configure_grids?`) | `safe_constantize` | `core/custom_grid_view_*.feature`, `custom_form_editor.feature` |
| H3 | Import job turns `import_type` into a class | Allow only subclasses of `ImportServiceBase`. Do **not** allow-list `ImportUpload::TYPES`: some uploads in use are not in it | Import features |
| H4 | `HEAD` request reaches the merge branch of `entities_controller.rb` and `investors_controller.rb`, without the form token check | `request.get? \|\| request.head?` | Add one scenario |
| H5 | `with_bulk_actions.rb` has an inverted condition around a request value; harmless today | Remove the branch and always use the controller's job | `security/bulk_actions_authorization.feature` |
| H6 | `evergreen_ops_mailer.rb` turns a record type into a class; only the app sets it | **No change** (mailers are not to be touched); waive with that reason | — |

## 4. All 12 high-confidence warnings

| Warning | Count | Verdict | Reason |
|---|---|---|---|
| SQL, `investment_opportunities/helpers/io_helper.rb` | 4 | False alarm | Only the database's own true and false values |
| SQL, `debt/services/loan_compliance_rows.rb` | 2 | False alarm | Currency codes quoted; rates are numbers |
| Render path, `entities/dashboard.html.erb` | 1 | False alarm | Dashboard name checked against a list |
| Class from input, `support_agent_chats_controller.rb` | 1 | False alarm | Record is authorised before use |
| Class from input, `validation_rules_controller.rb` | 1 | False alarm | Model name checked against a list (see section 6) |
| Class from input, `with_bulk_actions.rb` | 1 | Hardening | H5 |
| Class from input, `evergreen_ops_mailer.rb` | 1 | Hardening, waive | H6 |
| Eval, `formula_sandbox.rb` | 1 | Real remaining risk | F3 |

## 5. Waived findings

| Waived finding | Reason on file | Verdict |
|---|---|---|
| Eval, `generate_portfolio_numbers_for_fund.rb` | Fallback, refused in enforce mode | Partly valid: depends on F3 |
| `import_upload_job.rb` constantize | **None** | Cannot run code; see H3 |
| `capital_commitment.rb` update_all | **None** | Safe: the value is a database sum |
| `secondary_sales_controller.rb` public_send (2) | Allow-list | Valid |
| `report_builder_pivot_aggregator.rb` (2) | Names from the model | Valid but incomplete: group-by columns are allow-listed too |
| `permissions_controller.rb` mass assignment | Pundit authorised | Valid |
| `with_custom_field.rb` | Key is quoted | Valid |
| `ransacker_amounts.rb` | Internal configuration | Valid |
| `account_entry.rb` | Numeric exchange rate | Valid |
| `user.rb`, `investors_controller.rb` (2) | Bound values | Valid |
| `entity_db_dump_job.rb` | Fixed script path | Valid |

### W1. Clean-up

- Delete the 48 entries that match nothing (42 have no reason).
- Do not copy old waivers back: some of that code changed and now shows as an open warning, so judge it again.
- Give the 2 active entries without a reason one.
- Waive each false alarm above with a written reason, so a new warning stands out.

## 6. Found along the way (not Brakeman warnings)

| Item | Detail | Status |
|---|---|---|
| Rule check reads records without a permission check | `validation_rules_controller.rb` finds a record by firm only, so staff without access to a fund could see its rule messages. Fix: check `show?` on saved records, then run `core/validation_rule_engine.feature` | Not reproduced |
| Entity merge ends in an error | `entities_controller.rb` redirects to `new_entity`, which is not defined; it should be the retained entity. The merge has already run by then | Read in code, not reproduced |

## 7. How to show nothing broke

| Step | Why |
|---|---|
| Write the failing scenario first for F1 and F2 | Proves the fault is real |
| Run only the features named above | They cover the changed screens |
| Run Brakeman again | Confirms the warning is gone and nothing new appeared |

Run the scan with:

```bash
brakeman --skip-files mobile/,cucumber_dashboard/
```

## 8. What was fixed

| Item | Change | Scenario in `features/security/brakeman_triage_fixes.feature` |
|---|---|---|
| F1 page links | `pager_anchor` escapes the frame name in every variable page link | BT1-1, BT1-2 |
| F2 report links | `linkable_url?` links only paths, `http` and `https` | BT2-1, BT2-2 |
| F3 formulas | `FORMULA_SANDBOX=log` for India production, US production and India staging. **Not enforced yet** | Existing formula features |
| H4 `HEAD` on merge screens | Treated like `GET` | BT5-1 |
| Rule check permission | The user must be allowed the record and its fund; a posted `id` is ignored | BT3-1 to BT3-5 |
| Entity merge error | Redirects to the kept entity | BT4-1 |

The fault behind each of BT1-1, BT2-1, BT3-1, BT4-1 and BT5-1 was reproduced on the old code before the fix.

| Check | Result |
|---|---|
| Related Cucumber features | 800 of 800 passed; after the review fixes, the 78 rule, triage and drift scenarios passed |
| Brakeman, app code | 98 → 94 open warnings |
| Warnings that show as new | 3 weak XSS on the edited page links. The value is escaped; waive under W1 |

**Still to do**

- Watch the logs for `would_reject` through a month end and a quarter end, then set `enforce`.
- H1, H2, H3, H5 and the waiver clean-up (W1).
- **Rule checks, other posted records:** only the fund is checked. An `investor_id` or `investment_instrument_id` of another firm is still read by the rules. Confirm group-company use before refusing them.
- **Report addresses in frames:** `report_insights/_overview` and `reports/_composite` load a report's address as a frame `src`, so an outside `https` address is fetched into the page. Limit these two to paths on this site, after checking stored addresses. Found by reading code, not reproduced.
- **Before `enforce`:** the formula explain step checks parts of a formula on their own, and the strict list refuses some that are fine as a whole.

**Not tested:** the Rust list features, and allocation runs with log mode switched on.
