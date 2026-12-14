import { Controller } from "@hotwired/stimulus"

// The Send To Fund popup's Send button (investor_kycs/_send_to_fund_modal): enabled only once the
// "I confirm all details…" box is ticked and, when the documents have open points (ack), the word
// "confirm" is typed. The server checks both again (InvestorKycsController#send_to_fund_refusal).
//
// Usage: <form data-controller="send-to-fund" data-send-to-fund-ack-value="true"> with targets
//        check (the checkbox), typed (the text field, ack only) and submit (the Send button)
export default class extends Controller {
  static targets = ["check", "typed", "submit"]
  static values = { ack: Boolean }

  connect() {
    // Each opening starts unticked: a tick left from a cancelled attempt must not count as this confirmation
    this.modal = this.element.closest(".modal")
    this.onShow = () => this.reset()
    this.modal?.addEventListener("show.bs.modal", this.onShow)
    this.update()
  }

  disconnect() {
    this.modal?.removeEventListener("show.bs.modal", this.onShow)
  }

  // Clear the tick and the typed word, which disables Send again
  reset() {
    if (this.hasCheckTarget) this.checkTarget.checked = false
    if (this.hasTypedTarget) this.typedTarget.value = ""
    this.update()
  }

  update() {
    const ticked = this.hasCheckTarget && this.checkTarget.checked
    const typed = !this.ackValue || (this.hasTypedTarget && this.typedTarget.value.trim().toLowerCase() === "confirm")
    if (this.hasSubmitTarget) this.submitTarget.disabled = !(ticked && typed)
  }
}
