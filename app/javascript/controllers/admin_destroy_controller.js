import { Controller } from "@hotwired/stimulus"

// Delete confirmation on the Administrate admin screens (admin/application/_destroy_modal.html.erb).
// Sits on <body> of the admin layout so every Destroy button can reach it: index rows, nested
// has_many tables on a show page, and the show page header. The button's data attributes
// (AdminDestroyHelper#admin_destroy_button) are copied in with textContent - record names are
// user-typed - and only the cards that apply to that model are shown.
export default class extends Controller {
  static targets = ["modal", "form", "model", "name", "softText", "hardText",
                    "dependentsCard", "dependents", "restrictsCard", "restricts", "auditedCard"]

  open(event) {
    const d = event.currentTarget.dataset
    this.formTarget.action = d.url
    this.modelTarget.textContent = d.model || ""
    this.nameTarget.textContent = d.name || ""

    const soft = d.soft === "true"
    this.softTextTarget.hidden = !soft
    this.hardTextTarget.hidden = soft

    this.dependentsTarget.textContent = d.dependents || ""
    this.dependentsCardTarget.hidden = !d.dependents
    this.restrictsTarget.textContent = d.restricts || ""
    this.restrictsCardTarget.hidden = !d.restricts
    this.auditedCardTarget.hidden = d.audited !== "true"

    window.bootstrap.Modal.getOrCreateInstance(this.modalTarget).show()
  }
}
