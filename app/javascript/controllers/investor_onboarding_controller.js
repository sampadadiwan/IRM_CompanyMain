import { Controller } from "@hotwired/stimulus"
import { get, post } from "@rails/request.js"

// Onboard Stakeholder wizard (investor_onboardings/new). Step navigation and per-step validation
// are the shared wizard controller's; this one only shows/hides the optional sections, keeps the
// KYC form list in step with the KYC type, redraws the fund-dependent fields and prefills a known advisor.
// The server re-checks everything (InvestorOnboarding), so hiding a section here is cosmetic.
export default class extends Controller {
  static targets = [
    "primaryEmail", "primaryEmailLabel",
    "stakeholderStep", "investorName", "investorNameDuplicate", "primaryEmailDuplicate",
    "addUser", "userFields",
    "kycType", "formType", "formTypeGroup", "taxId", "taxIdDuplicate",
    "addCommitment", "commitmentFields",
    "advisorSection", "advisorNeedsCommitment", "addAdvisor", "advisorFields",
    "advisorFirstName", "advisorLastName", "advisorEntityName", "advisorEntitySelect", "advisorEntityNameGroup",
    "sendNotification", "notificationFields", "kycRequiredFields", "adhocOption", "adhocFields"
  ]

  static values = {
    formTypes: Object,        // { IndividualKyc: [[label, id], ...], NonIndividualKyc: [...] }
    fundFieldsUrl: String,
    advisorLookupUrl: String,
    stakeholderCheckUrl: String,
    taxIdCheckUrl: String,
    // What an outside advisor onboards into, as request parameters ({ fund_id: 3 }, { deal_id: 5 }, ...). The live checks
    // send it, so they look in that record's company (see InvestorOnboardingsController#helper_onboarding)
    delegatedTo: Object,
    // Into an opportunity, deal or sale: step 5 takes the prospect's interest and there are no commitment fields
    forInterest: Boolean
  }

  connect() {
    // No KYC and Notify steps when the opportunity, deal or sale does not ask for a KYC
    if (this.hasKycTypeTarget) this.kycTypeChanged()
    this.refresh()
    if (this.hasAdvisorEntitySelectTarget) this.advisorFirmChanged()
    // A form re-shown after a failed Onboard keeps its Tax ID; warn about it again
    if (this.hasTaxIdTarget && this.taxIdTarget.value.trim()) this.checkTaxId()
  }

  // The new firm's name is asked for only when "Other" is picked
  advisorFirmChanged() {
    this.show(this.advisorEntityNameGroupTarget, this.advisorEntitySelectTarget.value === "other")
  }

  refresh() {
    const commitment = this.hasAddCommitmentTarget && this.checked(this.addCommitmentTarget)
    // An advisor needs something to be given access to: the commitment's fund, or what the interest is in
    const advisorAllowed = commitment || this.forInterestValue
    this.show(this.userFieldsTarget, this.checked(this.addUserTarget))
    if (this.hasCommitmentFieldsTarget) this.show(this.commitmentFieldsTarget, commitment)

    if (this.hasAdvisorSectionTarget) {
      this.show(this.advisorNeedsCommitmentTarget, !advisorAllowed)
      this.show(this.advisorSectionTarget, advisorAllowed)
      this.show(this.advisorFieldsTarget, advisorAllowed && this.checked(this.addAdvisorTarget))
    }

    if (!this.hasSendNotificationTarget) return

    // Ad-hoc emails go through a fund, so without a commitment only "KYC required" is offered
    if (!commitment) {
      const kycRequired = this.element.querySelector("input[name='investor_onboarding[notification_kind]'][value='kyc_required']")
      if (kycRequired) kycRequired.checked = true
    }
    this.show(this.adhocOptionTarget, commitment)
    this.show(this.notificationFieldsTarget, this.checked(this.sendNotificationTarget))
    this.show(this.adhocFieldsTarget, commitment && this.notificationKind() === "adhoc")
    this.show(this.kycRequiredFieldsTarget, this.notificationKind() === "kyc_required")
  }

  primaryEmailChanged() {
    this.primaryEmailLabelTarget.textContent = this.primaryEmailTarget.value.trim() || "the primary email"
  }

  // The stakeholder's name and primary email must be new to the firm: Investor validates both unique, so a
  // duplicate would only fail the whole onboarding at Onboard. Checked as they are typed (debounced) against
  // InvestorOnboardingsController#stakeholder_check; a taken one is shown under its field and holds Next.
  checkStakeholder() {
    clearTimeout(this.stakeholderTimer)
    this.stakeholderCheck = new Promise((resolve) => {
      this.stakeholderTimer = setTimeout(() => this.runStakeholderCheck().then(resolve, resolve), 300)
    })
  }

