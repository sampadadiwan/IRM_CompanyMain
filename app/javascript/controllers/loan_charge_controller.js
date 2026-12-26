import { Controller } from "@hotwired/stimulus"

// Add a charge: the suggested amount and its working belong to penal interest only, so another type hides the working
// and never keeps the suggestion as its own amount.
export default class extends Controller {
  static targets = ["type", "amount", "working"]
  static values = { suggested: String }

  connect() {
    this.toggle()
  }

  typeChanged() {
    const penal = this.toggle()
    if (penal && !this.amountTarget.value) this.amountTarget.value = this.suggestedValue
    if (!penal && this.amountTarget.value === this.suggestedValue) this.amountTarget.value = ""
  }

  toggle() {
    const penal = this.typeTarget.value === "penal_interest"
    this.workingTarget.classList.toggle("d-none", !penal)
    return penal
  }
}
