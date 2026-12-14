import { Controller } from "@hotwired/stimulus"

// Opens its modal as soon as it connects: popups the server sends in response to something the user
// just did (the KYC "verified" popup after Verify, a report detail loaded into the remote_modal
// frame, ...).
//
// Once only. Turbo keeps a copy of the page for the browser's Back / Forward, and that copy still
// holds this element, so restoring it connects the controller again. Without a guard every Back
// re-opened the popup (close it, go Back, it pops up again). The first open marks the element
// (data-modal-shown); the cached copy carries the mark, so a restored element stays closed.
// A real visit gets fresh, unmarked HTML from the server and opens as before.
// (custom/modal_restore_cleanup.js puts a copy cached while the popup was open back to closed markup.)
export default class extends Controller {
  connect() {
    // Already shown on this page before it was cached: a Back / Forward restore, leave it closed
    if (this.element.dataset.modalShown) return

    this.modal = new bootstrap.Modal(this.element)
    this.modal.show()
    this.element.dataset.modalShown = "true"
  }

  disconnect() {
    // Nothing to hide when connect() skipped a restored copy
    this.modal?.hide()
  }
}
