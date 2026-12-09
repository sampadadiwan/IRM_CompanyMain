import { Controller } from "@hotwired/stimulus"

// distribution-payout-files ① — the Payout File Format page: shows the NACHA or the bank template settings for the
// chosen kind, the fund account box only while the balancing debit is ticked, and — for a bank template — re-reads
// the template's columns and the example row whenever the file, the header row or a column's filling changes
// (posted to template_columns, which saves nothing). The server validates whatever is finally saved (X1–X16).
export default class extends Controller {
  static targets = ["nacha", "template", "offset"]

  // Format radio changed: show that kind's settings, hide the other's
  switchKind(event) {
    const nacha = event.target.value === "nacha"
    this.nachaTargets.forEach((el) => el.classList.toggle("d-none", !nacha))
    this.templateTargets.forEach((el) => el.classList.toggle("d-none", nacha))
  }

  // Balancing debit ticked: ask for the fund's own account
  toggleOffset(event) {
    this.offsetTargets.forEach((el) => el.classList.toggle("d-none", !event.target.checked))
  }

  // H5, H6 — the template's columns and the example row, without a reload (several quick changes send one request)
  refreshMapping() {
    // Marked busy at once (not after the pause), so nothing reads the table while an answer is still due
    const form = this.element.querySelector("form[data-columns-url]")
    if (form) {
      form.dataset.refreshing = "true"
      // Save waits for the columns: fillings saved against a table still being re-read could land on other columns
      this.setSaving(form, false)
    }
    clearTimeout(this.refreshTimer)
    this.refreshTimer = setTimeout(() => this.postMapping(), 150)
  }

  async postMapping() {
    // The template_columns address rides on the form (FormCard sets this controller and takes no values)
    const form = this.element.querySelector("form[data-columns-url]")
    if (!form) return

    const data = new FormData(form)
    // The page's form is a PATCH; reading columns is its own POST
    data.delete("_method")
    // Only the newest answer is shown: an older one would undo a choice made while it was on its way
    const request = (this.requestCount = (this.requestCount || 0) + 1)
    try {
      const response = await fetch(form.dataset.columnsUrl, {
        method: "POST",
        body: data,
        headers: { Accept: "text/vnd.turbo-stream.html" },
        credentials: "same-origin"
      })
      if (response.ok && request === this.requestCount) window.Turbo.renderStreamMessage(await response.text())
    } finally {
      if (request === this.requestCount) {
        delete form.dataset.refreshing
        this.setSaving(form, true)
      }
    }
  }

  setSaving(form, enabled) {
    const save = form.querySelector("#save_payout_format")
    if (save) save.disabled = !enabled
  }
}
