import { Controller } from "@hotwired/stimulus"

// ④ Manual journal form (openspec/changes/fund-ledger-derived, mocks/manual_journals.html B):
// add / remove lines and show, as the user types, whether the debits equal the credits (H37, review C2: each line has
// a Debit and a Credit box, as on the Transactions page and in the Excel import; the server turns them into each
// account's natural sign). Save is disabled while they don't balance (the model refuses it anyway — E22 / E23 / X12).
// Text is written with textContent only (design Security item 23).
// U8 — Quick fill (preset): puts a common payment's two accounts on the first two lines (debit, then credit) and its
// description; the amount typed in the first Debit is copied into the second Credit until that box is typed in itself.
// The effect line says what the journal does in words: "Fee payable goes down 4,72,000.00 · Bank goes down 4,72,000.00".
export default class extends Controller {
  static targets = ["lines", "line", "template", "destroy", "status", "submit", "effect", "description"]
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

  // A quick-fill button: params debit / credit = account ids (0 or blank = leave for the user), description
  preset(event) {
    const { debit, credit, description } = event.params
    // Two visible lines to fill
    while (this.visibleLines().length < 2) this.add()
    const [first, second] = this.visibleLines()
    this.fillLine(first, debit)
    this.fillLine(second, credit)
    // The second line's Credit follows the first line's Debit until typed in
    const mirror = second.querySelector("input[data-fl-side='credit']")
    if (mirror) mirror.dataset.flMirror = "1"
    if (this.hasDescriptionTarget && !this.descriptionTarget.value) this.descriptionTarget.value = description || ""
    this.recalc()
    // Straight to the amount (or the account, when the preset leaves it to the user)
    const focus = debit ? first.querySelector("input[data-fl-side='debit']") : first.querySelector("select")
    focus?.focus()
  }

  visibleLines() {
    return this.lineTargets.filter((row) => !row.hidden)
  }

  // One line: the account (when given) and empty amounts
  fillLine(row, accountId) {
    const select = row.querySelector("select")
    if (select && accountId) select.value = String(accountId)
    row.querySelectorAll("input[data-fl-side]").forEach((input) => { input.value = "" })
  }

  recalc(event) {
    // Typing in a mirrored Credit box makes it the user's own
    if (event?.target?.dataset?.flMirror) delete event.target.dataset.flMirror
    this.copyMirror()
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
    this.describe(money)
  }

  // The first line's Debit into the second line's Credit, while that box is still mirrored (quick fill)
  copyMirror() {
    const mirror = this.element.querySelector("input[data-fl-mirror='1']")
    const first = this.visibleLines()[0]?.querySelector("input[data-fl-side='debit']")
    if (mirror && first) mirror.value = first.value
  }

  // "Account goes up / down amount" for every line with an account and an amount
  describe(money) {
    if (!this.hasEffectTarget) return
    const parts = []
    this.visibleLines().forEach((row) => {
      const select = row.querySelector("select")
      const type = this.typesValue[select?.value]
      const debit = this.amount(row, "debit")
      const credit = this.amount(row, "credit")
      if (!type || (debit === 0 && credit === 0)) return
      // The option reads "Name (type · Bank)": the name is what comes before the bracket
      const name = select.options[select.selectedIndex].text.replace(/\s*\([^)]*\)\s*$/, "")
      const raises = ["asset", "expense"].includes(type) ? debit > credit : credit > debit
      parts.push(`${name} goes ${raises ? "up" : "down"} ${money(Math.abs(debit - credit))}`)
    })
    this.effectTarget.textContent = parts.length ? `What this does: ${parts.join(" · ")}` : ""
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
