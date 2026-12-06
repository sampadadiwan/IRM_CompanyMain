import { Controller } from "@hotwired/stimulus"

// Opens the Support Assistant window from anywhere on the page (the breadcrumb "+" menu's entry): the
// window, drawn by the layout (support_agents/_chat_panel with opener: true), listens for this event, as
// it does for the S key (app_palette_controller.js). add-support-assistant business-rules H36.
export default class extends Controller {
  open(event) {
    event?.preventDefault()
    window.dispatchEvent(new CustomEvent("support-assistant:open"))
  }
}
