import { Controller } from "@hotwired/stimulus"

// Restructure popup (debt-fund-management, H-C to H-E): draws the payments listed, the value offers and the before and after
// figures again a moment after anything changes. It asks for the same popup with what is typed, and takes only those parts,
// so nothing being typed is lost. Nothing is saved.
export default class extends Controller {
  static values = { url: String, parts: Array }
  static targets = ["worth"]

  disconnect() {
    clearTimeout(this.timer)
    this.request?.abort()
  }

  changed() {
    clearTimeout(this.timer)
    // An answer to older figures must not undo a tick made since
    this.request?.abort()
    this.timer = setTimeout(() => this.refresh(), 400)
  }

  // "Same rate as today" and "Keep today's value"
  use(event) {
    this.worthTarget.value = event.params.amount
    this.worthTarget.dispatchEvent(new Event("input", { bubbles: true }))
  }

  async refresh() {
    this.request = new AbortController()
    try {
      const response = await fetch(this.address(), { signal: this.request.signal, headers: { Accept: "text/html", "Turbo-Frame": this.element.closest("turbo-frame")?.id || "" } })
      if (!response.ok) return

      const fresh = new DOMParser().parseFromString(await response.text(), "text/html")
      this.partsValue.forEach(id => this.replace(document.getElementById(id), fresh.getElementById(id)))
    } catch (error) {
      if (error.name !== "AbortError") throw error
    }
  }

  // The reason is outside this element, so it is never put in an address
  address() {
    const url = new URL(this.urlValue, window.location.origin)
    this.element.querySelectorAll("input[name], select[name]").forEach(field => {
      if (field.type === "checkbox" && !field.checked) return

      // Several payments share one name
      field.name.endsWith("[]") ? url.searchParams.append(field.name, field.value) : url.searchParams.set(field.name, field.value)
    })
    return url
  }

  replace(old, fresh) {
    if (!old || !fresh || old.isEqualNode(fresh)) return

    const focused = old.contains(document.activeElement) ? document.activeElement.id : null
    old.replaceWith(fresh)
    if (focused) document.getElementById(focused)?.focus()
  }
}
