// CKYC 2.0 details form (phase 5): narrows the district list to the pincode (or state) typed and sets
// the state from the pincode, from
// InvestorKycsController#ckyc_districts (E28)
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["pincode", "state", "district"]
  static values = { url: String }

  async narrow() {
    // A full pincode decides the districts on its own (it may belong to another state than the one
    // selected); otherwise the selected state's districts are listed
    const params = new URLSearchParams()
    const pincode = this.pincodeTarget.value.trim()
    if (/^\d{6}$/.test(pincode)) params.set("pincode", pincode)
    else if (this.stateTarget.value) params.set("state", this.stateTarget.value)
    else return

    const response = await fetch(`${this.urlValue}?${params}`, { headers: { Accept: "application/json" } })
    if (!response.ok) return
    const districts = await response.json()
    const current = this.districtTarget.value
    const states = [...new Set(districts.map((d) => d.state))]
    if (params.has("pincode") && states.length === 1 && this.stateTarget.value !== states[0]) this.stateTarget.value = states[0]
    // Built as elements, not HTML: names are shown as text whatever they contain
    this.districtTarget.replaceChildren(new Option("", ""), ...districts.map((d) => new Option(d.name, String(d.code))))
    if (districts.some((d) => String(d.code) === current)) this.districtTarget.value = current
    else if (districts.length === 1) this.districtTarget.value = String(districts[0].code)
  }
}
