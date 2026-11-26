import { Controller } from "@hotwired/stimulus"

// The column picker of the Report Builder (builder Columns tab and wizard step 2):
// counts the ticked columns for "Add selected (n)", keeps the button disabled at
// zero, and filters the list as you type. Worked examples H4, E1.
//
// Guided setup's Columns and Summarize steps keep the search box outside the Turbo
// frame their Add buttons re-render, so the typed search survives an Add and is
// re-applied to the fresh rows (report-builder-custom-fields H12, H13, E16).
export default class extends Controller {
  static targets = ["row", "submit", "counter"]

  connect() {
    this.query = ""
    this.count()
  }

  // Newly ticked columns only — already-added ones are checked and disabled
  count() {
    const ticked = this.element.querySelectorAll("input[name='keys[]']:checked:not(:disabled)").length
    if (this.hasCounterTarget) this.counterTarget.textContent = ticked
    if (this.hasSubmitTarget) this.submitTarget.disabled = ticked === 0
  }

  filter(e) {
    this.query = e.target.value.toLowerCase().trim()
    // Open the column groups that hold rows — never other sections (Summarize's pivot form)
    if (this.query) {
      this.element.querySelectorAll("details").forEach(d => {
        if (d.querySelector("[data-report-builder-select-target='row']")) d.open = true
      })
    }
    this.rowTargets.forEach(row => this.applyTo(row))
  }

  // A row rendered after the search was typed (a Turbo frame re-render) follows it too (E16)
  rowTargetConnected(row) {
    this.applyTo(row)
  }

  applyTo(row) {
    const query = this.query || ""
    row.classList.toggle("d-none", query !== "" && !(row.dataset.searchText || "").includes(query))
  }
}
