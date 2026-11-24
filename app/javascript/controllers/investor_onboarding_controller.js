import { Controller } from "@hotwired/stimulus"
import { get } from "@rails/request.js"

// Onboard Stakeholder wizard (investor_onboardings/new). Step navigation and per-step validation
// are the shared wizard controller's; this one only shows/hides the optional sections, keeps the
// KYC form list in step with the KYC type, redraws the fund-dependent fields and prefills a known advisor.
// The server re-checks everything (InvestorOnboarding), so hiding a section here is cosmetic.
export default class extends Controller {
  static targets = [
    "primaryEmail", "primaryEmailLabel",
    "addUser", "userFields",
    "kycType", "formType", "formTypeGroup",
    "addCommitment", "commitmentFields",
    "advisorSection", "advisorNeedsCommitment", "addAdvisor", "advisorFields",
    "advisorFirstName", "advisorLastName", "advisorEntityName",
    "sendNotification", "notificationFields", "adhocOption", "adhocFields"
  ]

  static values = {
    formTypes: Object,        // { IndividualKyc: [[label, id], ...], NonIndividualKyc: [...] }
    fundFieldsUrl: String,
    advisorLookupUrl: String
  }

  connect() {
    this.kycTypeChanged()
    this.refresh()
  }

  refresh() {
    const commitment = this.checked(this.addCommitmentTarget)
    this.show(this.userFieldsTarget, this.checked(this.addUserTarget))
    this.show(this.commitmentFieldsTarget, commitment)

    if (this.hasAdvisorSectionTarget) {
      this.show(this.advisorNeedsCommitmentTarget, !commitment)
      this.show(this.advisorSectionTarget, commitment)
      this.show(this.advisorFieldsTarget, commitment && this.checked(this.addAdvisorTarget))
    }

    // Ad-hoc emails go through a fund, so without a commitment only "KYC required" is offered
    if (!commitment) {
      const kycRequired = this.element.querySelector("input[name='investor_onboarding[notification_kind]'][value='kyc_required']")
      if (kycRequired) kycRequired.checked = true
    }
    this.show(this.adhocOptionTarget, commitment)
    this.show(this.notificationFieldsTarget, this.checked(this.sendNotificationTarget))
    this.show(this.adhocFieldsTarget, commitment && this.notificationKind() === "adhoc")
  }

  primaryEmailChanged() {
    this.primaryEmailLabelTarget.textContent = this.primaryEmailTarget.value.trim() || "the primary email"
  }

  // The KYC form list depends on the type; a single form (or none) needs no choice, so the select is hidden
  kycTypeChanged() {
    const className = this.kycTypeTarget.value === "Non Individual" ? "NonIndividualKyc" : "IndividualKyc"
    const options = this.formTypesValue[className] || []
    const select = this.formTypeTarget
    const wanted = select.value || select.dataset.selected

    select.replaceChildren(...options.map(([label, id]) => new Option(label, id)))
    if (options.some(([, id]) => String(id) === String(wanted))) select.value = wanted
    this.show(this.formTypeGroupTarget, options.length > 1)
  }

  fundChanged(event) {
    const params = new URLSearchParams({ fund_id: event.target.value })
    get(`${this.fundFieldsUrlValue}?${params}`, { responseKind: "turbo-stream" })
  }

  // Fills only empty fields, so nothing the user typed is overwritten. The server answers only for
  // advisors this company already works with, and the same empty answer for every other email.
  async advisorEmailChanged(event) {
    const email = event.target.value.trim()
    if (!email) return

    const response = await get(`${this.advisorLookupUrlValue}?${new URLSearchParams({ email })}`, { responseKind: "json" })
    if (!response.ok) return

    const advisor = await response.json
    const fill = (target, value) => { if (value && !target.value.trim()) target.value = value }
    fill(this.advisorFirstNameTarget, advisor.first_name)
    fill(this.advisorLastNameTarget, advisor.last_name)
    fill(this.advisorEntityNameTarget, advisor.entity_name)
  }

  notificationKind() {
    const checked = this.element.querySelector("input[name='investor_onboarding[notification_kind]']:checked")
    return checked ? checked.value : null
  }

  checked(input) {
    return input && input.checked
  }

  show(element, visible) {
    element.classList.toggle("d-none", !visible)
  }
}
