import { Controller } from "@hotwired/stimulus"

// ④ Manual journal form (openspec/changes/fund-ledger-derived, mocks/manual_journals.html B):
// add / remove lines and show, as the user types, whether the debits equal the credits (H37, review C2: each line has
// a Debit and a Credit box, as on the Transactions page and in the Excel import; the server turns them into each
// account's natural sign). Save is disabled while they don't balance (the model refuses it anyway — E22 / E23 / X12).
// Text is written with textContent only (design Security item 23).
export default class extends Controller {
  static targets = ["lines", "line", "template", "destroy", "status", "submit"]
  static values = { types: Object }

  connect() {
    this.recalc()
  }

  add() {
    const html = this.templateTarget.innerHTML.replaceAll("NEW_LINE", `new_${Date.now()}`)
    this.linesTarget.insertAdjacentHTML("beforeend", html)
    this.recalc()
  }

  remove(event) {
    const row = event.currentTarget.closest("tr")
    const destroy = row.querySelector("[data-fund-ledger-journal-target='destroy']")
    if (destroy) {
      // A saved line: mark it for deletion and hide it
      destroy.value = "1"
      row.hidden = true
    } else {
      row.remove()
    }
    this.recalc()
  }

  recalc() {
    let debits = 0
    let credits = 0
    let lines = 0
    this.lineTargets.forEach((row) => {
      if (row.hidden) return
      const select = row.querySelector("select")
      const hint = row.querySelector("[data-fl-hint]")
      const type = this.typesValue[select?.value]
      // What a debit and a credit do to the chosen account (polish mock C)
      if (hint) hint.textContent = this.hintFor(type)
      const debit = this.amount(row, "debit")
      const credit = this.amount(row, "credit")
      if (!type || (debit === 0 && credit === 0)) return
      lines += 1
      debits += debit
      credits += credit
    })
    const imbalance = debits - credits
    const balanced = lines >= 2 && Math.abs(imbalance) < 0.01
    const money = (n) => n.toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })
    // Grey until there are two lines, then green when both sides match, red when they don't
    this.statusTarget.classList.toggle("alert-secondary", lines < 2)
    this.statusTarget.classList.toggle("alert-success", balanced)
    this.statusTarget.classList.toggle("alert-danger", lines >= 2 && !balanced)
    if (lines < 2) {
      this.statusTarget.textContent = "A journal needs at least two lines — the debits must equal the credits"
    } else if (balanced) {
      this.statusTarget.textContent = `Balanced: debits ${money(debits)} = credits ${money(credits)}`
    } else {
      this.statusTarget.textContent = `Debits ${money(debits)} and credits ${money(credits)} don't balance: difference ${money(Math.abs(imbalance))}`
    }
    if (this.hasSubmitTarget) this.submitTarget.disabled = !balanced
  }

  // A line's Debit or Credit box as a number (commas allowed); 0 when blank or not a number
  amount(row, side) {
    const value = parseFloat((row.querySelector(`input[data-fl-side='${side}']`)?.value || "").replace(/,/g, ""))
    return Number.isNaN(value) ? 0 : value
  }

  // What a debit and a credit do to an account of this type
  hintFor(type) {
    if (["asset", "expense"].includes(type)) return "debit → goes up · credit → goes down"
    if (["liability", "capital", "income", "gain_loss"].includes(type)) return "credit → goes up · debit → goes down"
    return ""
  }
}
