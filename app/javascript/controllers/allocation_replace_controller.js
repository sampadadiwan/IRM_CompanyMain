import { Controller } from "@hotwired/stimulus"
// The sign-off time under the "I understand" tick, in the app's date-time format (same as Rails-rendered times)
import { formatLocaleDateTime } from "custom/locale_date_format"

// The Allocate screen's "replace the existing account entries?" popup (funds/_allocation_replace_modal.html.erb).
// FundsController#allocate renders the page with it when a run would delete generated entries; it opens at
// once, and "Delete and re-run" stays disabled until the "I understand" box is ticked (the server also
// refuses to start the run without that box's value). Ticking also dates the "Signed off by" line.
export default class extends Controller {
  static targets = ["acknowledge", "submit", "signedAt"]

  connect() {
    // Always start unticked, disabled and undated, whatever the browser restored into the form
    this.acknowledgeTarget.checked = false
    this.submitTarget.disabled = true
    this.signedAtTarget.textContent = ""
    // Open straight away: the page was rendered to ask this question
    bootstrap.Modal.getOrCreateInstance(this.element).show()
  }

  // Ticking enables "Delete and re-run" and dates the sign-off; unticking undoes both
  toggle() {
    const ticked = this.acknowledgeTarget.checked
    this.submitTarget.disabled = !ticked
    this.signedAtTarget.textContent = ticked ? ` on ${formatLocaleDateTime(new Date())}` : ""
  }
}
