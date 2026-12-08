import { Controller } from "@hotwired/stimulus"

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

      // Read rules from all pages within this form type container
      const ruleRows = container.querySelectorAll("tr[data-rule-row]")
      ruleRows.forEach(row => {
        const rule = {
          doc_label:    row.querySelector('[data-field="doc_label"]')?.value?.trim()    || "",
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

      // Update rule counts and sequential numbering on each document page
      container.querySelectorAll("[data-doc-page]").forEach(page => {
        const pageRules = page.querySelectorAll("tr[data-rule-row]")
        const count = pageRules.length
        const countEl = page.querySelector("[data-rule-count]")
        if (countEl) countEl.textContent = `${count} rule${count === 1 ? "" : "s"} configured`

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
   * document page. Pre-selects the page's document in the doc_label dropdown.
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

    // Pre-select the current page's document in the new rule's doc_label dropdown
    const docLabel = currentPage.dataset.docLabel || ""
    if (docLabel) {
      const docSelect = clone.querySelector('[data-field="doc_label"]')
      if (docSelect) docSelect.value = docLabel
    }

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
      emptyRow.innerHTML = `<td colspan="5" class="text-muted text-center py-3">No rules configured for this document. Click "+ Add Rule" above.</td>`
      tbody.appendChild(emptyRow)
    }

    this.syncConfig()
  }

  /**
   * Navigates to the previous document page.
   * Pagination controls are inside [data-doc-page], so traverse up to the container.
   * @param {Event} event
   */
  prevDocument(event) {
    const docPage = event.target.closest("[data-doc-page]")
    const container = docPage?.closest("[data-kyc-doc-extractor-config-target='docsContainer']")
    if (!container) return
    const page = parseInt(container.dataset.currentPage || "0", 10)
    if (page > 0) this._showPage(container, page - 1)
  }

  /**
   * Navigates to the next document page.
   * Pagination controls are inside [data-doc-page], so traverse up to the container.
   * @param {Event} event
   */
  nextDocument(event) {
    const docPage = event.target.closest("[data-doc-page]")
    const container = docPage?.closest("[data-kyc-doc-extractor-config-target='docsContainer']")
    if (!container) return
    const pages = container.querySelectorAll("[data-doc-page]")
    const page = parseInt(container.dataset.currentPage || "0", 10)
    if (page < pages.length - 1) this._showPage(container, page + 1)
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

    // Update pagination controls on the now-visible page
    const visiblePage = pages[page]
    const pagination = visiblePage?.querySelector("[data-doc-pagination]")
    if (pagination) {
      const prevBtn = pagination.querySelector("[data-prev-btn]")
      const nextBtn = pagination.querySelector("[data-next-btn]")
      const indicator = pagination.querySelector("[data-page-indicator]")

      if (prevBtn) prevBtn.disabled = page === 0
      if (nextBtn) nextBtn.disabled = page === total - 1
      if (indicator) indicator.textContent = `Document ${page + 1} of ${total}`
    }
  }
}
