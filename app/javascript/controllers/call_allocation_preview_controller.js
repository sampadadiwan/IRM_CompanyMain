import { Controller } from "@hotwired/stimulus"

// Live allocation preview on the new capital call form, step 3
// (openspec/changes/capital-call-excluded-investors design ①; worked examples H10, E15–E17, E20, E23).
//
// - Any change to the call's basis, closes, percentages, amount, dates or excluded investors reloads the
//   "allocation_preview" frame (debounced) from GET /capital_calls/allocation_preview — the server works
//   the plan out, so this never re-implements the arithmetic.
// - "Other investors make up any shortfall" shows only when the preview finds a shortfall. Until the user
//   ticks or unticks it, it follows the basis: on for account-entry bases (ICP), off for Percentage of
//   Commitment (E15). Once touched, the user's choice is kept across basis changes (E16).
// - Upload calls hide the whole block (E20): the upload decides who pays.
//
// Fields are listened to with jQuery because Select2 fires jQuery "change" events, not native ones.
const FIELDS = ["call_basis", "fund_closes", "close_percentages", "amount_to_be_called", "call_date", "due_date",
                "excluded_commitment_ids", "cover_shortfall"]

export default class extends Controller {
  static targets = ["frame", "cover", "coverRow", "totalLine"]
  static values = { url: String, touched: Boolean }

  connect() {
    this.form = this.element.closest("form")
    this.onChange = (event) => this.changed(event)
    $(this.form).on("change.allocationPreview input.allocationPreview", "select, input", this.onChange)
    this.onFrameLoad = () => this.frameLoaded()
    this.frameTarget.addEventListener("turbo:frame-load", this.onFrameLoad)
    this.applyBasis()
    this.refresh()
  }

  disconnect() {
    $(this.form).off(".allocationPreview")
    this.frameTarget.removeEventListener("turbo:frame-load", this.onFrameLoad)
    clearTimeout(this.timer)
  }

  changed(event) {
    const name = event.target.name || ""
    if (!FIELDS.some((field) => name.startsWith(`capital_call[${field}]`))) return

    if (event.target === this.coverTarget) {
      this.touchedValue = true
    } else if (name === "capital_call[call_basis]") {
      this.applyBasis()
    }
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.refresh(), 500)
  }

  basis() {
    const select = this.form.querySelector("[name='capital_call[call_basis]']")
    return select ? select.value : ""
  }

  // E15, E16, E20
  applyBasis() {
    const basis = this.basis()
    this.element.classList.toggle("d-none", basis === "Upload")
    if (!this.touchedValue) {
      this.coverTarget.checked = basis !== "Percentage of Commitment" && basis !== "Upload"
    }
  }

  refresh() {
    if (this.basis() === "Upload") return

    const params = new URLSearchParams(new URL(this.urlValue, window.location.origin).search)
    new FormData(this.form).forEach((value, key) => {
      if (FIELDS.some((field) => key.startsWith(`capital_call[${field}]`))) params.append(key, value)
    })
    // An unticked checkbox submits its hidden "false"; a ticked one sends both, and the last one wins
    params.delete("capital_call[cover_shortfall]")
    params.append("capital_call[cover_shortfall]", this.coverTarget.checked ? "true" : "false")

    const url = new URL(this.urlValue, window.location.origin)
    url.search = params.toString()
    this.frameTarget.src = url.toString()
  }

  // The frame says whether there is a shortfall, and carries the line shown beside the checkbox
  frameLoaded() {
    const summary = this.frameTarget.querySelector("[data-shortfall-possible]")
    const possible = summary && summary.dataset.shortfallPossible === "true"
    this.coverRowTarget.classList.toggle("d-none", !possible)
    this.totalLineTarget.textContent = possible ? (summary.dataset.totalLine || "") : ""
  }
}
