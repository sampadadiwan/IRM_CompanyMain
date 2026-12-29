import { Controller } from "@hotwired/stimulus"

// A Bootstrap popup around a turbo-frame (loan receipts and charges): any link that loads the frame also shows the
// popup, once the form is there. A link can't use data-bs-toggle as well, as Bootstrap cancels the link's own click.
export default class extends Controller {
  open() {
    bootstrap.Modal.getOrCreateInstance(this.element).show()
  }
}
