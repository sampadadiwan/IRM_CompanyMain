import { Controller } from "@hotwired/stimulus"

/**
 * Manages the KycDocExtractorAgent configuration UI.
 * Serialises overwrite_mode, validate_documents, and extraction_rules (keyed by
 * form_type_id) into a single hidden JSON field. Supports cross-verification
 * (cross_verify_doc, cross_verify_prompt) and freshness (check_freshness,
 * max_age_months) sub-row toggles per rule.
 */
export default class extends Controller {
  static targets = ["jsonField", "overwriteMode", "validateDocuments", "rulesBody"]

  connect() {
    this.syncConfig()
  }

  /**
   * Serialises the full config from DOM inputs into the hidden json_fields input.
   * Called whenever any input changes.
   */
  syncConfig() {
    const overwriteMode = this.overwriteModeTarget.value
    // Read validate_documents checkbox; guard against missing target on legacy configs
    const validateDocuments = this.hasValidateDocumentsTarget ? this.validateDocumentsTarget.checked : false
    const extractionRules = {}

    this.rulesBodyTargets.forEach(tbody => {
      const formTypeId = tbody.dataset.formTypeId
      const ruleRows = tbody.querySelectorAll("tr[data-rule-row]")
      const rules = []

      ruleRows.forEach(row => {
        const rule = {
          doc_label:    row.querySelector('[data-field="doc_label"]')?.value?.trim()    || "",
          prompt:       row.querySelector('[data-field="prompt"]')?.value?.trim()       || "",
          target_field: row.querySelector('[data-field="target_field"]')?.value?.trim() || ""
        }

        // Skip completely empty rows
        if (!rule.doc_label && !rule.prompt && !rule.target_field) return

        // Cross-verify fields — read from the sibling xv-row
        const xvRow = row.nextElementSibling
        if (xvRow && xvRow.hasAttribute("data-xv-row")) {
          const xvCheckbox = xvRow.querySelector('[data-field="cross_verify_enabled"]')
          if (xvCheckbox?.checked) {
            const xvDoc = xvRow.querySelector('[data-field="cross_verify_doc"]')?.value?.trim() || ""
            const xvPrompt = xvRow.querySelector('[data-field="cross_verify_prompt"]')?.value?.trim() || ""
            if (xvDoc) rule.cross_verify_doc = xvDoc
            if (xvPrompt) rule.cross_verify_prompt = xvPrompt
          }
        }

        // Freshness fields — read from the sibling freshness-row (two rows after rule-row)
        const freshnessRow = xvRow?.nextElementSibling
        if (freshnessRow && freshnessRow.hasAttribute("data-freshness-row")) {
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
   * Adds a new rule row (with its xv-row and freshness-row) from the template.
   * @param {Event} event - click event from the "+ Add Rule" button
   */
  addRule(event) {
    const tbody = event.target.closest("[data-form-type-section]")
                              .querySelector("[data-kyc-doc-extractor-config-target='rulesBody']")
    const templateId = tbody.dataset.templateId
    const template   = document.getElementById(templateId)
    if (!template) return

    const clone = template.content.cloneNode(true)
    tbody.appendChild(clone)
    this.syncConfig()
  }

  /**
   * Removes a rule row and its associated xv-row and freshness-row.
   * @param {Event} event - click event from the remove button
   */
  removeRule(event) {
    const ruleRow = event.target.closest("tr[data-rule-row]")
    if (!ruleRow) return

    // Remove the two sibling sub-rows that follow the main rule row
    const xvRow = ruleRow.nextElementSibling
    if (xvRow?.hasAttribute("data-xv-row")) {
      const freshnessRow = xvRow.nextElementSibling
      if (freshnessRow?.hasAttribute("data-freshness-row")) freshnessRow.remove()
      xvRow.remove()
    }

    ruleRow.remove()
    this.syncConfig()
  }
}
