/**
 * KRA failure screen (openspec kra-lookup-phase-1, E5/E8): keeps "Try again" disabled while the PAN and date of
 * birth are unchanged and the stored answer is still inside its reuse window, and enables it as soon as either
 * value changes. UX only - CkycKraService#get_kra_data applies the same rule on the server.
 */
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["field", "submit", "reason"]
  static values = { blocked: Boolean }

  connect() {
    this.check()
  }

  // The app's date widget may show dd/mm/yyyy while the initial value is ISO yyyy-mm-dd: compare one form
  normalize(value) {
    const text = (value || "").trim().toUpperCase()
    const dmy = text.match(/^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})$/)
    return dmy ? `${dmy[3]}-${dmy[2].padStart(2, "0")}-${dmy[1].padStart(2, "0")}` : text
  }

  // Listens on the wrapper (data-action): the date widget types into its own visible box and updates the
  // hidden field afterwards, so the check runs one tick later
  refresh() {
    setTimeout(() => this.check(), 0)
  }

  check() {
    const changed = this.fieldTargets.some((field) => this.normalize(field.value) !== this.normalize(field.dataset.initial))
    const allowed = changed || !this.blockedValue
    this.submitTargets.forEach((button) => { button.disabled = !allowed })
    this.reasonTargets.forEach((reason) => reason.classList.toggle("d-none", allowed))
  }
}
