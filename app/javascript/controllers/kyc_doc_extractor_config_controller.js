import { Controller } from "@hotwired/stimulus"
import { emptyStateHtml } from "custom/empty_state"

/**
 * Manages the KycDocExtractorAgent configuration UI with per-document pagination.
 * Keeps the original per-rule row design (Document | Prompt | Target | [×]) with
 * Cross-Verify and Doc Age Limit sub-rows. Adds Previous/Next pagination so each
 * document's rules are shown one page at a time.
 * Serialises overwrite_mode, validate_documents, and extraction_rules (keyed by
 * form_type_id) into a single hidden JSON field.
 */
export default class extends Controller {
  static targets = ["jsonField", "overwriteMode", "validateDocuments", "docsContainer"]

  connect() {
    this.syncConfig()
    this.docsContainerTargets.forEach(container => this._showPage(container, 0))
  }

  /**
   * Serialises the full config from DOM inputs into the hidden json_fields input.
   * Reads rule rows from ALL document pages (not just visible) across all form types.
   */
  syncConfig() {
    const overwriteMode = this.overwriteModeTarget.value
    const validateDocuments = this.hasValidateDocumentsTarget ? this.validateDocumentsTarget.checked : false
    const extractionRules = {}

    this.docsContainerTargets.forEach(container => {
      const formTypeId = container.dataset.formTypeId
      const rules = []

      // Read rules from all pages within this form type container.
      // doc_label is implicit from the page card — no per-row dropdown needed.
      const ruleRows = container.querySelectorAll("tr[data-rule-row]")
      ruleRows.forEach(row => {
        const docPage = row.closest("[data-doc-page]")
        const rule = {
          doc_label:    docPage?.dataset.docLabel?.trim()                               || "",
          prompt:       row.querySelector('[data-field="prompt"]')?.value?.trim()       || "",
          target_field: row.querySelector('[data-field="target_field"]')?.value?.trim() || ""
        }

        if (!rule.doc_label && !rule.prompt && !rule.target_field) return

        // Cross-verify fields from the sibling xv-row
        const xvRow = row.nextElementSibling
        if (xvRow?.hasAttribute("data-xv-row")) {
          const xvCheckbox = xvRow.querySelector('[data-field="cross_verify_enabled"]')
          if (xvCheckbox?.checked) {
            const xvDoc = xvRow.querySelector('[data-field="cross_verify_doc"]')?.value?.trim() || ""
            const xvPrompt = xvRow.querySelector('[data-field="cross_verify_prompt"]')?.value?.trim() || ""
            if (xvDoc) rule.cross_verify_doc = xvDoc
            if (xvPrompt) rule.cross_verify_prompt = xvPrompt
          }
        }

        // Freshness fields from the sibling freshness-row
        const freshnessRow = xvRow?.nextElementSibling
        if (freshnessRow?.hasAttribute("data-freshness-row")) {
          const freshCheckbox = freshnessRow.querySelector('[data-field="check_freshness"]')
          if (freshCheckbox?.checked) {
            rule.check_freshness = true
            const maxAge = parseInt(freshnessRow.querySelector('[data-field="max_age_months"]')?.value, 10)
            if (maxAge >= 1) rule.max_age_months = maxAge
          }
        }

        rules.push(rule)
      })

      if (rules.length > 0) extractionRules[formTypeId] = rules

      // Update rule counts and sequential numbering on each document page + sidebar badges
      container.querySelectorAll("[data-doc-page]").forEach((page, pageIdx) => {
        const pageRules = page.querySelectorAll("tr[data-rule-row]")
        const count = pageRules.length
        const countEl = page.querySelector("[data-rule-count]")
        if (countEl) countEl.textContent = `${count} rule${count === 1 ? "" : "s"} configured`

        const badge = container.querySelector(`[data-list-rule-count="${pageIdx}"]`)
        if (badge) badge.textContent = count

        pageRules.forEach((row, idx) => {
          const numEl = row.querySelector("[data-rule-number]")
          if (numEl) numEl.textContent = `${idx + 1}.`
        })
      })
    })

    const existing = JSON.parse(this.jsonFieldTarget.value || "{}")
    this.jsonFieldTarget.value = JSON.stringify({
      ...existing,
      overwrite_mode: overwriteMode,
      validate_documents: validateDocuments,
      extraction_rules: extractionRules
    })
  }

  /**
   * Toggles cross-verify sub-row input visibility when the checkbox changes.
   * @param {Event} event - change event from the cross_verify_enabled checkbox
   */
  toggleCrossVerify(event) {
    const xvRow = event.target.closest("tr[data-xv-row]")
    if (!xvRow) return

    const checked = event.target.checked
    const xvInput = xvRow.querySelector("[data-xv-input]")
    const xvPromptWrap = xvRow.querySelector("[data-xv-prompt-wrap]")

    if (xvInput) xvInput.style.display = checked ? "" : "none"
    if (xvPromptWrap) xvPromptWrap.style.display = checked ? "" : "none"
  }

