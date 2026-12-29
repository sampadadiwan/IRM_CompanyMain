// IC deck page (add-jarvis-wow card ⑦): moves the review modal to <body> so the theme card's stacking context can't clip it, and
// prints. Print/PDF is the browser's own, one slide a page (print rules in custom/jarvis.scss, D68).
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { modal: String }

  connect() {
    const modal = document.getElementById(this.modalValue)
    if (modal && modal.parentElement !== document.body) document.body.appendChild(modal)
  }

  disconnect() {
    // Turbo caches the page: the moved modal would otherwise be left behind on the next page
    document.getElementById(this.modalValue)?.remove()
  }

  print() {
    window.print()
  }
}
