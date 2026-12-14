import { Controller } from "@hotwired/stimulus"

// Statement account form, fund ledger box (openspec/changes/fund-ledger-derived, mocks/polish_forms.html C):
// Tax type only applies to income and gain accounts, so it is switched off — with a line saying why — while the
// account's Type is anything else, instead of being refused on save. Safe on forms without the ledger box.
export default class extends Controller {
  static targets = ["type", "tax", "taxNote"]
  static values = { taxed: Array }

  connect() {
    this.toggle()
  }

  toggle() {
    if (!this.hasTypeTarget || !this.hasTaxTarget) return
    const taxed = this.taxedValue.includes(this.typeTarget.value)
    this.taxTarget.disabled = !taxed
    // A disabled select isn't submitted; clear it so a stale tax type can't linger on an expense account
    if (!taxed) this.taxTarget.value = ""
    if (this.hasTaxNoteTarget) this.taxNoteTarget.hidden = taxed
  }
}
