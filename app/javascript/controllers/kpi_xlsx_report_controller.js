import { Controller } from "@hotwired/stimulus";

// KPI workbook check — validates all uploaded files as a consolidated batch.
//
// Validation triggers when Step 4 (Validate KPIs) becomes visible in the wizard,
// not on each individual file upload. This ensures the user sees a single
// consolidated verdict across all files.
//
// For persisted reports (Edit page): POSTs validate_all=true which iterates
// kpi_report.kpi_files server-side.
// For new reports (New page): collects kpi_file_data[] from hidden fields and
// sends them as file_data_array[] for server-side batch validation from cache.
export default class extends Controller {
  static targets = ["spinner"];
  static values = {
    url: String,          // validate_upload path (with signed_id for magic-link users)
    hasDocument: Boolean, // a KPIs document is already attached to the report
    hasVerdict: Boolean,  // a stored verdict was rendered server-side on page load
    persisted: Boolean,   // false on the New page — the report context is sent from the form fields
  };

  connect() {
    this.observeStepVisibility();

    // A document exists but nothing has been checked yet — if already visible, validate now.
    if (this.urlValue && this.hasDocumentValue && !this.hasVerdictValue && this.isVisible()) {
      this.validateAll();
    }
  }

  disconnect() {
    if (this.observer) {
      this.observer.disconnect();
      this.observer = null;
    }
  }

  // "Re-check file" button — re-validates all attached KPI files.
  recheck() {
    if (!this.urlValue) return;
    this.validateAll();
  }

  // Watches for the step container becoming visible (the wizard toggles display:none/block).
  // When Step 4 is shown, triggers consolidated validation across all files.
  observeStepVisibility() {
    const stepDiv = this.element.closest(".setup-content");
    if (!stepDiv) return;

    this.observer = new MutationObserver(() => {
      if (this.isVisible()) {
        this.validateAll();
      }
    });
    this.observer.observe(stepDiv, { attributes: true, attributeFilter: ["style"] });
  }

  // Whether this controller's step container is currently visible.
  isVisible() {
    const stepDiv = this.element.closest(".setup-content");
    return stepDiv && stepDiv.style.display !== "none" && stepDiv.offsetParent !== null;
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
