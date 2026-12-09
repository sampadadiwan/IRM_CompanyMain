import { Controller } from "@hotwired/stimulus"

// distribution-payout-files ① — the Payout File Format page: shows the NACHA or the bank template settings for the
// chosen kind, and the fund account box only while the balancing debit is ticked. Purely visual: the server
// validates whatever is posted (X1–X8).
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
}
