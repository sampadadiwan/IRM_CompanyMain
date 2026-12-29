import { Controller } from "@hotwired/stimulus"
import { refreshOpenLists } from "custom/refresh_open_lists"

// Popup shell for events (app/packs/misc/events/views/events/_modal.html.erb), loaded into the
// "event_modal" turbo frame by any link with data-turbo-frame="event_modal".
//
// - shows itself on connect
// - closes after a successful form submit inside it (the server answers with a turbo_stream that
//   redraws the calendar and shows the flash; a failed save re-renders the fields, popup stays)
// - after a successful save of a form marked data-refresh-lists="task|note|event|document", redraws the
//   lists of that kind already on the page (custom/refresh_open_lists.js)
// - once hidden, empties the frame and drops its src, so clicking the same link again reloads it
// - swaps the details pane for an "Immediate Actions" confirmation and back (delete an event,
//   reset the calendar feed link)
// - when another popup replaces this one inside the frame (e.g. Edit from the details popup),
//   tears down the old Bootstrap modal and its backdrop so they don't pile up
export default class extends Controller {
  static targets = ["details", "confirm"]

  connect() {
    // A tooltip shown on the link that opened this popup would otherwise float above it
    document.querySelectorAll(".tooltip").forEach((el) => el.remove())
    this.onHidden = () => this.clearFrame()
    this.element.addEventListener("hidden.bs.modal", this.onHidden)
    this.modal = bootstrap.Modal.getOrCreateInstance(this.element)
    this.modal.show()
  }

  disconnect() {
    this.element.removeEventListener("hidden.bs.modal", this.onHidden)
    if (this.element.classList.contains("show")) {
      // Replaced while open - no hidden event will come, so clean up by hand
      this.modal?.dispose()
      document.querySelectorAll(".modal-backdrop").forEach((el) => el.remove())
      document.body.classList.remove("modal-open")
      document.body.style.removeProperty("overflow")
      document.body.style.removeProperty("padding-right")
    } else {
      this.modal?.dispose()
    }
  }

  // A form marked data-event-modal-keep-open (e.g. "Reset link") re-renders inside the popup
  submitEnd(event) {
    if (event.target.dataset.eventModalKeepOpen) return
    if (!event.detail.success) return

    // A task / note / event was added: redraw the lists of that kind open on the page (the /tasks
    // list, a fund's Calendar tab...), not just the Quick view sidebar (quick_view_controller)
    const kind = event.target.dataset.refreshLists
    if (kind) refreshOpenLists(kind)
    this.modal.hide()
  }

  confirmDelete() {
    this.detailsTarget.classList.add("d-none")
    this.confirmTarget.classList.remove("d-none")
  }

  cancelDelete() {
    this.confirmTarget.classList.add("d-none")
    this.detailsTarget.classList.remove("d-none")
  }

  clearFrame() {
    const frame = this.element.closest("turbo-frame")
    if (!frame) return
    frame.removeAttribute("src")
    frame.innerHTML = ""
  }
}
