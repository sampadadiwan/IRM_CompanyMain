// Investor names and amounts in a channel's messages (integration-connections D14):
// switching on opens the "Immediate Actions" confirmation; switching off submits at once.
// The modal is moved to <body> so the theme card's stacking context can't clip it.
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["toggle", "offForm"]
  static values = { modal: String }

  connect() {
    const modal = document.getElementById(this.modalValue)
    if (modal && modal.parentElement !== document.body) document.body.appendChild(modal)
  }

  change() {
    if (this.toggleTarget.checked) {
      this.toggleTarget.checked = false
      const modal = document.getElementById(this.modalValue)
      if (modal && window.bootstrap) window.bootstrap.Modal.getOrCreateInstance(modal).show()
    } else {
      this.offFormTarget.requestSubmit()
    }
  }
}