  async runStakeholderCheck() {
    const params = new URLSearchParams({
      investor_name: this.investorNameTarget.value.trim(),
      primary_email: this.primaryEmailTarget.value.trim()
    })
    this.addDelegatedTarget(params)
    const response = await get(`${this.stakeholderCheckUrlValue}?${params}`, { responseKind: "json" })
    if (!response.ok) return // a failed check never blocks; the server re-checks on Onboard

    const problems = await response.json
    this.showDuplicate(this.investorNameTarget, this.investorNameDuplicateTarget, problems.investor_name)
    this.showDuplicate(this.primaryEmailTarget, this.primaryEmailDuplicateTarget, problems.primary_email)
  }

  showDuplicate(input, feedback, problem) {
    input.classList.toggle("is-invalid", !!problem)
    feedback.classList.toggle("d-none", !problem)
    feedback.replaceChildren()
    if (!problem) return

    feedback.append(problem.message)
    if (problem.url) { // only for a stakeholder this user may open
      feedback.append(": ")
      const link = document.createElement("a")
      link.href = problem.url
      link.target = "_blank"
      link.textContent = problem.name
      feedback.append(link)
    }
  }

  // Runs before the wizard's own Next handler (capture on the step). Waits for a check still in flight,
  // then lets Next through only when neither field is taken.
  async guardStakeholderNext(event) {
    if (!event.target.closest(".nextBtn") || this.allowStakeholderNext) return

    event.preventDefault()
    event.stopImmediatePropagation()
    if (!this.stakeholderCheck) this.checkStakeholder()
    await this.stakeholderCheck

    const taken = [this.investorNameTarget, this.primaryEmailTarget].find((input) => input.classList.contains("is-invalid"))
    if (taken) {
      taken.focus()
      return
    }
    this.allowStakeholderNext = true
    event.target.closest(".nextBtn").click()
    this.allowStakeholderNext = false
  }

  // A Tax ID already on a KYC of another stakeholder in the firm usually means the investor is already
  // here under another name. Unlike a duplicate name or email it is allowed (one person can hold through
  // two stakeholders), so this only warns: it never holds Next or Onboard. Checked as typed (debounced)
  // against InvestorOnboardingsController#tax_id_check - a POST, so the tax id stays out of access logs.
  checkTaxId() {
    clearTimeout(this.taxIdTimer)
    this.taxIdTimer = setTimeout(() => this.runTaxIdCheck(), 300)
  }

  async runTaxIdCheck() {
    const pan = this.taxIdTarget.value.trim()
    if (!pan) return this.showTaxIdWarning(null)

    const response = await post(this.taxIdCheckUrlValue, { body: { pan, ...this.delegatedToValue }, responseKind: "json" })
    if (!response.ok) return // a failed check just shows nothing; it was only ever a warning
    // The field may have changed while this was in flight; only the latest value's answer counts
    if (this.taxIdTarget.value.trim() !== pan) return

    const warning = await response.json
    this.showTaxIdWarning(warning.message ? warning : null)
  }

  showTaxIdWarning(warning) {
    const feedback = this.taxIdDuplicateTarget
    feedback.classList.toggle("d-none", !warning)
    feedback.replaceChildren()
    if (!warning) return

    const icon = document.createElement("i")
    icon.className = "ti ti-alert-triangle me-1"
    feedback.append(icon, warning.message)
    if (warning.url) { // only for a KYC this user may open
      feedback.append(": ")
      const link = document.createElement("a")
      link.href = warning.url
      link.target = "_blank"
      link.textContent = warning.name
      feedback.append(link)
    }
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

    const lookup = new URLSearchParams({ email })
    this.addDelegatedTarget(lookup)
    const response = await get(`${this.advisorLookupUrlValue}?${lookup}`, { responseKind: "json" })
    if (!response.ok) return

    const advisor = await response.json
    const fill = (target, value) => { if (value && !target.value.trim()) target.value = value }
    fill(this.advisorFirstNameTarget, advisor.first_name)
    fill(this.advisorLastNameTarget, advisor.last_name)
    // Their firm is one of the company's, so it is in the dropdown; picked only when none is chosen yet
    const select = this.advisorEntitySelectTarget
    if (advisor.entity_id && !select.value && [...select.options].some((o) => o.value === String(advisor.entity_id))) {
      select.value = String(advisor.entity_id)
      this.advisorFirmChanged()
    }
  }

  // Names the fund, opportunity, deal or sale an outside advisor is onboarding into, so a check looks in that company
  addDelegatedTarget(params) {
    Object.entries(this.delegatedToValue).forEach(([name, id]) => params.set(name, id))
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
