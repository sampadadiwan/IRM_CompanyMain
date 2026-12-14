import { Controller } from "@hotwired/stimulus"

// Whole-row navigation for Administrate index tables (admin/application/_collection.html.erb).
// Each row carries data-url (its show page) and is focusable: a click anywhere on the row, or Enter
// on a focused row, opens the record. Clicks on the row's own links, buttons and forms (Edit,
// Destroy, a belongs_to link) keep their behaviour.
export default class extends Controller {
  open(event) {
    if (event.type === "keydown" && event.key !== "Enter") return
    if (event.target.closest("a, button, input, select, textarea, form, label")) return
    // Don't navigate away when the user is selecting text in the row
    if (event.type === "click" && window.getSelection()?.toString()) return

    const row = event.target.closest("tr[data-url]")
    if (!row || !this.element.contains(row)) return
    event.preventDefault()
    window.Turbo.visit(row.dataset.url)
  }
}
