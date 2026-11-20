# KPI Multi-File Upload Enhancements — Low-Level Design

> **Audience:** The developer implementing and reviewing the enhancement changes.
> **Companion documents:** [Proposal](proposal.md) · [Parent LLD](../kpi-multi-file-upload/lld.md)

> **Scale:** Medium change — no new migrations, no new models. Primarily view restructuring,
> service consolidation logic, controller callback additions, and two new model behaviors.

---

## Contents

- [File Map](#file-map)
- [Item Details](#item-details)
  - [#1 Wizard Step Split](#1-wizard-step-split)
  - [#2 Consolidated Workbook Summary](#2-consolidated-workbook-summary)
  - [#3 XLSX Preview File Tabs](#3-xlsx-preview-file-tabs)
  - [#4 Arrow Reorder Tooltip](#4-arrow-reorder-tooltip)
  - [#5 Edit Page: Cannot Remove Files](#5-edit-page-cannot-remove-files)
  - [#6 Edit Page: Save Error After File Manipulation](#6-edit-page-save-error-after-file-manipulation)
  - [#7 Auto-Delete Report on Reject-All](#7-auto-delete-report-on-reject-all)
  - [#8 Warning Popup on Revised File Upload (Edit)](#8-warning-popup-on-revised-file-upload-edit)
  - [#9 Auto-Refresh After Edit Save](#9-auto-refresh-after-edit-save)
  - [#10 Edit Button Info Tooltip](#10-edit-button-info-tooltip)
  - [#11 Overwrite Logic for Duplicate Periods](#11-overwrite-logic-for-duplicate-periods)
- [Error Mapping](#error-mapping)
- [Backward Compatibility](#backward-compatibility)
- [Test Plumbing](#test-plumbing)

---

## File Map

| Item(s) | File | New / Modified | Responsibility |
|---------|------|----------------|----------------|
| #1 | `app/packs/startups/kpis/views/kpi_reports/_form.html.erb` | Modified | Add Step 4 (Validate), renumber Step 5, update wizard step bar to 5 steps |
| #1, #2+3 | `app/packs/startups/kpis/views/kpi_reports/_step_validate.html.erb` | New | New Step 4 partial: tab-per-file validation panel + per-file XLSX preview + aggregate summary |
| #2+3 | `app/packs/startups/kpis/views/kpi_reports/_validation_panel.html.erb` | Modified | Tab-per-file layout: each tab shows one file's warnings/KPIs/periods/cells/XLSX preview; aggregate summary below tabs with global acknowledge |
| #2+3 | `app/packs/startups/kpis/services/kpi_upload_validate.rb` | Modified | Keep per-file verdicts in `verdict['files']`; add `verdict['merged_summary']` for aggregate KPI/period coverage |
| #2+3 | `app/packs/startups/kpis/views/kpi_reports/_xlsx_preview.html.erb` | Modified | XLSX preview now rendered inside each file tab (not as separate two-level tabs) |
| #2+3 | `app/javascript/controllers/xlsx_preview_controller.js` | Modified | Accept `file-url` value to load per-file XLSX data; each file tab instantiates its own controller |
| #2+3 | `app/javascript/controllers/kpi_validation_panel_controller.js` | Modified | Global acknowledge checkbox syncs with per-tab warning checkboxes |
| #4 | `app/packs/startups/kpis/views/kpi_reports/_kpi_file_list.html.erb` | Modified | Add info icon + tooltip next to "KPI Workbook Files" heading |
| #5, #6 | `app/javascript/controllers/kpi_multi_upload_controller.js` | Modified | Fix `removeFileServer()` and form state issues on Edit page |
| #7 | `app/packs/startups/kpis/controllers/kpis_controller.rb` | Modified | After reject-all with `reject: true`, auto-delete empty KpiReports |
| #7 | `app/packs/startups/kpis/models/kpi_report.rb` | Modified | Add `#empty_after_reject?` convenience method |
| #8 | `app/javascript/controllers/kpi_multi_upload_controller.js` | Modified | Show confirmation dialog on file upload in Edit mode |
| #9 | `app/packs/startups/kpis/controllers/kpi_reports_controller.rb` | Modified | Auto-enqueue `ImportKpiWorkbookJob` on update when files changed |
| #10 | `app/packs/startups/kpis/views/kpi_reports/show.html.erb` | Modified | Add tooltip to Edit button |
| #11 | `app/packs/startups/kpis/controllers/kpi_reports_controller.rb` | Modified | Change duplicate-period validation in `create` to overwrite/warn |
| #11 | `app/packs/startups/kpis/models/kpi_report.rb` | Modified | Conditional uniqueness validation |
| #1 | `app/javascript/controllers/kpi_xlsx_report_controller.js` | Modified | Trigger `validate_all` on Step 4 entry instead of per-upload |
| #1 | `app/javascript/controllers/kpi_validation_panel_controller.js` | Modified | No structural changes; works as-is with consolidated verdict |
| T18 | `app/javascript/controllers/kpi_multi_upload_controller.js` | Modified | Click fix (target Uppy input), drag-and-drop handlers |
| T18 | `app/packs/startups/kpis/views/kpi_reports/_kpi_file_list.html.erb` | Modified | Drag event Stimulus actions, Uppy wrapper style fix |
| T19 | `app/packs/startups/kpis/views/kpi_reports/_kpi_file_list.html.erb` | Modified | Dedup hint text corrected to "last file wins" |
| T20 | `app/javascript/controllers/voice_date_controller.js` | New | Web Speech API voice-to-date Stimulus controller |
| T20 | `app/packs/startups/kpis/views/kpi_reports/_form.html.erb` | Modified | Wrapped "As of" field with `data-controller="voice-date"` |

---

## Item Details

### #1 Wizard Step Split

**Goal:** Split Step 3 ("Upload & Validate") into Step 3 ("Upload KPIs") and Step 4 ("Validate KPIs"). Current Step 4 becomes Step 5.

#### View changes: `_form.html.erb`

**Step bar (lines 40-59):** Change from 4 steps to 5 steps.

```
Step 1: What to Expect     (unchanged)
Step 2: Report Details      (unchanged)
Step 3: Upload KPIs         (file list + Uppy only)
Step 4: Validate KPIs       (new — validation panel + XLSX preview)
Step 5: Additional Details  (was Step 4)
```

Concrete changes:
- Add a 5th `stepwizard-step` div for Step 4 "Validate KPIs"
- Rename Step 3 label from "Upload & Validate" to "Upload KPIs"
- Rename current Step 4 label from "Additional Details" (keep label, change number to 5)
- Update the Step 1 orientation cards (lines 146-175) to show 5 steps instead of 4

**Step 3 content (`#step-3`, lines 256-289):** Remove the XLSX preview and validation panel from this step. Keep only:
- `_kpi_file_list` partial (file list + Uppy widget)
- `upload_new_kpis` hidden field / checkbox
- `update_existing_kpis` hidden field
- Back/Next buttons

**New Step 4 content (`#step-4`):** Create new partial `_step_validate.html.erb` containing:
- `_xlsx_preview` partial (validation panel + XLSX preview)
- Back/Next buttons

**Step 5 content (`#step-5`):** Current `#step-4` div (lines 294-337) renumbered to `#step-5`. Update card header from "4." to "5.".

#### Stimulus: `kpi_xlsx_report_controller.js`

Currently auto-validates on `upload:complete` event. Change behavior:

- **Stop auto-validating on file upload.** Remove or gate the `handleUpload` listener — when the user is on Step 3 (Upload), uploading a file should NOT trigger validation.
- **Add a `validateOnStepEntry` method.** The wizard controller fires a custom event or calls this method when the user navigates to Step 4. This method calls `validate_all` (POST to `validate_upload` with `validate_all=true`).
- **On New page:** Send all client-side cached file data in the validation POST. The `kpi_multi_upload_controller.js` already has `clientFiles` array with `uploadedData` JSON. Publish a method or dispatch an event that `kpi_xlsx_report_controller.js` can read to get all file data.
- **On Edit page:** Send `validate_all=true` to the existing member route — the server reads from persisted Documents.
- **Re-check button:** Keep the "Re-check file" button on Step 4 that calls the same `validate_all`.
- **Back→Forward re-validation:** When user goes Step 4 → Step 3 (adds/removes files) → Step 4 again, re-trigger validation.

#### Wizard controller integration

The existing `wizard` Stimulus controller navigates steps via `nextBtn`/`prevBtn` clicks. Add a custom event or callback mechanism:

Option A (simple): Add `data-action="wizard#next"` on the Step 3 Next button that also dispatches `wizard:step-entered` with `{ step: 4 }`. The `kpi_xlsx_report_controller` listens for this event and triggers validation.

Option B (simpler): Add a `data-action` on the Step 3 Next button that directly calls `kpi-xlsx-report#validateAll`. Since the Next button is inside Step 3 and clicking it moves to Step 4, this naturally fires validation at the right time.

**Recommendation:** Option B — add `data-action="click->kpi-xlsx-report#validateAll"` to the Step 3 Next button. Rename the existing `recheck` method to also serve as the entry-point. Create a new `validateAll` method on `kpi_xlsx_report_controller.js`:

```javascript
// New method: validates all files (Step 4 entry trigger)
validateAll() {
  if (!this.urlValue) return;
  const body = new FormData();
  body.append("validate_all", "true");
  this.appendFormContext(body); // existing method — adds portco context on New page
  // On New page: also append all client-side file data
  if (!this.persistedValue) {
    this.appendClientFiles(body);
  }
  this.post(body);
}

// Collects all client-side file data from the multi-upload hidden fields
appendClientFiles(body) {
  const hiddenFields = document.querySelectorAll('input[name="kpi_file_data[]"]');
  hiddenFields.forEach((input, index) => {
    body.append(`file_data_all[${index}]`, input.value);
  });
}
```

#### Service: `KpiUploadValidate` — New page validate_all with client files

Currently `run_all_readers` only works for persisted reports (reads from `kpi_report.kpi_files`). For the New page, the controller must accept an array of Shrine cache JSON strings (`file_data_all`).

Add to `KpiReportsController#validate_upload`:
```ruby
# When validate_all with unpersisted report and client-side files:
if params[:validate_all] == "true" && params[:file_data_all].present?
  result = KpiUploadValidate.call(
    kpi_report: @kpi_report, user: acting_user,
    validate_all: true, file_data_all: params[:file_data_all].values
  )
```

Add to `KpiUploadValidate#run_all_readers`: when `kpi_report` is not persisted and `file_data_all` is provided, iterate over the array of Shrine cache JSON strings instead of `kpi_report.kpi_files`. For each entry:
1. Parse the JSON, validate `storage: "cache"`
2. Download from Shrine cache to a tempfile
3. Create a `KpiWorkbookReader` with the tempfile path
4. Validate and accumulate verdict
5. Clean up tempfile

---

### #2 + #3: Tab-Per-File Validation Panel (revised 2026-11-20)

> **Supersedes** the original #2 (Consolidated Workbook Summary) and #3 (XLSX Preview File Tabs).
> The original design merged all files into one flat view with filename prefixes and had XLSX preview
> as a separate two-level tab system. Revised to a **tab-per-file** layout where each file gets its
> own tab containing warnings, KPIs, periods, cells table, and XLSX preview.

**Goal:** When multiple files are uploaded, the validation panel renders one tab per file. Each tab shows that file's complete validation results — no filename prefixes needed. A summary section below the tabs shows aggregate KPI coverage and a global acknowledge checkbox.

#### Service: `KpiUploadValidate#run_all_readers`

The existing per-file verdict structure in `verdict['files']` already has what each tab needs. **No filename-prefixed merging into top-level keys.** Each per-file verdict already contains:
- `verdict['files'][doc_id]['errors']` — that file's errors
- `verdict['files'][doc_id]['warnings']` — that file's warnings
- `verdict['files'][doc_id]['summary']` — that file's KPI found/missing, periods
- `verdict['files'][doc_id]['cells']` — that file's cell readings

**New addition — merged summary for below-tabs section:**

```ruby
merged_summary = {
  'kpis_expected' => kpi_mappings.size,
  'kpis_found' => all_found_names.uniq,
  'kpis_missing' => all_expected_names - all_found_names.uniq,
  'periods_found' => all_periods.uniq.sort,
  'total_warnings' => file_verdicts.sum { |_, v| Array(v['warnings']).size },
  'total_errors' => file_verdicts.sum { |_, v| Array(v['errors']).size },
  'file_count' => file_verdicts.size
}
```

The verdict shape becomes:
```ruby
{
  'files' => file_verdicts,                    # per-file — each tab reads from here
  'aggregate' => { 'ok' => ..., ... },         # counts (unchanged)
  'merged_summary' => merged_summary,          # aggregate KPI/period coverage for below-tabs
  'ok' => all_ok,                              # top-level for backward compat
  'generated_at' => Time.current.iso8601
}
```

**Key difference from original design:** No top-level `'errors'`, `'warnings'`, `'cells'` keys with filename prefixes. The view reads per-file data directly from `verdict['files'][doc_id]` for each tab.

#### View: `_validation_panel.html.erb`

**Multi-file (tab-per-file) rendering** — when `verdict['files']&.size.to_i > 1`:

```erb
<%# File tabs %>
<ul class="nav nav-tabs" role="tablist">
  <% verdict['files'].each_with_index do |(doc_id, file_verdict), idx| %>
    <li class="nav-item" role="presentation">
      <button class="nav-link <%= 'active' if idx == 0 %>" data-bs-toggle="tab"
              data-bs-target="#validation-file-<%= doc_id %>" role="tab">
        <%= file_verdict['file_name'] || "File #{idx + 1}" %>
        <% if file_verdict['warnings']&.any? %>
          <span class="badge bg-warning text-dark ms-1"><%= file_verdict['warnings'].size %></span>
        <% end %>
      </button>
    </li>
  <% end %>
</ul>

<%# Tab content — each tab is a complete per-file validation view %>
<div class="tab-content">
  <% verdict['files'].each_with_index do |(doc_id, file_verdict), idx| %>
    <div class="tab-pane fade <%= 'show active' if idx == 0 %>"
         id="validation-file-<%= doc_id %>" role="tabpanel">

      <%# Warnings for THIS file (with per-warning checkboxes) %>
      <% if file_verdict['warnings']&.any? %>
        <div class="mt-3">
          <% file_verdict['warnings'].each do |w| %>
            <div class="form-check">
              <input type="checkbox" class="form-check-input warning-checkbox"
                     data-action="change->kpi-validation-panel#updateAcknowledge">
              <label class="form-check-label"><%= w['message'] %></label>
            </div>
          <% end %>
        </div>
      <% end %>

      <%# KPIs found/missing in THIS file %>
      <div class="mt-3">
        <strong>KPIs found in this file: <%= file_verdict.dig('summary', 'kpis_found')&.size %></strong>
        <%# ... render found/missing badges from file_verdict['summary'] ... %>
      </div>

      <%# Periods in THIS file %>
      <div class="mt-3">
        <%# ... render from file_verdict['summary']['periods_found'] ... %>
      </div>

      <%# "How we read your file" cells table — no Source column needed %>
      <div class="mt-3">
        <%# ... render from file_verdict['cells'] ... %>
      </div>

      <%# XLSX preview (sheet tabs) for THIS file %>
      <div class="mt-3" data-controller="xlsx-preview"
           data-xlsx-preview-file-url-value="<%= download_url_for(doc_id) %>">
        <%# inner sheet tabs rendered by xlsx-preview controller %>
      </div>
    </div>
  <% end %>
</div>

<%# Summary across all files (below tabs) %>
<div class="card mt-3">
  <div class="card-body">
    <strong><%= verdict.dig('merged_summary', 'kpis_found')&.size %> of
      <%= verdict.dig('merged_summary', 'kpis_expected') %> expected KPIs found</strong>
    <%# ... aggregate KPI badges ... %>

    <div class="mt-2">
      <%= verdict.dig('merged_summary', 'periods_found')&.size %> periods across
      <%= verdict.dig('merged_summary', 'file_count') %> files
    </div>

    <%# Global acknowledge checkbox %>
    <div class="form-check mt-3">
      <input type="checkbox" class="form-check-input" id="acknowledge-all"
             data-action="change->kpi-validation-panel#acknowledgeAll">
      <label class="form-check-label" for="acknowledge-all">
        Acknowledge all warnings
        (<span data-kpi-validation-panel-target="acknowledgeCount">0</span>
         of <%= verdict.dig('merged_summary', 'total_warnings') %> acknowledged)
      </label>
    </div>
  </div>
</div>
```

**Single-file rendering** — when `verdict['files']` has 0 or 1 entry: render the existing flat view unchanged (no tab bar, no aggregate summary section).

#### Stimulus: `kpi_validation_panel_controller.js`

New behavior for the global acknowledge checkbox:

```javascript
// Acknowledge all: check/uncheck all per-file warning checkboxes
acknowledgeAll(event) {
  const checked = event.target.checked;
  this.element.querySelectorAll('.warning-checkbox').forEach(cb => {
    cb.checked = checked;
  });
  this.updateAcknowledgeCount();
}

// Update the "N of M acknowledged" counter when any checkbox changes
updateAcknowledge() {
  this.updateAcknowledgeCount();
}

updateAcknowledgeCount() {
  const all = this.element.querySelectorAll('.warning-checkbox');
  const checked = this.element.querySelectorAll('.warning-checkbox:checked');
  this.acknowledgeCountTarget.textContent = checked.length;
  // Auto-check/uncheck the global checkbox based on individual state
  const globalCb = this.element.querySelector('#acknowledge-all');
  if (globalCb) globalCb.checked = (checked.length === all.length);
}
```

#### Stimulus: `xlsx_preview_controller.js`

Each file tab instantiates its own `xlsx-preview` controller. Add a `data-xlsx-preview-file-url-value` attribute pointing to the Document's download URL. On connect, if `fileUrlValue` is set, load from that URL instead of waiting for an upload event. For the New page, the controller reads from the client-side cached file data.

**No separate two-level tab system needed** — the file tabs are now the validation panel tabs, and each tab's XLSX preview shows that file's sheet tabs internally.

---

### #4 Arrow Reorder Tooltip ✅ DONE (2026-11-20)

**Goal:** Add tooltip explaining that file order determines duplicate KPI precedence.

#### Actual implementation

Instead of a separate info icon, Bootstrap tooltips were added directly to the arrow buttons:

**View: `_kpi_file_row.html.erb`** — added `data-bs-toggle="tooltip" data-bs-placement="top"` with title "Move up/down — files lower in the list take precedence for duplicate KPIs" on each arrow button.

**JS: `kpi_multi_upload_controller.js`** — `createActionButton()` and `renderClientRow()` updated to include the same tooltip attributes on dynamically-created arrow buttons.

**Dedup hint text: `_kpi_file_list.html.erb`** — corrected from "first file's value" to "the last file's value takes precedence. Use arrows to reorder."

> **⚠️ Dedup precedence correction:** `ImportKpiWorkbookJob` uses `find_or_initialize_by` in position order — the **last file wins**, not the first. All tooltip text reflects this.

No new controller or service changes needed.

---

### Upload Dropzone Fixes ✅ DONE (2026-11-20)

**Goal:** Fix file dialog not opening on dropzone click; add drag-and-drop support.

#### JS: `kpi_multi_upload_controller.js`

1. **Click fix:** `triggerUpload()` changed to click `.uppy-FileInput-input` (Uppy's visible input) instead of the native `<input type="file">` which `single_upload_controller.js` hides with `d-none`. Fallback temporarily removes `d-none` if Uppy input not found.
2. **Drag-and-drop:** Added `dragOver()` (preventDefault), `dragEnter()` (highlight), `dragLeave()` (unhighlight), `drop()` (feed files into Uppy via `uppyController.uppy.addFile()`).

#### View: `_kpi_file_list.html.erb`

- Added drag event Stimulus actions: `dragover->kpi-multi-upload#dragOver dragenter->kpi-multi-upload#dragEnter dragleave->kpi-multi-upload#dragLeave drop->kpi-multi-upload#drop`
- Changed Uppy wrapper from `position: absolute; left: -9999px; opacity: 0; pointer-events: none` to `height: 0; overflow: hidden` so Uppy's input remains accessible to JS.

---

### Voice Date Input Prototype ✅ DONE (2026-11-20)

**Goal:** Allow users to speak a date instead of typing it. Prototype on the KPI report "As of" field.

#### New file: `app/javascript/controllers/voice_date_controller.js`

A generic Stimulus controller that:
1. On `connect()`, finds the child `locale-date` controller element and appends a mic button inside the `.input-group`
2. Uses Web Speech API (`webkitSpeechRecognition` / `SpeechRecognition`) — Chrome/Edge only
3. `parseDate(text)` handles: "November 19 2026", "19th November 2026", "November 2026" (day=1), "2026" (Jan 1). 2-digit year expansion via `expandYear()` (00-49 → 2000-2049, 50-99 → 1950-1999)
4. `applyDate(iso)` calls `localeCtrl.commit(iso)` and `localeCtrl.formatIso(iso)` to set both hidden and display values
5. Visual: mic button turns red with spinner while listening; brief success/error feedback below input

#### View: `_form.html.erb`

Wrapped the "As of" date field div with `data-controller="voice-date"`.

#### Rollout plan

The controller is generic — it finds any `locale-date` child controller. To enable on any date field: wrap the `form.date_field` div with `data-controller="voice-date"`. No backend changes. Browser support: Chrome/Edge only (gracefully hidden in other browsers).

---

### #5 Edit Page: Cannot Remove Files

**Goal:** Fix the remove button on the Edit page.

#### Investigation: `kpi_multi_upload_controller.js` → `removeFileServer()`

The `removeFileServer` method (line 175) sends a DELETE to `${this.removeUrlValue}?document_id=${documentId}`.

**Likely issue:** The `remove_kpi_file` controller action (line 323 of `kpi_reports_controller.rb`) uses `params[:document_id]` to find the document. The DELETE request sends `document_id` as a query param. Check:

1. **CSRF token:** The `fetchWithCSRF` method (line 483) sends the CSRF token. This should be fine for non-GET requests. However, DELETE via fetch may need the token in the body, not just the header. **Check:** Does Rails accept CSRF from `X-CSRF-Token` header on DELETE? Yes, it does — this is standard Turbo behavior.

2. **Turbo Stream response format:** The controller returns `turbo_stream` format. The `fetchWithCSRF` sends `Accept: text/vnd.turbo-stream.html`. But `respond_to` in the controller may not be matching. **Check:** The `remove_kpi_file` action (line 342) uses `respond_to` with `format.turbo_stream` — this should match.

3. **DOM element id mismatch:** The Turbo Stream response does `turbo_stream.remove("kpi_file_row_#{document_id}")`. The server-rendered row (from `_kpi_file_row.html.erb`) must have `id="kpi_file_row_#{document.id}"`. **Check:** Read `_kpi_file_row.html.erb` to verify the id attribute matches.

4. **`add_kpi_file` creates Document without file data:** Looking at `add_kpi_file` (line 289), it creates a Document with `name: "KPIs"` but **no file attachment**. The Uppy upload puts the file in the Shrine cache, and the Stimulus controller POSTs the cache JSON as `file_data`. But `add_kpi_file` doesn't process `file_data` — it just creates an empty Document record. The file is never attached to the Document. **This is likely the root cause** — if the Document has no file, removing it may error when Shrine tries to delete the S3 file, or the XLSX preview may fail because the file doesn't exist.

**Fix plan:**
1. Read `_kpi_file_row.html.erb` to verify DOM ids
2. Update `add_kpi_file` to accept and attach `file_data` to the Document (parse Shrine cache JSON, assign to `document.file_data`)
3. Test the full add→remove flow on Edit page
4. Ensure `clearUppyResult()` is called after `addFileServer()` succeeds

---

### #6 Edit Page: Save Error After File Manipulation

**Goal:** Fix form submission error after adding/removing files on Edit page.

#### Root cause hypothesis

When `addFileServer()` creates a Document via Turbo Stream, Uppy's hidden result field may still contain the uploaded file's cache JSON. On form submit, Rails processes both:
- The new Document (created by `add_kpi_file`)
- `documents_attributes` from the Uppy hidden field (tries to create ANOTHER document)

This creates a conflict. The `clearUppyResult()` method exists in `kpi_multi_upload_controller.js` (line 425) but is only called in `addFileClient()` (New page mode), NOT in `addFileServer()`.

**Fix:**
1. Call `this.clearUppyResult()` at the end of `addFileServer()` after the Turbo Stream renders successfully (after line 119)
2. Also call it after `removeFileServer()` succeeds — removing a file shouldn't leave stale state
3. Verify that the form's `documents_attributes` hidden fields are not conflicting with the multi-file `kpi_file_data[]` fields

---

### #7 Auto-Delete Report on Reject-All

**Goal:** When all staged KPIs are rejected and no approved KPIs remain, auto-delete the KPI report.

#### Model: `KpiReport#empty_after_reject?`

```ruby
# @return [Boolean] true when the report has zero approved and zero unapproved KPIs
def empty_after_reject?
  kpis.where(status: [:approved, :unapproved]).none?
end
```

Note: `reject` in `KpisController` calls `kpi.destroy` which physically deletes the Kpi row. So after reject-all, `kpis.unapproved` returns empty. `kpis.approved` may still have rows from prior cycles. The check is simply `kpis.none?` (no KPIs at all — all destroyed).

Simpler:
```ruby
def empty_after_reject?
  kpis.reload.none?
end
```

#### Controller: `KpisController#approve_all` (reject branch)

After the reject loop (line 191 in `kpis_controller.rb`), add auto-delete logic:

```ruby
if params[:reject] == 'true'
  unapproved_kpis.find_each do |kpi|
    authorize kpi, :reject?
    kpi.destroy
  end

  # Auto-delete empty KPI reports for this portfolio company (proposal #7)
  auto_delete_empty_reports(portfolio_company_id, entity_id)

  notice = "All pending KPIs were successfully rejected."
  KpiReport.journey_progress_for_portco(entity_id, portfolio_company_id, actor: current_user)
end
```

New private method:
```ruby
# Destroys KPI reports that have zero remaining KPIs (approved or staged) after a
# reject-all action. Only affects reports for the given portfolio company + entity.
# Documents/files are cascade-deleted with the report.
def auto_delete_empty_reports(portfolio_company_id, entity_id)
  KpiReport.where(portfolio_company_id:, entity_id:).find_each do |report|
    next if report.kpis.exists?
    report.destroy
    Rails.logger.info "[KPI auto-delete] Destroyed empty KpiReport##{report.id} after reject-all"
  end
end
```

**Edge cases:**
- Reports with approved KPIs from a previous cycle are NOT deleted (they have `kpis.exists? == true`)
- The auto-delete is synchronous (not in a background job) — runs in the same request
- The redirect after reject goes to `kpi_reports_path` — the deleted report is no longer there

#### Single KPI reject: `KpisController#reject`

For individual reject (line 150), do NOT auto-delete — only after bulk "reject all staged". The user may still want to selectively approve other KPIs on the same report.

---

### #8 Warning Popup on Revised File Upload (Edit)

**Goal:** Show a confirmation dialog when uploading a file on the Edit page (persisted report with existing KPIs).

#### Stimulus: `kpi_multi_upload_controller.js` → `addFileServer()`

Before the server call, check if the report has existing KPIs (new data attribute). If yes, show a `confirm()` dialog:

```javascript
async addFileServer(uploadedData) {
  // Show warning when the report already has KPIs (proposal #8)
  if (this.hasExistingKpisValue && this.hasExistingKpisValue > 0) {
    const confirmed = window.confirm(
      "KPIs will be re-extracted. Where approved KPIs exist, " +
      "a revised value will show up as staged, requiring your approval."
    );
    if (!confirmed) {
      this.clearUppyResult();
      return;
    }
  }
  // ... existing server call logic
}
```

#### View: `_kpi_file_list.html.erb`

Add a data attribute for the KPI count:
```erb
data-kpi-multi-upload-has-existing-kpis-value="<%= kpi_report.persisted? ? kpi_report.kpis.count : 0 %>"
```

Add to the Stimulus controller's `static values`:
```javascript
hasExistingKpis: { type: Number, default: 0 },
```

---

### #9 Auto-Refresh After Edit Save

**Goal:** When saving a report via Edit and files have changed, auto-trigger `ImportKpiWorkbookJob`.

#### Controller: `KpiReportsController#update`

The key question: how to detect "files have changed"? Options:

1. **Track file IDs before/after:** Before update, snapshot `kpi_report.kpi_files.pluck(:id, :updated_at)`. After update, compare. If different, enqueue job.
2. **Use a flag:** Add a hidden field or param `files_changed` that the Stimulus controller sets to `true` when any add/remove/reorder happens.
3. **Check Document timestamps:** After update, check if any Document with `name: "KPIs"` was created/updated after the request started.

**Recommendation:** Option 2 — cleanest, most explicit.

#### Stimulus: `kpi_multi_upload_controller.js`

Add a hidden field `kpi_report[files_changed]` that starts as `"false"` and is set to `"true"` by `addFileServer()`, `removeFileServer()`, and `persistOrder()`.

```javascript
markFilesChanged() {
  const field = document.querySelector('input[name="kpi_report[files_changed]"]');
  if (field) field.value = "true";
}
```

Call `this.markFilesChanged()` at the end of successful `addFileServer()`, `removeFileServer()`, and `persistOrder()`.

#### View: `_kpi_file_list.html.erb`

Add hidden field (inside the form):
```erb
<% if kpi_report.persisted? %>
  <input type="hidden" name="kpi_report[files_changed]" value="false">
<% end %>
```

#### Controller: `KpiReportsController#update`

After the existing `@kpi_report.update(merged)` succeeds (line 215), add:

```ruby
# Auto-refresh: re-extract KPIs when files changed on Edit (proposal #9)
if params.dig(:kpi_report, :files_changed) == "true" && @kpi_report.kpi_files.any?
  ImportKpiWorkbookJob.perform_later(@kpi_report.id, acting_user.id, update_existing_kpis: true)
end
```

Place this after the journey progress call (line 224) but before the redirect. The `files_changed` param is NOT in `kpi_report_params` (not permitted) — read it directly from `params`.

**Note:** This does NOT conflict with the existing `after_commit :import_kpis` callback because `upload_new_kpis` is not set to `true` by the Edit page's file manipulation (only by the checkbox or the portco submit flow). The `files_changed` flag is a separate signal.

---

### #10 Edit Button Info Tooltip

**Goal:** Add tooltip to Edit button on the KPI report show page.

#### View: `show.html.erb` (line 180)

Change:
```erb
<%= link_to t_common(:edit), edit_kpi_report_path(@kpi_report, signed_id: params[:signed_id]),
    class: "btn btn-outline-primary",
    data: { bs_toggle: "tooltip",
            bs_title: "Use this to edit report period, date of file. On saving new KPI file(s), KPIs will be re-extracted and staged for approval." } %>
```

No controller or model changes needed.

---

### #11 Overwrite Logic for Duplicate Periods

**Goal:** When creating a report for a period that already has a report: overwrite silently if no approved KPIs; warn and require confirmation if approved KPIs exist.

#### Model: `KpiReport` — Conditional uniqueness validation

Current validation (line 65 of `kpi_report.rb`):
```ruby
validates_uniqueness_of :as_of, scope: %i[entity_id portfolio_company_id period tag_list as_of],
  message: "A KPI Report for this period already exists for this entity",
  if: -> { entity_id.present? && period.present? }
```

Change to: remove this validation entirely from the model. Move the duplicate-period check to the controller, where it can make contextual decisions.

```ruby
# Remove the validates_uniqueness_of line.
# The controller now handles duplicate-period logic with context-aware behavior.
```

#### Controller: `KpiReportsController#create`

Before `@kpi_report.save`, check for existing reports:

```ruby
def create
  @kpi_report = KpiReport.new(kpi_report_params)
  @kpi_report.user_id = current_user.id
  authorize @kpi_report

  # Duplicate period check (proposal #11)
  existing = find_duplicate_report(@kpi_report)
  if existing.present?
    if existing.kpis.approved.any?
      # Has approved KPIs: require explicit confirmation
      unless params[:confirm_overwrite] == "true"
        @existing_report = existing
        @needs_overwrite_confirmation = true
        setup_custom_fields(@kpi_report)
        @kpi_mappings = @kpi_report.portfolio_company.investor_kpi_mappings.order(:reported_kpi_name) if @kpi_report.portfolio_company.present?
        render :new, status: :unprocessable_entity
        return
      end
      # User confirmed: proceed, existing approved KPIs stay, new values stage alongside
    else
      # No approved KPIs: silent overwrite — destroy the empty report
      existing.destroy
    end
  end

  # ... existing create logic continues ...
end

private

def find_duplicate_report(new_report)
  return nil if new_report.as_of.blank? || new_report.period.blank?
  KpiReport.where(
    entity_id: new_report.entity_id,
    portfolio_company_id: new_report.portfolio_company_id,
    period: new_report.period,
    tag_list: new_report.tag_list,
    as_of: new_report.as_of
  ).where.not(id: new_report.id).first
end
```

#### View: `_form.html.erb` (or `new.html.erb`)

When `@needs_overwrite_confirmation` is true, show a warning banner at the top of the form with a hidden field:

```erb
<% if @needs_overwrite_confirmation %>
  <div class="alert alert-warning d-flex align-items-center gap-2">
    <i class="ti ti-alert-triangle fs-4"></i>
    <div>
      <strong>Approved KPIs exist for this period.</strong>
      Creating a new report will stage revised values alongside existing approved values.
      <input type="hidden" name="confirm_overwrite" value="true">
    </div>
  </div>
<% end %>
```

The user clicks Save again (now with `confirm_overwrite=true` in the form), and the create proceeds.

---

## Error Mapping

| Error condition | Source | User message | Recovery |
|---|---|---|---|
| Edit page remove fails (JS) | `kpi_multi_upload_controller.js` | "Could not remove the file. Please try again." | Debug JS, fix Turbo Stream |
| Edit page save fails after file manipulation | Form submit | Standard Rails validation error | `clearUppyResult()` on every server op |
| Reject-all auto-deletes report | `kpis_controller.rb` | "All pending KPIs were successfully rejected." (report silently deleted) | User creates fresh via New |
| Overwrite confirmation needed | `kpi_reports_controller.rb` | "Approved KPIs exist for this period..." warning banner | User confirms or cancels |
| Validate-all with no files (New page) | `KpiUploadValidate` | "No KPI workbook has been uploaded yet." | User uploads at least one file |
| Client-side validate-all with corrupt cache JSON | `KpiUploadValidate` | "Could not read the uploaded file: ..." | User re-uploads the file |

---

## Backward Compatibility

| Scenario | Behavior |
|---|---|
| Single-file reports (legacy) | All existing single-file reports continue to work. The validation panel reads from `verdict['summary']`, `verdict['errors']`, etc. — these keys are present in both single-file and multi-file verdicts. The XLSX preview defaults to single-file mode when no `verdict['files']` exists. |
| Verdict format | The consolidated verdict shape includes top-level `'ok'`, `'errors'`, `'warnings'`, `'summary'`, `'cells'` keys for backward compat. Views that read these keys work without changes. The `'files'` key is new and only used by multi-file-specific logic (XLSX file tabs). |
| Edit page without multi-file | Reports created before multi-file upload have a single Document with `position: nil`. The `kpi_files` scope orders these by `created_at`. All enhancement logic handles single-file as a degenerate case of multi-file. |
| Reject on single-file report | Auto-delete logic is the same — if `kpis.none?` after reject-all, the report is destroyed regardless of file count. |
| Magic-link (portco) users | Step split, validation panel, and XLSX preview changes are visible to portco users too. The confirmation popup (#8) only shows on Edit page, which portco users can access via magic link for draft reports. |

---

## Test Plumbing

| Scenario | File | Coverage |
|---|---|---|
| Wizard shows 5 steps | `features/kpi/kpi_multi_file_upload.feature` | New scenario: verify step labels and navigation |
| Step 3 → 4 triggers validate_all | Same | New scenario: upload 2 files on Step 3, navigate to Step 4, verify consolidated panel |
| Consolidated KPIs found/missing | Same | New scenario: upload IS (revenue) + BS (cash), verify both show as found |
| Consolidated periods | Same | New scenario: upload quarterly IS + yearly BS, verify both period sets appear |
| "Source file" column in cells table | Same | New scenario: verify cell table has Source file column with correct filenames |
| XLSX preview file tabs | Same | New scenario: upload 3 files, verify 3 outer tabs on Step 4 |
| Edit page remove file | Same | Fix existing scenario if any, or new: add file on Edit, remove it, verify row gone |
| Edit page save after manipulation | Same | New scenario: add file on Edit, save, verify no error |
| Reject-all auto-deletes report | `features/kpi/kpi_rejection.feature` | New scenario: upload, reject all staged, verify report is deleted, verify New upload works |
| Reject-all with approved KPIs keeps report | Same | New scenario: approve some KPIs, reject remaining staged, verify report stays |
| Warning popup on Edit upload | Manual test | Difficult to automate confirm() dialog in Capybara |
| Auto-refresh after Edit save | Same feature file | New scenario: edit report, add file, save, verify ImportKpiWorkbookJob enqueued |
| Edit button tooltip | Manual test | Verify data-bs-toggle and data-bs-title on Edit link |
| Overwrite: no approved KPIs | `features/kpi/kpi_multi_file_upload.feature` | New scenario: reject all, create new for same period, verify success |
| Overwrite: approved KPIs exist | Same | New scenario: approve some, create new for same period, verify warning shown |

---

## Sign-off

| Reviewer | Date | Decision |
|---|---|---|
| | | |
