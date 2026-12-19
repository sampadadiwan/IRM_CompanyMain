import { Controller } from "@hotwired/stimulus"

// An admin form split into tabs (admin/entities/_form): makes sure a field that stops the save is never
// left in a closed tab. Sits on the form next to the shared `tabs` controller, which does the tab bar itself.
export default class extends Controller {
  static values = { errorPane: String }

  connect() {
    // The server refused the save. Its page already opens on the tab with the error, but the URL can still name
    // the tab the user saved from (?tab=), which the `tabs` controller, listed first, has just switched to
    if (this.errorPaneValue) this.show(this.errorPaneValue)
  }

  // The browser itself refused the save (e.g. a number below its minimum). It can't focus a field in a closed
  // tab, so the Save button would seem to do nothing. Open that field's tab; the browser then shows its message.
  // "invalid" fires for every bad field in page order, all in one go: follow only the first.
  reveal(event) {
    if (this.revealing) return
    this.revealing = true
    setTimeout(() => { this.revealing = false })

    const pane = event.target.closest(".tab-pane")
    if (pane) this.show(pane.id)
  }

  show(paneId) {
    const link = this.element.querySelector(`a[data-bs-toggle="pill"][href="#${paneId}"]`)
    if (link) window.bootstrap.Tab.getOrCreateInstance(link).show()
  }
}
