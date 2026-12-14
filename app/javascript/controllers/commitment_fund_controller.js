import { Controller } from "@hotwired/stimulus"

// The Fund select on the new capital commitment form (capital_commitments/_form.html.erb). Fund
// closes, unit types, currency and custom fields on the form all come from the fund, so choosing
// one reloads the new commitment page for it, keeping the stakeholder and form type already chosen.
// A full page load, like the New Commitment links (data-turbo false): the form's select2 and Trix
// fields are set up on load.
export default class extends Controller {
  static values = { url: String, formTypeId: String }

  reload(event) {
    const url = new URL(this.urlValue, window.location.origin)
    const current = new URLSearchParams(window.location.search)
    // The stakeholder select is shown only once there is a fund: until then the stakeholder is the
    // one the page was opened with
    const investorSelect = this.element.closest("form")?.querySelector("[name='capital_commitment[investor_id]']")
    const investorId = investorSelect?.value || current.get("capital_commitment[investor_id]")

    if (event.target.value) url.searchParams.set("capital_commitment[fund_id]", event.target.value)
    if (investorId) url.searchParams.set("capital_commitment[investor_id]", investorId)
    if (this.formTypeIdValue) url.searchParams.set("capital_commitment[form_type_id]", this.formTypeIdValue)

    window.location.assign(url.toString())
  }
}
