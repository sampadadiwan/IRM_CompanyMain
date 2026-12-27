import { Controller } from "@hotwired/stimulus"

// Record receipt on a loan in default (debt-fund-management, H57): choosing which payments to settle means nothing for a
// settlement, where every rupee is principal, so that part is hidden while it is chosen
export default class extends Controller {
  static targets = ["choice", "ordinary"]

  toggle() {
    const settlement = this.choiceTargets.some(choice => choice.checked && choice.value === "settlement")
    this.ordinaryTargets.forEach(section => section.classList.toggle("d-none", settlement))
  }
}
