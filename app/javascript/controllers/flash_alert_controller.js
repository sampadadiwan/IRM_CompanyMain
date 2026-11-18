import { Controller } from "@hotwired/stimulus"

// On a success page alert (layouts/_alerts.html.erb): fades it out after `delay` ms. Errors,
// warnings and job-started notices are not given this controller - they stay until dismissed.
// Hovering pauses the countdown so a reader isn't cut off mid-sentence.
export default class extends Controller {
  static values = { delay: { type: Number, default: 8000 } }

  connect() {
    if (this.delayValue <= 0) return
    this.start()
    this.element.addEventListener("mouseenter", this.stop)
    this.element.addEventListener("mouseleave", this.start)
  }

  disconnect() {
    this.stop()
    this.element.removeEventListener("mouseenter", this.stop)
    this.element.removeEventListener("mouseleave", this.start)
  }

  start = () => {
    this.stop()
    this.timer = setTimeout(() => this.dismiss(), this.delayValue)
  }

  stop = () => {
    clearTimeout(this.timer)
  }

  dismiss() {
    const bsAlert = window.bootstrap?.Alert?.getOrCreateInstance(this.element)
    if (bsAlert) bsAlert.close()
    else this.element.remove()
  }
}
