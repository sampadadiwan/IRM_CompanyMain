import { Controller } from "@hotwired/stimulus"

// Change value and Write off popups (debt-fund-management, card ⑤): redraws the before and after figures a moment after
// typing stops. It asks for the same popup again with the figures typed, and takes only its summary. Nothing is saved.
export default class extends Controller {
  static values = { url: String, summary: String }

  disconnect() {
    clearTimeout(this.timer)
    this.request?.abort()
  }

  changed() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.refresh(), 400)
  }

  async refresh() {
    // A newer request replaces one still running, so an old answer never overwrites a new one
    this.request?.abort()
    this.request = new AbortController()
    const url = new URL(this.urlValue, window.location.origin)
    // Only the amount and the date, by name: the reason is never put in an address
    this.element.querySelectorAll("input[name]").forEach(field => url.searchParams.set(field.name, field.value))
    try {
      const response = await fetch(url, { signal: this.request.signal, headers: { Accept: "text/html", "Turbo-Frame": this.element.closest("turbo-frame")?.id || "" } })
      if (!response.ok) return

      const fresh = new DOMParser().parseFromString(await response.text(), "text/html").getElementById(this.summaryValue)
      if (fresh) document.getElementById(this.summaryValue)?.replaceWith(fresh)
    } catch (error) {
      if (error.name !== "AbortError") throw error
    }
  }
}
