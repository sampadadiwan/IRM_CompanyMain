import { Controller } from "@hotwired/stimulus"
import { initSelect2 } from "custom/select2_handler"

// Event form (app/packs/misc/events/views/events/_form_fields.html.erb):
// - "All day" hides the time inputs and duration buttons
// - duration buttons (30 min / 1 hour / 2 hours) set the end from the start
// - moving the start keeps the current duration, so the end follows along
// - (re)initialises Select2 on the attendees picker - also after a failed save re-renders the fields
export default class extends Controller {
  static targets = ["allDay", "clock", "startDate", "endDate", "startClock", "endClock"]

  connect() {
    initSelect2(this.element)
    this.duration = this.currentDuration() ?? 60
  }

  toggleAllDay() {
    const allDay = this.allDayTarget.checked
    this.clockTargets.forEach((el) => el.classList.toggle("d-none", allDay))
  }

  setDuration({ params: { minutes } }) {
    this.duration = Number(minutes)
    this.applyDuration()
  }

  startChanged() {
    this.applyDuration()
  }

  applyDuration() {
    const start = this.startDateTime()
    if (!start) return
    const end = new Date(start.getTime() + this.duration * 60000)
    this.setDate(this.endDateTarget, this.isoDate(end))
    this.endClockTarget.value = `${this.pad(end.getHours())}:${this.pad(end.getMinutes())}`
  }

  currentDuration() {
    const start = this.startDateTime()
    const end = this.dateTime(this.hiddenIso(this.endDateTarget), this.endClockTarget.value)
    if (!start || !end || end <= start) return null
    return Math.round((end - start) / 60000)
  }

  startDateTime() {
    return this.dateTime(this.hiddenIso(this.startDateTarget), this.startClockTarget.value)
  }

  // The date field is a locale-date widget: the ISO value lives in its hidden input
  hiddenIso(field) {
    const group = field.closest("[data-controller~='locale-date']") || field.parentElement
    return group?.querySelector("[data-locale-date-target='hidden']")?.value || ""
  }

  setDate(field, iso) {
    const group = field.closest("[data-controller~='locale-date']") || field.parentElement
    const picker = group?.querySelector("[data-locale-date-target='picker']")
    if (!picker) return
    picker.value = iso
    picker.dispatchEvent(new Event("change", { bubbles: true }))
  }

  dateTime(iso, clock) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(iso)) return null
    const [y, m, d] = iso.split("-").map(Number)
    const [hh, mm] = (clock || "00:00").split(":").map(Number)
    return new Date(y, m - 1, d, hh || 0, mm || 0)
  }

  isoDate(date) {
    return `${date.getFullYear()}-${this.pad(date.getMonth() + 1)}-${this.pad(date.getDate())}`
  }

  pad(n) {
    return String(n).padStart(2, "0")
  }
}
