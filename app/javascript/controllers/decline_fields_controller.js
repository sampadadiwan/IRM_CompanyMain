import { Controller } from "@hotwired/stimulus"

// Deal investor form: shows the decline reason and comment only while Status is Declined.
// Markup: deal_investors/_status_and_decline_fields.html.erb
export default class extends Controller {
  static targets = ["status", "fields"]
  static values = { declined: String }

  connect() {
    this.toggle()
  }

  toggle() {
    const declined = this.statusTarget.value === this.declinedValue
    this.fieldsTarget.classList.toggle("d-none", !declined)
    // Disabled fields are not submitted
    this.fieldsTarget.querySelectorAll("select, textarea").forEach(field => { field.disabled = !declined })
  }
}
