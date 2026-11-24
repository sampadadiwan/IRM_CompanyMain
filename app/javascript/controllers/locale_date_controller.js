import { Controller } from "@hotwired/stimulus"
import { parseLocaleDate } from "custom/locale_date_format"

// Keeps a locale-formatted display input, a hidden ISO submission input, and a
// transparent native <input type="date"> in sync.
// The display input is a plain text field the user types into; the calendar icon
// is the only thing that opens the native picker (clicking the text field must not,
// or the popup steals focus and the field becomes effectively calendar-only).
export default class extends Controller {
  static targets = ["display", "picker", "hidden"]
  static values  = { format: String }

  // Opens the native browser date picker programmatically
  openPicker() {
    try {
      this.pickerTarget.showPicker()
    } catch (_e) {
      // showPicker() requires a user gesture — should always be satisfied here
    }
  }

  // Called when the user selects a date from the native calendar
  pickerChanged() {
    const iso = this.pickerTarget.value  // "YYYY-MM-DD"
    if (!iso) return

    this.commit(iso)
    this.displayTarget.value = this.formatIso(iso)
    this.displayTarget.classList.remove("is-invalid")
  }

  // Called when the user types directly into the display input (or a test fills it in).
  // Accepts both locale-formatted strings and ISO "YYYY-MM-DD" so Capybara fill_in works.
  inputChanged(event) {
    this.autoSeparate(event)
    // A half-typed date is not a value yet, and neither is an unparseable one. Either
    // way the previously committed date has to be cleared: leaving it behind would
    // submit a date the user can no longer see (a filter silently applying a stale bound).
    const iso = this.parseToIso(this.displayTarget.value)
    this.commit(iso || "")
    // Validity is only signalled on blur — flagging mid-keystroke would mark every
    // partially-typed date red.
    if (iso) this.displayTarget.classList.remove("is-invalid")
  }

  // Types the separator for the user: once a day or month part has its two digits, the
  // locale's separator is added ("25" -> "25/", "2511" -> "25/11/"). Typing it by hand
  // still works — "1/12/2026" is left as typed, and a "/" typed straight after one we
  // added is not doubled. Typing a different separator ("-" or ".") takes our "/"s back
  // out, so "2026-11-24" (ISO, what Capybara types) and "1.2.2026" reach the parser
  // as the user typed them. Only plain typing at the end of the field is touched — paste,
  // delete and edits in the middle are left alone.
  autoSeparate(event) {
    if (!event || event.inputType !== "insertText" || !event.data) return
    const el = this.displayTarget
    if (el.selectionStart !== el.value.length) return

    const { sep, widths } = this.dateLayout()
    if (!sep) return
    const typed = event.data

    if (!/^\d$/.test(typed)) {
      if (typed === sep) {
        // A "/" typed right after one we added
        if (el.value.endsWith(sep + sep)) el.value = el.value.slice(0, -1)
      } else if (this.autoSeparated) {
        // Another style of date: drop the separators we added and keep what was typed
        el.value = el.value.slice(0, -typed.length).split(sep).join("") + typed
      }
      this.autoSeparated = false
      return
    }

    const parts = el.value.split(sep)
    if (parts.length > 3 || parts.some((p) => !/^\d*$/.test(p))) return
    const i = parts.length - 1
    if (i >= 2) return // the year is last; nothing to add after it

    const last = parts[i]
    const head = parts.slice(0, i).map((p) => p + sep).join("")
    if (last.length === widths[i]) {
      el.value = head + last + sep
      this.autoSeparated = true
    } else if (last.length > widths[i]) {
      // A digit typed after the separator was deleted: split it back out
      el.value = head + last.slice(0, widths[i]) + sep + last.slice(widths[i])
      this.autoSeparated = true
    }
  }

  // The locale pattern's separator and the digit width of each part in order,
  // e.g. "%d/%m/%Y" -> { sep: "/", widths: [2, 2, 4] }.
  dateLayout() {
    const tokens = this.formatValue.match(/%[dmY]/g) || []
    const seps = this.formatValue.split(/%[dmY]/).filter((s) => s)
    if (tokens.length !== 3 || seps.length !== 2 || seps[0] !== seps[1] || seps[0].length !== 1) return {}
    return { sep: seps[0], widths: tokens.map((t) => (t === "%Y" ? 4 : 2)) }
  }

  // On blur, rewrite a recognised date into the canonical locale format (so "1.2.2026"
  // becomes "01/02/2026") and flag anything left unparseable.
  inputBlurred() {
    const raw = this.displayTarget.value.trim()
    if (!raw) {
      this.displayTarget.classList.remove("is-invalid")
      return
    }
    const iso = this.parseToIso(raw)
    if (iso) {
      this.displayTarget.value = this.formatIso(iso)
      this.displayTarget.classList.remove("is-invalid")
    } else {
      this.displayTarget.classList.add("is-invalid")
    }
  }

  // Writes the committed ISO value to both the submitted hidden input and the native
  // picker, so reopening the calendar shows what the text field currently says.
  // Fires `change` on the hidden input because that is the element filter forms bind
  // their auto-refresh to — without it, a typed date never triggers the refresh that
  // an icon-picked one does.
  commit(iso) {
    if (this.hasPickerTarget) this.pickerTarget.value = iso
    if (!this.hasHiddenTarget) return
    if (this.hiddenTarget.value === iso) return
    this.hiddenTarget.value = iso
    this.hiddenTarget.dispatchEvent(new Event("change", { bubbles: true }))
  }

  parseToIso(raw) {
    return parseLocaleDate(raw, this.formatValue)
  }

  // Renders ISO "YYYY-MM-DD" in the locale's strftime format.
  formatIso(iso) {
    const [year, month, day] = iso.split("-")
    return this.formatValue
      .replace("%d", day.padStart(2, "0"))
      .replace("%m", month.padStart(2, "0"))
      .replace("%Y", year)
  }
}
