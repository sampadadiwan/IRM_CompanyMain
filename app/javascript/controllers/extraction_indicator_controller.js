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
    tip.style.cssText = "z-index:1050; width:360px; max-width:90vw; font-size:0.6rem; overflow:hidden;"

    const body = document.createElement("div")
    body.className = "card-body p-1"

    const table = document.createElement("table")
    table.className = "table table-sm table-borderless mb-0"
    table.style.cssText = "font-size:0.6rem; width:100%; line-height:1.2;"

    const tbody = document.createElement("tbody")

    // Show source based on value_source: "document" = agent extracted, "form" = manually entered
    const sourceLabel = d.value_source === "document" ? `Extracted from ${d.primary_doc}` : "Entered manually"
    this._row(tbody, "Source", sourceLabel)
    this._row(tbody, "Value", d.primary_value)

    if (d.document_valid === false) {
      this._row(tbody, "Valid", "⛔ Invalid")
      if (d.validation_note) this._row(tbody, "Reason", d.validation_note)
    } else if (d.document_valid === true) {
      this._row(tbody, "Valid", "✅ Valid")
    }

    if (d.cross_verifications && d.cross_verifications.length > 0) {
      // Multi-document cross-verification: show each XV result separately
      d.cross_verifications.forEach((xv) => {
        const xvStatus = xv.status === "mismatch" ? "⛔ Mismatch" : xv.status === "partial_match" ? "⚠️ Partial Match" : xv.status === "verified" ? "✅ Verified" : "—"
        this._row(tbody, `XV: ${xv.doc}`, `${xv.value || "—"} (${xvStatus})`)
        if (xv.reason) this._row(tbody, "Reason", xv.reason)
      })
    } else if (d.cross_verify_doc) {
      this._row(tbody, "XV Doc", d.cross_verify_doc)
      this._row(tbody, "XV Value", d.cross_verify_value || "—")
      const xvStatus = d.status === "mismatch" ? "⛔ Mismatch" : d.status === "partial_match" ? "⚠️ Partial Match" : "✅ Verified"
      this._row(tbody, "Status", xvStatus)
      if (d.match_reason) this._row(tbody, "Reason", d.match_reason)
    }

    if (d.freshness_status) {
      const freshLabel = d.freshness_status === "stale" ? "⚠️ Stale" : d.freshness_status === "fresh" ? "✅ Fresh" : "❓ Unknown"
      this._row(tbody, "Freshness", freshLabel)
      if (d.document_age_months != null) {
        this._row(tbody, "Age", `${d.document_age_months} months (max ${d.max_age_months})`)
      }
      if (d.freshness_note) this._row(tbody, "Note", d.freshness_note)
    }

    if (d.extracted_at) {
      this._row(tbody, "Extracted", new Date(d.extracted_at).toLocaleString())
    }

    table.appendChild(tbody)
    body.appendChild(table)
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
   * Appends a label–value table row to the given tbody.
   * Uses textContent to prevent XSS from LLM-sourced values.
   * @private
   */
  _row(tbody, label, value) {
    const tr = document.createElement("tr")

    const td1 = document.createElement("td")
    td1.className = "text-muted"
    td1.style.cssText = "white-space:nowrap; vertical-align:top; padding:2px 4px;"
    td1.textContent = label

    const td2 = document.createElement("td")
    td2.style.cssText = "white-space:normal; word-wrap:break-word; padding:2px 4px; max-width:260px;"
    td2.textContent = value || "—"

    tr.appendChild(td1)
    tr.appendChild(td2)
    tbody.appendChild(tr)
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
