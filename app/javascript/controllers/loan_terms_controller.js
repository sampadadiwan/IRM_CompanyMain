import { Controller } from "@hotwired/stimulus"

// The loan terms form (debt-fund-management, steps 2 of Add loan and Change terms):
// - rewrites the "In plain words" panel a moment after typing stops (POST preview; nothing is saved)
// - adds and removes dated rows (changed rates, repayments) from a <template>
export default class extends Controller {
  static targets = ["form", "words", "rows", "template"]
  static values = { previewUrl: String }

  connect() {
    this.refresh()
  }

  disconnect() {
    clearTimeout(this.timer)
    this.request?.abort()
  }

  changed() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.refresh(), 400)
  }

  async refresh() {
    // A newer request replaces one still running, so an old answer never overwrites a new one
    this.request?.abort()
    this.request = new AbortController()
    const body = new FormData(this.formTarget)
    // The form saves with PATCH; the preview is a plain POST
    body.delete("_method")
    try {
      const response = await fetch(this.previewUrlValue, {
        method: "POST", body, signal: this.request.signal,
        headers: { "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content || "", Accept: "text/html" }
      })
      if (response.ok) this.wordsTarget.innerHTML = await response.text()
    } catch (error) {
      if (error.name !== "AbortError") throw error
    }
  }

  // data-loan-terms-list-param names the list; its template carries NEW where the row number goes
  addRow({ params }) {
    const template = this.templateTargets.find(t => t.dataset.list === params.list)
    const rows = this.rowsTargets.find(t => t.dataset.list === params.list)
    rows.insertAdjacentHTML("beforeend", template.innerHTML.replaceAll("NEW", Date.now()))
    this.changed()
  }

  removeRow(event) {
    event.currentTarget.closest("[data-loan-row]").remove()
    this.changed()
  }
}
