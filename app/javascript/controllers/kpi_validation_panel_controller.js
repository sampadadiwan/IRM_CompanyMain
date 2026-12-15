import { Controller } from "@hotwired/stimulus";

// Attached to #kpi_validation_panel (kpi_reports/_validation_panel.html.erb), which the server
// re-renders after every workbook check. On each (re)connect it applies the submit guard from the
// server's error count — the browser never decides validity itself
// (docs/modules/portfolio/kpis/kpi_portco_upload_validation_review.md §2.3 / §2.10).
export default class extends Controller {
  static values = {
    errors: Number,          // number of blocking errors in the current verdict
    checked: Boolean,        // whether a verdict exists at all
    warningsAcked: Boolean,  // true once every warning checkbox is ticked (or there are none)
  };
  static targets = ["warningCheckbox", "ackAll", "ackCount"];

  connect() {
    this.refreshAckState();
    this.applyGuard();
    // Hide the global XLSX preview when multi-file tabs are present (each tab has its own preview)
    this.toggleGlobalXlsxPreview();
  }

  // Hides the global #xlsx-preview when the validation panel already has an inline XLSX preview
  // (multi-file tabs or single-file collapsible), avoiding duplicate raw file displays.
  toggleGlobalXlsxPreview() {
    const hasInlinePreview = this.element.querySelector("[data-controller='xlsx-preview']") !== null;
    const globalPreview = document.getElementById("xlsx-preview");
    if (globalPreview) {
      globalPreview.classList.toggle("d-none", hasInlinePreview);
    }
  }

  errorsValueChanged() {
    this.applyGuard();
  }

  warningsAckedValueChanged() {
    this.applyGuard();
  }

  // "Acknowledge all" checkbox toggled — check/uncheck every individual warning to match.
  toggleAll(event) {
    const checked = event.target.checked;
    this.warningCheckboxTargets.forEach((cb) => { cb.checked = checked; });
    this.refreshAckState();
  }

  // Per-file "Acknowledge all" checkbox — toggles warning checkboxes within the same tab pane,
  // or the nearest alert container when rendered outside tabs (single-file layout).
  toggleFileAll(event) {
    const checked = event.target.checked;
    const scope = event.target.closest(".tab-pane") || event.target.closest(".alert");
    if (scope) {
      scope.querySelectorAll('[data-kpi-validation-panel-target="warningCheckbox"]')
        .forEach((cb) => { cb.checked = checked; });
    }
    this.refreshAckState();
  }

  // A single warning checkbox toggled.
  toggleOne() {
    this.refreshAckState();
  }

  // Recomputes global + per-file "acknowledge all" checkbox states and the progress caption.
  // Each upload/re-check re-renders this panel from scratch, so warnings always start unacknowledged.
  refreshAckState() {
    const total = this.warningCheckboxTargets.length;
    const ackedCount = this.warningCheckboxTargets.filter((cb) => cb.checked).length;

    // Global "Acknowledge all" checkbox + count
    if (this.hasAckAllTarget) {
      this.ackAllTarget.checked = total > 0 && ackedCount === total;
      this.ackAllTarget.indeterminate = ackedCount > 0 && ackedCount < total;
    }
    if (this.hasAckCountTarget) {
      this.ackCountTarget.textContent = total ? `${ackedCount} of ${total} acknowledged` : "";
    }

    // Per-file "Acknowledge all" checkboxes — sync each to its tab pane's (or alert's) warning state
    this.element.querySelectorAll("[data-file-ack-all]").forEach((fileAck) => {
      const scope = fileAck.closest(".tab-pane") || fileAck.closest(".alert");
      if (!scope) return;
      const fileCbs = scope.querySelectorAll('[data-kpi-validation-panel-target="warningCheckbox"]');
      const fileTotal = fileCbs.length;
      const fileAcked = Array.from(fileCbs).filter((cb) => cb.checked).length;
      fileAck.checked = fileTotal > 0 && fileAcked === fileTotal;
      fileAck.indeterminate = fileAcked > 0 && fileAcked < fileTotal;
    });

    this.warningsAckedValue = total === 0 || ackedCount === total;
  }

  // Disables or re-enables the portco form's buttons from the server verdict:
  //   - blocking errors                 → every [data-kpi-submit-guard] button disabled
  //   - no workbook checked yet         → only the "final" (Submit Report / Confirm) buttons disabled,
  //                                       Save Draft stays usable (§2.1 H — start guarded)
  //   - checked, unacknowledged warnings → "final" buttons stay disabled until every warning is ticked
  //   - checked, no errors, all acked   → everything enabled
  // Only portco form buttons carry this attribute, so fund admin forms are unaffected.
  applyGuard() {
    const hasErrors = this.checkedValue && this.errorsValue > 0;
    document.querySelectorAll("[data-kpi-submit-guard]").forEach((el) => {
      const isFinal = el.dataset.kpiSubmitGuard === "final";
      el.disabled = hasErrors || (isFinal && (!this.checkedValue || !this.warningsAckedValue));
    });
  }
}
