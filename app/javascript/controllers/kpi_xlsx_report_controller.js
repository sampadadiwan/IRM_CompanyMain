import { Controller } from "@hotwired/stimulus";

// KPI workbook check — validates uploaded files as a consolidated batch.
//
// Validation triggers on the `upload:complete` event fired by the file-upload component after each
// file upload. The turbo_stream response replaces #kpi_validation_panel (which lives on Step 4 —
// Validate KPIs), so the user sees results when they navigate there.
//
// For persisted reports (Edit page): POSTs validate_all=true which iterates
// kpi_report.kpi_files server-side.
// For new reports (New page): collects kpi_file_data[] from hidden fields and
// sends them as file_data_array[] for server-side batch validation from cache.
//
// The panel's own controller (kpi-validation-panel) toggles the submit guard from the server's
// error count. No regexes, no counting, no rules here — by design
// (docs/modules/portfolio/kpis/kpi_portco_upload_validation_review.md §2.3).
export default class extends Controller {
  static targets = ["spinner"];
  static values = {
    url: String,          // validate_upload path (with signed_id for magic-link users)
    hasDocument: Boolean, // a KPIs document is already attached to the report
    hasVerdict: Boolean,  // a stored verdict was rendered server-side on page load
    persisted: Boolean,   // false on the New page — the report context is sent from the form fields
  };

  connect() {
    // Listen for file upload completions — each upload triggers consolidated validation across all
    // files (multi-file) or single-file validation, depending on the page mode.
    this.handleUploadBound = this.handleUpload.bind(this);
    document.addEventListener("upload:complete", this.handleUploadBound);

    // A document exists but nothing has been checked yet (e.g. attached before this feature) —
    // ask the server for a verdict so the panel and guard reflect reality on load.
    if (this.urlValue && this.hasDocumentValue && !this.hasVerdictValue) {
      this.validateAll();
    }
  }

  disconnect() {
    document.removeEventListener("upload:complete", this.handleUploadBound);
  }

  // "Re-check file" button — re-validates all attached KPI files.
  recheck() {
    if (!this.urlValue) return;
    this.validateAll();
  }

  // Handles the `upload:complete` event from the file-upload component. Sends the uploaded file
  // (Shrine cache JSON or raw File blob) to the server for validation. The turbo_stream response
  // replaces #kpi_validation_panel on Step 4, so the user sees results when they navigate there.
  handleUpload(event) {
    const { file, uploadId, uploadedData } = event.detail || {};
    const controllerUploadId = this.element.dataset.uploadId;
    const targetId = event.target?.id || event.target?.closest?.("[id]")?.id;

    // Accept the event when uploadId matches exactly, or when uploadId is absent
    // but the event target's id matches (fallback for upload libs that omit uploadId).
    const idMatches = uploadId && controllerUploadId && uploadId === controllerUploadId;
    const fallbackMatches =
      !uploadId &&
      controllerUploadId &&
      (targetId === controllerUploadId ||
        targetId?.includes(controllerUploadId) ||
        controllerUploadId.includes(targetId || ""));
    if (!idMatches && !fallbackMatches) return;
    if (!this.urlValue) return;

    // Changed: when kpi-multi-upload controller is active AND the event carries uploadedData
    // (Shrine cache JSON from Uppy), the multi-upload controller handles the file add.
    // This controller waits briefly for the add to complete, then validates all files as a
    // batch so the panel shows multi-file tabs. Events with only a file blob (e.g. legacy
    // single-file dispatch) are not handled by kpi-multi-upload (it requires uploadedData),
    // so this controller must still validate them via the single-file path below.
    if (uploadedData && document.querySelector('[data-controller~="kpi-multi-upload"]')) {
      // Wait for kpi-multi-upload to finish adding the file (addFileServer/addFileClient),
      // then validate all files as a batch. The delay lets the Turbo Stream append complete.
      setTimeout(() => this.validateAll(), this.persistedValue ? 1500 : 100);
      return;
    }

    // Fallback: no multi-upload controller (legacy single-file pages) — send individual file.
    const body = new FormData();
    this.appendFormContext(body);
    if (uploadedData) {
      body.append("file_data", uploadedData);
    } else if (file) {
      body.append("file", file, file.name);
    } else {
      return;
    }
    this.post(body);
  }

  // Triggers consolidated validation across all uploaded files.
  // Edit page: sends validate_all=true (server iterates persisted kpi_files).
  // New page: collects kpi_file_data[] hidden fields and sends as file_data_array[].
  validateAll() {
    if (!this.urlValue) return;

    const body = new FormData();
    this.appendFormContext(body);

    if (this.persistedValue) {
      body.append("validate_all", "true");
    } else {
      // New page: collect all client-side cached file data from hidden fields
      const hiddenFields = document.querySelectorAll('input[name="kpi_file_data[]"]');
      if (hiddenFields.length === 0) {
        // No files uploaded yet — show the empty-state panel
        return;
      }
      hiddenFields.forEach((input) => {
        body.append("file_data_array[]", input.value);
      });
    }

    this.post(body);
  }

  // On the New page the report is not saved yet: send the form's portfolio company / as_of / period /
  // tag along so the server can build the same context the import will later use.
  appendFormContext(body) {
    if (this.persistedValue) return;
    const form = document.getElementById("kpi-report-form");
    if (!form) return;
    ["portfolio_company_id", "as_of", "period", "tag_list"].forEach((name) => {
      const el = form.querySelector(`select[name="kpi_report[${name}]"]`) || form.querySelector(`[name="kpi_report[${name}]"]`);
      if (el && el.value !== undefined && el.value !== "") body.append(`kpi_report[${name}]`, el.value);
    });
  }

  async post(body) {
    this.showSpinner(true);
    try {
      const response = await fetch(this.urlValue, {
        method: "POST",
        headers: {
          Accept: "text/vnd.turbo-stream.html",
          "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content || "",
        },
        body,
        credentials: "same-origin",
      });
      const html = await response.text();
      if (response.ok && window.Turbo) {
        window.Turbo.renderStreamMessage(html);
      } else {
        this.renderFailure(`The workbook check could not be completed (HTTP ${response.status}). Please try again.`);
      }
    } catch (err) {
      this.renderFailure(`The workbook check could not be completed: ${err.message}`);
    } finally {
      this.showSpinner(false);
    }
  }

  // Network/server failure: show a message and keep Submit blocked.
  renderFailure(message) {
    const panel = document.getElementById("kpi_validation_panel");
    if (!panel) return;
    panel.innerHTML = `<div class="alert alert-danger mb-0">${message}</div>`;
    panel.dataset.kpiValidationPanelCheckedValue = "true";
    panel.dataset.kpiValidationPanelErrorsValue = "1";
    document.querySelectorAll("[data-kpi-submit-guard]").forEach((el) => { el.disabled = true; });
  }

  showSpinner(on) {
    if (this.hasSpinnerTarget) this.spinnerTarget.classList.toggle("d-none", !on);
  }
}
