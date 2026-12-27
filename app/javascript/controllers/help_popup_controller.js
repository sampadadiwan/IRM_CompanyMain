import { Controller } from "@hotwired/stimulus"

// Beside the `modal` controller on a help popup loaded into the remote_modal frame. Bootstrap gives the focus back only
// for popups opened by data-bs-toggle, so a popup opened by a link has to do it itself: someone using the
// keyboard carries on from the button they pressed (compliance-trust-and-daily-use E50).
export default class extends Controller {
  connect() {
    this.returnFocus = () => this.opener()?.focus({ preventScroll: true })
    this.element.addEventListener("hidden.bs.modal", this.returnFocus)
  }

  disconnect() {
    this.element.removeEventListener("hidden.bs.modal", this.returnFocus)
  }

  // The visible link whose address the frame loaded. Not document.activeElement: controllers load on demand, so by the
  // time this connects the popup may already have taken the focus
  opener() {
    const src = this.element.closest("turbo-frame")?.src
    return [...document.querySelectorAll('a[data-turbo-frame="remote_modal"]')].find((a) => a.href === src && a.offsetParent !== null)
  }
}