  /**
   * Toggles freshness sub-row input visibility when the checkbox changes.
   * @param {Event} event - change event from the check_freshness checkbox
   */
  toggleFreshness(event) {
    const freshnessRow = event.target.closest("tr[data-freshness-row]")
    if (!freshnessRow) return

    const checked = event.target.checked
    const freshnessInput = freshnessRow.querySelector("[data-freshness-input]")
    if (freshnessInput) freshnessInput.style.display = checked ? "" : "none"
  }

  /**
   * Adds a new rule (with xv-row and freshness-row) to the currently visible
   * document page. The doc_label is implicit from the page's data attribute.
   * @param {Event} event - click event from the "+ Add Rule" button
   */
  addRule(event) {
    const container = event.target.closest("[data-form-type-section]")
                                  .querySelector("[data-kyc-doc-extractor-config-target='docsContainer']")
    if (!container) return

    const templateId = container.dataset.templateId
    const template = document.getElementById(templateId)
    if (!template) return

    // Find the currently visible page
    const currentPageIdx = parseInt(container.dataset.currentPage || "0", 10)
    const pages = container.querySelectorAll("[data-doc-page]")
    const currentPage = pages[currentPageIdx]
    if (!currentPage) return

    const tbody = currentPage.querySelector("[data-rules-body]")
    if (!tbody) return

    // Remove empty-state row if present
    const emptyRow = tbody.querySelector("[data-empty-row]")
    if (emptyRow) emptyRow.remove()

    const clone = template.content.cloneNode(true)
    tbody.appendChild(clone)
    this.syncConfig()
  }

  /**
   * Removes a rule row and its associated xv-row and freshness-row.
   * Re-inserts empty state if the page has no rules left.
   * @param {Event} event - click event from the remove button
   */
  removeRule(event) {
    const ruleRow = event.target.closest("tr[data-rule-row]")
    if (!ruleRow) return

    const tbody = ruleRow.closest("[data-rules-body]")

    // Remove the two sibling sub-rows that follow the main rule row
    const xvRow = ruleRow.nextElementSibling
    if (xvRow?.hasAttribute("data-xv-row")) {
      const freshnessRow = xvRow.nextElementSibling
      if (freshnessRow?.hasAttribute("data-freshness-row")) freshnessRow.remove()
      xvRow.remove()
    }

    ruleRow.remove()

    // Re-insert empty state if no rules remain on this page
    if (tbody && tbody.querySelectorAll("tr[data-rule-row]").length === 0) {
      const emptyRow = document.createElement("tr")
      emptyRow.setAttribute("data-empty-row", "")
      // Same block as the server-rendered row in _kyc_doc_extractor_config.html.erb
      emptyRow.innerHTML = `<td colspan="4">${emptyStateHtml("No rules configured for this document.", { hint: 'Click "+ Add Rule" above.', icon: "list-check" })}</td>`
      tbody.appendChild(emptyRow)
    }

    this.syncConfig()
  }

  /**
   * Shows the document page corresponding to the clicked sidebar item.
   * @param {Event} event - click event from a [data-doc-list-item] element
   */
  showDocument(event) {
    event.preventDefault()
    const item = event.target.closest("[data-doc-list-item]")
    if (!item) return
    const pageIndex = parseInt(item.dataset.pageIndex, 10)
    const container = item.closest("[data-kyc-doc-extractor-config-target='docsContainer']")
    if (!container) return
    this._showPage(container, pageIndex)
  }

  /**
   * Shows only the document page at the given index, hides others.
   * Updates pagination controls on the visible page (prev/next buttons, indicator).
   * @param {HTMLElement} container - the docsContainer element
   * @param {number} pageIndex - zero-based page index to show
   * @private
   */
  _showPage(container, pageIndex) {
    const pages = container.querySelectorAll("[data-doc-page]")
    const total = pages.length

    if (total === 0) {
      container.dataset.currentPage = "0"
      return
    }

    const page = Math.max(0, Math.min(pageIndex, total - 1))
    container.dataset.currentPage = page.toString()

    pages.forEach((p, i) => {
      p.style.display = i === page ? "" : "none"
    })

    // Highlight the active document in the sidebar list
    const listItems = container.querySelectorAll("[data-doc-list-item]")
    listItems.forEach((item, i) => {
      if (i === page) {
        item.classList.add("bg-light", "fw-semibold")
      } else {
        item.classList.remove("bg-light", "fw-semibold")
      }
    })
  }
}
