import { Controller } from "@hotwired/stimulus"

// ④ Manual journal form (openspec/changes/fund-ledger-derived, mocks/manual_journals.html B):
// add / remove lines and show, as the user types, whether the debits equal the credits (H37, review C2: each line has
// a Debit and a Credit box, as on the Transactions page and in the Excel import; the server turns them into each
// account's natural sign). Save is disabled while they don't balance (the model refuses it anyway — E22 / E23 / X12).
// Text is written with textContent only (design Security item 23).
// U8 — Quick fill (preset): puts a common payment's two accounts on the first two lines (debit, then credit) and its
// description; the amount typed in the first Debit is copied into the second Credit until that box is typed in itself.
// The effect line says what the journal does in words: "Fee payable goes down 4,72,000.00 · Bank goes down 4,72,000.00".
// fund-ledger-simplify phase 4 (mocks/simplify/05_journals.html B, K6, L7): the controller sits on the page (the
// "What happened?" choices are outside the form). A choice sets the Type, fills the accounts it knows and the narration
// (as Quick fill did), and is remembered per user in the browser; "Correct a mistake" opens the reversal picker. The
// effect table lists each account's Debit / Credit and its balance now → after (balances = the newest generated
// statements' figures, in cents, natural sign; Dr / Cr on India sites).
export default class extends Controller {
  static targets = ["lines", "line", "template", "destroy", "status", "submit", "effect", "description", "kind", "choice",
    "reversePanel", "reverseForm", "effectTable", "effectRows"]
  static values = { types: Object, balances: Object, balancesAt: String, drcr: Boolean, storageKey: String }

  connect() {
    this.recalc()
    this.restoreChoice()
  }

  // A "What happened?" choice: params key, kind (voucher type), debit / credit (account ids or blank), description
  choose(event) {
    const { key, kind, debit, credit, description } = event.params
    this.markChoice(key)
    this.remember(key)
    // "Correct a mistake" never fills lines: an approved journal is reversed, not edited
    const correcting = key === "correct"
    if (this.hasReversePanelTarget) this.reversePanelTarget.hidden = !correcting
    if (correcting) {
      this.reversePanelTarget.scrollIntoView({ block: "nearest" })
      return
    }
    if (this.hasKindTarget && kind && !this.kindTarget.disabled) this.kindTarget.value = kind
    // The narration follows the choice unless the user typed their own
    if (this.hasDescriptionTarget && (!this.descriptionTarget.value || this.descriptionTarget.value === this.lastNarration)) {
      this.descriptionTarget.value = description || ""
      this.lastNarration = this.descriptionTarget.value
    }
    this.preset({ params: { debit, credit, description: null } })
  }

  // The chosen card looks pressed; the others not
  markChoice(key) {
    this.choiceTargets.forEach((button) => {
      const on = button.dataset.fundLedgerJournalKeyParam === key
      button.classList.toggle("active", on)
      button.setAttribute("aria-pressed", on ? "true" : "false")
    })
  }

  // L7: the last choice, per user, in this browser (storage can be unavailable: then nothing is remembered)
  remember(key) {
    try { if (this.storageKeyValue) window.localStorage.setItem(this.storageKeyValue, key) } catch (_e) { /* storage blocked */ }
  }

  // L7: a new, untouched journal puts the focus on the last choice (Enter applies it) — it is never applied by itself,
  // so nothing is filled that the user didn't ask for
  restoreChoice() {
    if (!this.hasChoiceTarget) return
    let key = null
    try { key = this.storageKeyValue ? window.localStorage.getItem(this.storageKeyValue) : null } catch (_e) { key = null }
    if (!key || key === "correct") return
    const typed = this.lineTargets.some((row) => row.querySelector("select")?.value || this.amount(row, "debit") || this.amount(row, "credit"))
    if (typed) return
    const button = this.choiceTargets.find((b) => b.dataset.fundLedgerJournalKeyParam === key)
    if (!button) return
    button.title = "Your last choice: press Enter or click to use it again"
    button.focus({ preventScroll: true })
  }

  // The reversal picker: the form posts to the chosen journal's Reverse
  reversePick(event) {
    if (this.hasReverseFormTarget) this.reverseFormTarget.action = event.target.value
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
    if (description && this.hasDescriptionTarget && !this.descriptionTarget.value) this.descriptionTarget.value = description
    this.recalc()
    // Straight to the amount (or the account, when the preset leaves it to the user)
    const focus = debit ? first.querySelector("input[data-fl-side='debit']") : first.querySelector("select")
    focus?.focus()
  }

  visibleLines() {
    return this.lineTargets.filter((row) => !row.hidden)
  }

  // One line: the account (blank = for the user to pick, so a previous choice's account is cleared) and empty amounts
  fillLine(row, accountId) {
    const select = row.querySelector("select")
    if (select) select.value = accountId ? String(accountId) : ""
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
    this.submitTargets.forEach((button) => { button.disabled = !balanced })
    this.describe(money)
  }

  // The first line's Debit into the second line's Credit, while that box is still mirrored (quick fill)
  copyMirror() {
    const mirror = this.element.querySelector("input[data-fl-mirror='1']")
    const first = this.visibleLines()[0]?.querySelector("input[data-fl-side='debit']")
    if (mirror && first) mirror.value = first.value
  }

  // "Account goes up / down amount" for every line with an account and an amount, and the effect table's rows
  describe(money) {
    if (!this.hasEffectTarget) return
    const parts = []
    const rows = []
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
      rows.push({ name, type, debit, credit, accountId: select.value })
    })
    this.effectTarget.textContent = parts.length ? `What this does: ${parts.join(" · ")}` : ""
    this.effectRowsFor(rows, money)
  }

  // The effect table: account · Debit · Credit · balance now → after. A balance is in cents in the account's natural
  // sign; a debit raises an asset or expense, a credit everything else
  effectRowsFor(rows, money) {
    if (!this.hasEffectRowsTarget) return
    const body = this.effectRowsTarget
    body.replaceChildren()
    if (this.hasEffectTableTarget) this.effectTableTarget.hidden = rows.length === 0
    rows.forEach(({ name, type, debit, credit, accountId }) => {
      const tr = document.createElement("tr")
      const cell = (text, right) => {
        const td = document.createElement("td")
        if (right) td.className = "text-end text-nowrap"
        td.textContent = text
        tr.appendChild(td)
      }
      cell(name, false)
      cell(debit ? money(debit) : "", true)
      cell(credit ? money(credit) : "", true)
      const now = this.balancesValue[accountId]
      if (now === undefined || now === null) {
        cell("—", true)
      } else {
        const change = ["asset", "expense"].includes(type) ? debit - credit : credit - debit
        const before = Number(now) / 100
        cell(`${this.balance(before, type, money)} → ${this.balance(before + change, type, money)}`, true)
      }
      body.appendChild(tr)
    })
  }

  // A balance as the site shows it: "5,90,000.00 Cr" (India, Tally's Dr / Cr) or "-5,90,000.00" (US)
  balance(amount, type, money) {
    if (Math.abs(amount) < 0.005) return "0"
    if (!this.drcrValue) return money(amount)
    const debitNatural = ["asset", "expense"].includes(type)
    const side = (amount > 0) === debitNatural ? "Dr" : "Cr"
    return `${money(Math.abs(amount))} ${side}`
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
