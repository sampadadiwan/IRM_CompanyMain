import { Controller } from "@hotwired/stimulus"

// Puts the Support Assistant window on the page from the layout's <template> (layouts/modernize;
// add-support-assistant business-rules E51). The window is data-turbo-temporary, so Turbo leaves it out
// of its cached copy of the page; the template stays in. Each time the page is shown, a fresh page or a
// cached one after Back or Forward, this controller connects and draws the window from the template, so
// S and the breadcrumb "+" menu always have a window to open.
export default class extends Controller {
  static targets = ["window"]

  connect() {
    // Already drawn (the controller reconnected without the page changing): one window only
    if (this.element.querySelector("[data-support-assistant-window]")) return

    this.element.append(this.windowTarget.content.cloneNode(true))
  }
}
