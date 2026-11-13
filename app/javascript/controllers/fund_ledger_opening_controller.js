import { Controller } from "@hotwired/stimulus"

// Setup wizard step 5 — the opening balance as a Balance Sheet (fund_ledger_setups/_opening): adds up what the fund owns
// and what it owes plus investors' capital as the user types, says whether they balance, and keeps "Send for approval"
// off until they do (the model refuses an unbalanced journal anyway). Text is written with textContent only.
// Worked example W7 — features/funds/fund_ledger/setup_wizard.feature
export default class extends Controller {
  static targets = ["owns", "owes", "ownsTotal", "owesTotal", "status", "submit"]

  connect() {
    this.recalc()
  }

  recalc() {
    const owns = this.sum(this.ownsTargets)
    const owes = this.sum(this.owesTargets)
    const money = (n) => n.toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })
    this.ownsTotalTarget.textContent = money(owns)
    this.owesTotalTarget.textContent = money(owes)
    const empty = owns === 0 && owes === 0
    const balanced = !empty && Math.abs(owns - owes) < 0.01
    // Grey until something is typed, green when the sides match, red when they don't
    this.statusTarget.classList.toggle("alert-secondary", empty)
    this.statusTarget.classList.toggle("alert-success", balanced)
    this.statusTarget.classList.toggle("alert-danger", !empty && !balanced)
    if (empty) {
      this.statusTarget.textContent = "Type the balances from the audited Balance Sheet — the two sides must be equal"
    } else if (balanced) {
      this.statusTarget.textContent = `Balanced: what the fund owns ${money(owns)} = what it owes and investors' capital ${money(owes)}`
    } else {
      this.statusTarget.textContent = `What the fund owns ${money(owns)} and what it owes plus capital ${money(owes)} differ by ${money(Math.abs(owns - owes))}`
    }
    // The submit button sits outside the form (form= attribute), so it is found by id
    const submit = document.getElementById("fl_setup_next")
    if (submit) submit.disabled = !balanced
  }

  // The inputs as numbers (commas allowed; blank or not a number = 0)
  sum(inputs) {
    return inputs.reduce((total, input) => {
      const value = parseFloat((input.value || "").replace(/,/g, ""))
      return total + (Number.isNaN(value) ? 0 : value)
    }, 0)
  }
}
