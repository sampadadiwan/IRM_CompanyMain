import { Controller } from "@hotwired/stimulus"

// Stock conversion form: "To Portfolio Company" drives the "To Instrument" list.
// Choosing a company other than the holding's own (a merger, ABC → XYZ) shows a
// warning and the confirmation checkbox the server requires for such a transfer.
export default class extends Controller {
  static targets = ["company", "instrument", "warning", "toName", "toNameConfirm", "confirm"]
  static values = { fromCompanyId: Number, fromCompanyName: String, instruments: Array, selectedInstrumentId: Number }

  companyChanged() {
    const companyId = Number(this.companyTarget.value)
    const options = this.instrumentsValue.filter((i) => i.company_id === companyId)

    this.instrumentTarget.replaceChildren(...options.map((i) => {
      const option = document.createElement("option")
      option.value = i.id
      option.textContent = i.name
      option.selected = i.id === this.selectedInstrumentIdValue
      return option
    }))

    const crossCompany = companyId !== this.fromCompanyIdValue
    const name = this.companyTarget.selectedOptions[0]?.textContent || ""
    this.warningTarget.classList.toggle("d-none", !crossCompany)
    this.toNameTargets.forEach((el) => { el.textContent = name })
    this.toNameConfirmTargets.forEach((el) => { el.textContent = name })
    // A confirmation given for one company must not carry over to another.
    if (this.hasConfirmTarget) this.confirmTarget.checked = false
  }
}
