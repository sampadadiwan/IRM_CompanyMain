import { Controller } from "@hotwired/stimulus"

// Events calendar frame (app/packs/misc/events/views/events/_calendar.html.erb):
// - filters: the select / "Only mine" toggle submit at once, the search box after a pause
// - week/day grid: scrolls to the working day (or "now") on load
// - drag an event chip onto another day (month) or hour slot (week/day) to reschedule it:
//   PATCH /events/:id/move, answered by a turbo_stream that redraws this calendar
export default class extends Controller {
  static targets = ["dropZone", "scroller", "grid"]
  static values = { state: Object, moving: String }

  connect() {
    // The frame swaps its content on every navigation / filter / save; tooltips belong to <body>,
    // so ones open on the old content would be left floating over the page. Clear them first.
    this.clearTooltips = () => this.disposeTooltips()
    // The frame is this element's parent (controllers live inside it, see _calendar.html.erb)
    this.frame = this.element.closest("turbo-frame") || this.element
    this.frame.addEventListener("turbo:before-frame-render", this.clearTooltips)
    this.element.addEventListener("turbo:click", this.clearTooltips)
    document.addEventListener("turbo:before-stream-render", this.clearTooltips)
  }

  disconnect() {
    clearTimeout(this.searchTimer)
    this.frame?.removeEventListener("turbo:before-frame-render", this.clearTooltips)
    this.element.removeEventListener("turbo:click", this.clearTooltips)
    document.removeEventListener("turbo:before-stream-render", this.clearTooltips)
    this.disposeTooltips()
  }

  disposeTooltips() {
    this.element.querySelectorAll("[data-bs-toggle='tooltip']").forEach((el) => {
      bootstrap.Tooltip.getInstance(el)?.dispose()
    })
    document.querySelectorAll("body > .tooltip").forEach((el) => el.remove())
  }

  // ── filters ────────────────────────────────────────────────────────────
  filter(event) {
    if (event.target.type === "search") return
    event.target.form.requestSubmit()
  }

  search(event) {
    if (event.target.type !== "search") return
    clearTimeout(this.searchTimer)
    this.searchTimer = setTimeout(() => event.target.form.requestSubmit(), 400)
  }

  // ── week/day grid ──────────────────────────────────────────────────────
  // Runs whenever a week/day grid appears - also after the frame swaps month → week, which does
  // not reconnect this controller (it sits on the frame itself)
  scrollerTargetConnected(scroller) {
    requestAnimationFrame(() => this.scrollToWorkingHours(scroller))
  }

  scrollToWorkingHours(scroller) {
    if (!scroller) return
    const hourHeight = parseFloat(getComputedStyle(scroller).getPropertyValue("--hour-h")) || 48
    const now = new Date()
    const hasToday = scroller.querySelector(".event-grid__now")
    const startHour = hasToday ? Math.max(now.getHours() - 2, 0) : 8
    scroller.scrollTop = startHour * hourHeight
  }

  // ── drag and drop ──────────────────────────────────────────────────────
  dragStart(event) {
    const chip = event.currentTarget
    this.dragged = chip
    event.dataTransfer.effectAllowed = "move"
    event.dataTransfer.setData("text/plain", chip.dataset.eventTitle || "")
    bootstrap.Tooltip.getInstance(chip)?.hide()
    chip.classList.add("is-dragging")
    this.element.classList.add("is-dragging")
  }

  dragEnd() {
    this.dragged?.classList.remove("is-dragging")
    this.element.classList.remove("is-dragging")
    this.dropZoneTargets.forEach((zone) => zone.classList.remove("is-drop-target"))
  }

  dragOver(event) {
    if (!this.dragged) return
    event.preventDefault()
    event.dataTransfer.dropEffect = "move"
    event.currentTarget.classList.add("is-drop-target")
  }

  dragLeave(event) {
    event.currentTarget.classList.remove("is-drop-target")
  }

  async drop(event) {
    if (!this.dragged) return
    event.preventDefault()
    event.stopPropagation()
    const zone = event.currentTarget
    const chip = this.dragged
    this.dragEnd()
    this.dragged = null

    const body = new URLSearchParams()
    body.append("date", zone.dataset.date)
    if (zone.dataset.hour !== undefined) body.append("hour", zone.dataset.hour)
    Object.entries(this.stateValue || {}).forEach(([key, value]) => {
      if (value !== null && value !== undefined) body.append(`calendar[${key}]`, value)
    })

    chip.classList.add("is-saving")
    const response = await fetch(chip.dataset.moveUrl, {
      method: "PATCH",
      headers: {
        "Accept": "text/vnd.turbo-stream.html",
        "Content-Type": "application/x-www-form-urlencoded",
        "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content
      },
      body,
      credentials: "same-origin"
    })
    const html = await response.text()
    if (html.includes("<turbo-stream")) {
      Turbo.renderStreamMessage(html)
    } else {
      chip.classList.remove("is-saving")
    }
  }
}
