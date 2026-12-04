/**
 * One request per click (openspec kra-lookup-phase-1, D7, E9). Put data-controller="submit-once" on a <form>:
 * on submit its submit buttons - including ones outside the form that point at it with form="…" - are
 * disabled and the clicked one shows a spinner. The app has no rails-ujs, so data-disable-with does nothing on
 * forms with Turbo off. When the page comes back from the browser's back/forward cache, the buttons are
 * restored, so Back never leaves a dead button (C13).
 */
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    this.onSubmit = this.onSubmit.bind(this)
    this.restore = this.restore.bind(this)
    this.element.addEventListener("submit", this.onSubmit)
    window.addEventListener("pageshow", this.restore)
  }

  disconnect() {
    this.element.removeEventListener("submit", this.onSubmit)
    window.removeEventListener("pageshow", this.restore)
  }

  onSubmit(event) {
    if (event.defaultPrevented) return

    this.saved = this.buttons().map((button) => [button, button.disabled, button.innerHTML])
    // Disable after this tick so the clicked button's name/value is still sent with the form
    setTimeout(() => {
      this.buttons().forEach((button) => { button.disabled = true })
      const clicked = event.submitter
      if (clicked && clicked.tagName === "BUTTON") {
        clicked.insertAdjacentHTML("afterbegin", '<span class="spinner-border spinner-border-sm me-1" role="status" aria-hidden="true"></span>')
      }
    }, 0)
  }

  restore(event) {
    if (!event.persisted || !this.saved) return

    this.saved.forEach(([button, disabled, html]) => {
      button.disabled = disabled
      button.innerHTML = html
    })
    this.saved = null
  }

  buttons() {
    return Array.from(this.element.elements || []).filter((el) => el.type === "submit")
  }
}
