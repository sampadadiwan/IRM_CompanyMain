import { Controller } from "@hotwired/stimulus"

// The covenant popups (debt-fund-management, card ⑤):
// - Add covenant: limits and KPI fields only for a covenant on a figure; adds and removes dated limits from a <template>
// - Record result: the figure's box only when there is a figure to type
export default class extends Controller {
  static targets = ["choice", "figureOnly", "rows", "template"]

  connect() {
    this.toggle()
  }

  // `choice` is the kind of covenant, or the answers to a test; "figure" is the one with a number
  toggle() {
    if (!this.hasChoiceTarget) return

    const chosen = this.choiceTargets.find(field => field.type !== "radio" || field.checked)
    const figure = chosen?.value === "figure"
    this.figureOnlyTargets.forEach(section => {
      section.classList.toggle("d-none", !figure)
      // A hidden box isn't sent, and can't stop the form over a figure nobody can see
      section.querySelectorAll("input, select").forEach(field => { field.disabled = !figure })
    })
  }

  addRow() {
    // The template carries NEW where the row number goes
    this.rowsTarget.insertAdjacentHTML("beforeend", this.templateTarget.innerHTML.replaceAll("NEW", Date.now()))
  }

  removeRow(event) {
    event.currentTarget.closest("[data-covenant-row]").remove()
  }
}
