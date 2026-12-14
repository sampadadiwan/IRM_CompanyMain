import { Controller } from "@hotwired/stimulus"

// Scenario Studio assumption form: shows the fields of the chosen assumption type and disables the
// others so they are not submitted (Revalue and Follow-on both have a price-per-share field).
// Also narrows the instrument list to the chosen company and switches Revalue between % and price.
export default class extends Controller {
  static values = { backUrl: String }
  static targets = ["kind", "fieldset", "company", "instrument", "revalueMode", "revaluePercent", "revaluePrice", "priceBasis", "priceHint", "dateLabel", "dateHint"]

  connect() {
    this.refresh()
  }

  // Cancel: inside the scenario page the form sits in the "assumption_form" frame - just close it.
  // Opened on its own page (no frame), go back to the scenario.
  cancel() {
    const frame = this.element.closest("turbo-frame")
    if (frame) {
      frame.removeAttribute("src")
      frame.innerHTML = ""
    } else if (this.backUrlValue) {
      window.Turbo ? window.Turbo.visit(this.backUrlValue) : (window.location.href = this.backUrlValue)
    }
  }

  refresh() {
    const kind = this.currentKind()
    this.fieldsetTargets.forEach((fs) => {
      const show = fs.dataset.kinds.split(" ").includes(kind)
      fs.hidden = !show
      fs.querySelectorAll("input, select, textarea").forEach((el) => { el.disabled = !show })
    })
    this.kindTargets.forEach((radio) => {
      radio.closest(".fs-kind-pick")?.classList.toggle("is-active", radio.checked)
    })
    this.filterInstruments()
    this.toggleRevalueMode()
    this.updatePriceHint()
    this.updateDateText(kind)
  }

  updateDateText(kind) {
    const texts = {
      revalue: ["Date of the new value", "When the holding is worth the new amount."],
      exit: ["Sale date", "When the money is received."],
      follow_on: ["Investment date", "When the money is paid to the company."],
      write_off: ["Write-off date", "When the holding is taken to zero."],
      distribute: ["Earliest payout date", "Payouts are never made before this date."]
    }
    const [label, hint] = texts[kind] || ["Date", ""]
    if (this.hasDateLabelTarget) this.dateLabelTarget.textContent = label
    if (this.hasDateHintTarget) this.dateHintTarget.textContent = hint
  }

  currentKind() {
    const checked = this.kindTargets.find((r) => r.checked)
    return checked ? checked.value : "exit"
  }

  filterInstruments() {
    if (!this.hasInstrumentTarget || !this.hasCompanyTarget) return
    const company = this.companyTarget.value
    this.instrumentTarget.querySelectorAll("option[data-company]").forEach((opt) => {
      const match = opt.dataset.company === company
      opt.hidden = !match
      opt.disabled = !match
      if (!match && opt.selected) this.instrumentTarget.value = ""
    })
  }

  toggleRevalueMode() {
    if (!this.hasRevalueModeTarget) return
    const fieldsetHidden = this.revalueModeTarget.disabled
    const priceMode = this.revalueModeTarget.value === "price_per_share"
    if (this.hasRevaluePercentTarget) {
      this.revaluePercentTarget.hidden = priceMode
      this.revaluePercentTarget.querySelectorAll("input").forEach((el) => { el.disabled = fieldsetHidden || priceMode })
    }
    if (this.hasRevaluePriceTarget) {
      this.revaluePriceTarget.hidden = !priceMode
      this.revaluePriceTarget.querySelectorAll("input").forEach((el) => { el.disabled = fieldsetHidden || !priceMode })
    }
  }

  updatePriceHint() {
    if (!this.hasPriceBasisTarget || !this.hasPriceHintTarget) return
    const hints = {
      multiple_of_cost: "Enter a multiple, e.g. 3.2 means the fund gets 3.2 times what it paid for the shares sold.",
      price_per_share: "Enter the price per share in the fund currency. Money received = shares sold × price.",
      proceeds: "Enter the total amount received for the shares sold, in the fund currency."
    }
    this.priceHintTarget.textContent = hints[this.priceBasisTarget.value] || ""
  }
}
