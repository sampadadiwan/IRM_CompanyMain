import { Controller } from "@hotwired/stimulus"

// Sizes a sandboxed email frame (layouts/_sandboxed_email, popup: true) to the email inside it,
// for the "View email sent" popup on the notifications list (notifications/email).
//
// The full-page notification uses the partial's inline script instead. A popup needs this one
// because the frame loads while the modal is still fading in: until the modal is shown the email
// is not laid out and measures 0, so it is measured again once the modal is fully open. The
// frame's CSS caps the height (max-height), and a longer email scrolls inside the frame.
export default class extends Controller {
  connect() {
    this.fit = this.fit.bind(this)
    // Step 1: measure when the email has loaded (and now, if it already has)
    this.element.addEventListener("load", this.fit)
    this.fit()
    // Step 2: measure again once the surrounding modal has finished opening
    this.modal = this.element.closest(".modal")
    this.modal?.addEventListener("shown.bs.modal", this.fit)
  }

  disconnect() {
    this.element.removeEventListener("load", this.fit)
    this.modal?.removeEventListener("shown.bs.modal", this.fit)
  }

  // Frame height = the email's full height (max-height in the markup keeps it on screen)
  fit() {
    const doc = this.element.contentDocument
    if (!doc || doc.readyState !== "complete" || !doc.documentElement) return
    const height = doc.documentElement.scrollHeight
    if (height > 0) this.element.style.height = `${height}px`
  }
}
