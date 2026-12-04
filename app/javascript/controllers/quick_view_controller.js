import { Controller } from "@hotwired/stimulus"

// The Quick view sidebar (app/packs/core/quick_capture/views/quick_captures/quick_view.html.erb;
// openspec/changes/quick-capture-notes-tasks-events, design.md card ⑦). Loaded into the layout's
// quick_view turbo frame by the breadcrumb + menu's "Quick view" link.
//
// - slides in on connect; Esc closes it (E18); once closed, empties the frame so the next open loads fresh
// - after a successful Quick add save (a .quick-capture form inside the popup) while it is open,
//   reloads just its body (quick_view_body frame), so the new task / note / event shows up
export default class extends Controller {
  static values = { bodyUrl: String }

  connect() {
    this.onHidden = () => this.clearFrame()
    this.onSubmitEnd = (event) => this.refreshAfterQuickAdd(event)
    // Esc closes it from anywhere - unless a popup is open over it (Esc closes that popup first)
    this.onKeydown = (event) => {
      if (event.key !== "Escape" || document.querySelector(".modal.show")) return
      this.offcanvas?.hide()
    }
    this.element.addEventListener("hidden.bs.offcanvas", this.onHidden)
    document.addEventListener("turbo:submit-end", this.onSubmitEnd)
    document.addEventListener("keydown", this.onKeydown)
    this.offcanvas = bootstrap.Offcanvas.getOrCreateInstance(this.element)
    this.offcanvas.show()
  }

  disconnect() {
    this.element.removeEventListener("hidden.bs.offcanvas", this.onHidden)
    document.removeEventListener("turbo:submit-end", this.onSubmitEnd)
    document.removeEventListener("keydown", this.onKeydown)
    if (this.element.classList.contains("show")) {
      // Replaced or navigated away while open - no hidden event will come, so tidy up by hand
      this.offcanvas?.dispose()
      document.querySelectorAll(".offcanvas-backdrop").forEach((el) => el.remove())
      document.body.style.removeProperty("overflow")
      document.body.style.removeProperty("padding-right")
    } else {
      this.offcanvas?.dispose()
    }
  }

  // H21 — a Quick add form saved: show the new item without closing the sidebar
  refreshAfterQuickAdd(event) {
    if (!event.detail.success || !event.target.closest(".quick-capture")) return
    const body = this.element.querySelector("turbo-frame#quick_view_body")
    if (!body) return
    if (body.getAttribute("src")) body.reload()
    else body.src = this.bodyUrlValue
  }

  clearFrame() {
    const frame = this.element.closest("turbo-frame")
    if (!frame) return
    frame.removeAttribute("src")
    frame.innerHTML = ""
  }
}
