import { Controller } from "@hotwired/stimulus"

// ④ Manual journal form (openspec/changes/fund-ledger-derived, mocks/manual_journals.html B):
// add / remove lines and show, as the user types, whether the lines balance:
//   Δassets = Δliabilities + Δcapital, where income and gains add to capital and expenses reduce it.
// Save is disabled while they don't balance (the model refuses it anyway — E22 / E23 / X12).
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
    // asset and expense lines on one side; liability, capital, income and gain on the other
    let assetSide = 0
    let otherSide = 0
    let lines = 0
    this.lineTargets.forEach((row) => {
      if (row.hidden) return
      const select = row.querySelector("select")
      const input = row.querySelector("input[type='text']")
      const hint = row.querySelector("[data-fl-hint]")
      const type = this.typesValue[select?.value]
      // The sign hint for the chosen account's type (polish mock C)
      if (hint) hint.textContent = this.hintFor(type)
      const amount = parseFloat((input?.value || "").replace(/,/g, ""))
      if (!type || Number.isNaN(amount)) return
      lines += 1
      if (["asset", "expense"].includes(type)) { assetSide += amount } else { otherSide += amount }
    })
    const imbalance = assetSide - otherSide
    const balanced = lines >= 2 && Math.abs(imbalance) < 0.01
    const money = (n) => n.toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })
    const sides = `asset and expense side ${money(assetSide)} · other side ${money(otherSide)}`
    // Grey until there are two lines, then green when both sides match, red when they don't
    this.statusTarget.classList.toggle("alert-secondary", lines < 2)
    this.statusTarget.classList.toggle("alert-success", balanced)
    this.statusTarget.classList.toggle("alert-danger", lines >= 2 && !balanced)
    if (lines < 2) {
      this.statusTarget.textContent = "A journal needs at least two lines — they must add up"
    } else if (balanced) {
      this.statusTarget.textContent = `Balanced: assets = liabilities + capital — ${sides}`
    } else {
      this.statusTarget.textContent = `Lines don't balance: difference ${money(Math.abs(imbalance))} — ${sides}`
    }
    if (this.hasSubmitTarget) this.submitTarget.disabled = !balanced
  }

  // How to sign an amount on an account of this type
  hintFor(type) {
    if (["asset", "liability", "capital"].includes(type)) return "↘ going down → negative · ↗ going up → positive"
    if (type === "expense") return "an expense → positive"
    if (["income", "gain_loss"].includes(type)) return "income or a gain → positive"
    return ""
  }
}
