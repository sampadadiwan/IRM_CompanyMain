import { Controller } from "@hotwired/stimulus"

// Rows to tick before one button: shows how many are ticked, and keeps the button off at none.
// openspec/changes/debt-fund-management/phase9-agents.md (H-GB: Proposed receipts)
export default class extends Controller {
  static targets = ["all", "box", "button", "count"]

  connect() {
    this.changed()
  }

  toggleAll() {
    this.boxTargets.forEach((box) => { box.checked = this.allTarget.checked })
    this.changed()
  }

  changed() {
    const count = this.boxTargets.filter((box) => box.checked).length
    if (this.hasButtonTarget) this.buttonTarget.disabled = count === 0
    if (this.hasCountTarget) this.countTarget.textContent = count
    if (this.hasAllTarget) this.allTarget.checked = count > 0 && count === this.boxTargets.length
  }
}
