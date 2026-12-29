import { Controller } from "@hotwired/stimulus"
import { formatLocaleDate } from "custom/locale_date_format"

// Stock conversion form: "To Portfolio Company" drives the "To Instrument" list.
// Choosing a company other than the holding's own (a merger, ABC → XYZ) shows an inline warning,
// and Save then opens the "Immediate Actions" popup (_cross_company_modal) that lists what the
// transfer does. Only its "Transfer holding" button sets confirm_cross_company, which the server
// requires for a cross-company conversion - so the impact is always seen before the holding moves.
export default class extends Controller {
  static targets = ["form", "company", "instrument", "warning", "toName", "confirm", "modal",
                    "fromQuantity", "toQuantity", "fromQuantityText", "toQuantityText", "toInstrumentText", "conversionDateText"]
  static values = { fromCompanyId: Number, fromCompanyName: String, instruments: Array, selectedInstrumentId: Number }

  connect() {
    this.setNames()
  }

  companyChanged() {
    const options = this.instrumentsValue.filter((i) => i.company_id === this.companyId())

    this.instrumentTarget.replaceChildren(...options.map((i) => {
      const option = document.createElement("option")
      option.value = i.id
      option.textContent = i.name
      option.selected = i.id === this.selectedInstrumentIdValue
      return option
    }))

    this.warningTarget.classList.toggle("d-none", !this.crossCompany())
    this.setNames()
    // A confirmation given for one company must not carry over to another.
    this.confirmTarget.value = "0"
  }

  // Form submit: an ordinary conversion goes straight through; a cross-company one stops here
  // until the popup is confirmed.
  review(event) {
    if (!this.crossCompany() || this.confirmTarget.value === "1") return

    event.preventDefault()
    event.stopImmediatePropagation()
    this.fillModal()
    bootstrap.Modal.getOrCreateInstance(this.modalTarget).show()
  }

  confirmTransfer() {
    this.confirmTarget.value = "1"
    bootstrap.Modal.getOrCreateInstance(this.modalTarget).hide()
    this.formTarget.requestSubmit()
  }

  // ---- helpers ----

  companyId() {
    return Number(this.companyTarget.value)
  }

  crossCompany() {
    return this.companyId() !== this.fromCompanyIdValue
  }

  setNames() {
    const name = this.companyTarget.selectedOptions[0]?.textContent || ""
    this.toNameTargets.forEach((el) => { el.textContent = name })
  }

  fillModal() {
    this.setNames()
    this.fromQuantityTextTarget.textContent = this.fromQuantityTarget.value || "0"
    this.toQuantityTextTarget.textContent = this.toQuantityTarget.value || "0"
    this.toInstrumentTextTarget.textContent = this.instrumentTarget.selectedOptions[0]?.textContent || ""
    // The locale-date input keeps the ISO value in a hidden field; show it in the app's date format
    const iso = this.formTarget.querySelector('input[type="hidden"][name="stock_conversion[conversion_date]"]')?.value
    this.conversionDateTextTarget.textContent = iso ? formatLocaleDate(iso) : "not set"
  }
}
