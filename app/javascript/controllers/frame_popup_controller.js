import { Controller } from "@hotwired/stimulus"

// A form loaded into a page's turbo-frame (a list's or tab's "New ..." / "Edit"
// link), shown as a Bootstrap popup instead of being pushed into the page.
// Markup comes from layouts/_frame_popup.html.erb — render that partial with
// the form as its block; see its header for usage.
//
// Popup vs inline - decided here, in the browser, because only the page knows
// where the frame sits:
//   * Normally: shown as a modal popup.
//   * Inside a side panel (.offcanvas, e.g. the deals grid's investor panel) or
//     another modal: the panel is its own stacking context below Bootstrap's
//     modal backdrop, so a popup opened from inside it would sit UNDER the
//     backdrop - greyed out and unclickable - and Bootstrap does not stack
//     modals. The modal classes are swapped for FormCard's card classes so the
//     form shows inline in the frame, as it did before popups.
//
// Closing (the header X, a [data-action="frame-popup#close"] button, Escape or
// a backdrop click) empties the frame, so a dismissed form never lingers hidden
// in the page. A save needs no code here: the save's turbo_stream replaces the
// page's frame, which disconnects this controller and hides the popup.
export default class extends Controller {
  static targets = ["dialog", "content", "header", "title", "body"]

  connect() {
    // Step 1 - popup or inline, from where the frame sits on the page
    if (this.element.parentElement?.closest(".offcanvas, .modal")) {
      this.renderInline()
      return
    }

    // Step 2 - the frame this popup was loaded into may be a tab-pane "fade
    // frame" (custom/frame_fade_in.js), which slides in with opacity + transform.
    // Either one turns the frame into the popup's containing block / stacking
    // context: the popup would be laid out inside the frame and drawn under the
    // backdrop until the fade ends. Pin the frame still while it holds a popup.
    this.pinFrame()

    // Step 3 - show it, and empty the frame once it has finished hiding
    this.onHidden = () => this.element.remove()
    this.element.addEventListener("hidden.bs.modal", this.onHidden)
    this.modal = bootstrap.Modal.getOrCreateInstance(this.element)
    this.modal.show()
  }

  disconnect() {
    // Step 4 - the frame was replaced (a save, or another record opened into
    // the same frame): hide the popup so its backdrop and the page's scroll
    // lock go with it
    if (!this.modal) return
    this.element.removeEventListener("hidden.bs.modal", this.onHidden)
    this.modal.hide()
  }

  close() {
    // Popup: hide with its animation; hidden.bs.modal then empties the frame.
    // Inline: nothing to animate, just drop the card.
    if (this.modal) {
      this.modal.hide()
    } else {
      this.element.remove()
    }
  }

  // Inline styles outrank frame_fade_in.scss's class rules, and stay on the
  // frame element until the save's turbo_stream replaces it
  pinFrame() {
    const frame = this.element.closest("turbo-frame")
    if (!frame) return
    frame.style.transition = "none"
    frame.style.transform = "none"
    frame.style.opacity = "1"
  }

  // Swap the modal classes for FormCard's (card / card-header / card-body) so
  // the inline form looks like every other inline form card
  renderInline() {
    this.element.className = ""
    this.element.removeAttribute("tabindex")
    this.element.removeAttribute("aria-hidden")
    this.dialogTarget.className = ""
    this.contentTarget.className = "form_card card shadow mb-4"
    this.headerTarget.className = "card-header py-3 d-flex align-items-center justify-content-between"
    this.titleTarget.className = "m-0 font-weight-bold text-primary"
    this.bodyTarget.className = "card-body"
  }
}
