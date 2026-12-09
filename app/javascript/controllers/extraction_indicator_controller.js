import { Controller } from "@hotwired/stimulus"

/**
 * Toggles a tooltip popover on extraction-result badges.
 * Shows source documents, extracted values, validation notes,
 * and freshness info when the badge is clicked. Uses textContent
 * (not innerHTML) for all LLM-sourced values to prevent XSS.
 */
export default class extends Controller {
  static values = { details: Object }

  connect() {
    this._tooltip = null
    this._boundDismiss = this.dismiss.bind(this)
  }

  disconnect() {
    this._removeTooltip()
    document.removeEventListener("click", this._boundDismiss)
  }

  /**
   * Toggles the tooltip popover visibility on badge click.
   * @param {Event} event - click event from the badge
   */
  toggleTooltip(event) {
    event.stopPropagation()

    if (this._tooltip) {
      this._removeTooltip()
      return
    }

    this._showTooltip()
  }

  /**
   * Dismisses the tooltip when clicking outside.
   * @param {Event} event - click event on the document
   */
  dismiss(event) {
    if (this._tooltip && !this._tooltip.contains(event.target) && !this.element.contains(event.target)) {
      this._removeTooltip()
    }
  }

  /** @private */
  _showTooltip() {
    const d = this.detailsValue
    const tip = document.createElement("div")
    tip.className = "card shadow-sm border position-absolute"
    tip.style.cssText = "z-index:1050; width:320px; max-width:90vw; font-size:0.8rem; overflow-wrap:break-word;"

    const body = document.createElement("div")
    body.className = "card-body p-2"

    const lines = []
    lines.push(this._line("Source", d.primary_doc))
    lines.push(this._line("Value", d.primary_value))

    // Document validation info (shown when validate_documents was enabled)
    if (d.document_valid === false) {
      lines.push(this._line("Document Valid", "⛔ Invalid"))
      if (d.validation_note) lines.push(this._line("Reason", d.validation_note))
    } else if (d.document_valid === true) {
      lines.push(this._line("Document Valid", "✅ Valid"))
    }

    if (d.cross_verify_doc) {
      lines.push(this._line("Cross-verify doc", d.cross_verify_doc))
      lines.push(this._line("Cross-verify value", d.cross_verify_value || "—"))
      lines.push(this._line("Status", d.status === "mismatch" ? "⛔ Mismatch" : "✅ Verified"))
    }

    if (d.freshness_status) {
      const freshLabel = d.freshness_status === "stale" ? "⚠️ Stale" : d.freshness_status === "fresh" ? "✅ Fresh" : "❓ Unknown"
      lines.push(this._line("Freshness", freshLabel))
      if (d.document_age_months != null) {
        lines.push(this._line("Age", `${d.document_age_months} months (max ${d.max_age_months})`))
      }
      if (d.freshness_note) {
        lines.push(this._line("Note", d.freshness_note))
      }
    }

    if (d.extracted_at) {
      lines.push(this._line("Extracted", new Date(d.extracted_at).toLocaleString()))
    }

    lines.forEach(el => body.appendChild(el))
    tip.appendChild(body)

    this.element.style.position = "relative"
    tip.style.top = "100%"
    tip.style.left = "0"
    this.element.appendChild(tip)

    // Reposition if the tooltip overflows the viewport on the right
    requestAnimationFrame(() => {
      const rect = tip.getBoundingClientRect()
      if (rect.right > window.innerWidth - 8) {
        tip.style.left = "auto"
        tip.style.right = "0"
      }
    })

    this._tooltip = tip
    document.addEventListener("click", this._boundDismiss)
  }

  /**
   * Creates a single label-value line for the tooltip.
   * Uses textContent to prevent XSS from LLM-sourced values.
   * @private
   */
  _line(label, value) {
    const text = value || "—"
    const isLong = text.length > 40

    const row = document.createElement("div")
    row.className = isLong ? "mb-1" : "d-flex justify-content-between mb-1"

    const lbl = document.createElement("span")
    lbl.className = "text-muted"
    lbl.textContent = label

    const val = document.createElement("span")
    val.className = isLong ? "fw-semibold d-block mt-1" : "fw-semibold text-end"
    val.style.maxWidth = isLong ? "100%" : "160px"
    val.style.wordBreak = "break-word"
    val.textContent = text

    row.appendChild(lbl)
    row.appendChild(val)
    return row
  }

  /** @private */
  _removeTooltip() {
    if (this._tooltip) {
      this._tooltip.remove()
      this._tooltip = null
    }
    document.removeEventListener("click", this._boundDismiss)
  }
}
