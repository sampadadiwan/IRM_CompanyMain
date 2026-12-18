import { Controller } from "@hotwired/stimulus"

// "Confirmed · M:SS left" in the header (docs/security/passkey_sudo_window.md). Reads the window's end as an epoch (seconds), ticks
// once a second and hides the pill at zero. Display only: the server decides whether the window is open.
export default class extends Controller {
  static targets = ["label"]
  static values = { until: Number }

  connect() {
    // The topbar is fragment-cached for days, so the pill is rendered outside it and moves into the header's empty slot.
    // Moving reconnects this controller; the second connect runs the countdown. No slot (an older cached topbar, another
    // layout): it stays where it is, fixed at the top right by passkey_sudo.scss.
    const slot = document.getElementById("topbar_passkey_sudo_slot")
    if (slot && this.element.parentElement !== slot) {
      slot.appendChild(this.element)
      return
    }
    this.tick()
    this.timer = setInterval(() => this.tick(), 1000)
  }

  disconnect() {
    clearInterval(this.timer)
  }

  tick() {
    const left = Math.max(0, this.untilValue - Math.floor(Date.now() / 1000))
    if (left === 0) {
      clearInterval(this.timer)
      this.element.hidden = true
      return
    }
    this.labelTarget.textContent = `${Math.floor(left / 60)}:${String(left % 60).padStart(2, "0")} left`
  }
}
