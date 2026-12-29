/**
 * Tracks rejected KPIs in sessionStorage during an FM review session and
 * provides a summary panel for sending a rejection notification to the portco.
 *
 * The app's confirm modal (#confirmModal / confirm_controller.js) intercepts
 * reject button clicks, copies the original form into its own #confirm_submit
 * form, and submits that instead. So we listen for the confirm modal's form
 * submit and read KPI data from the original reject button that triggered it.
 *
 * @see openspec/changes/kpi-rejection-notification/design.md boxes ①②③
 */
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["badge", "badgeCount", "panel", "list", "reasonInput", "notifyBtn", "panelCount"]
  static values = {
    portfolioCompanyId: String,
    notifyUrl: String
  }

  connect() {
    this.updateBadge()
    this.confirmSubmitHandler = this.handleConfirmSubmit.bind(this)
    const confirmForm = document.getElementById('confirm_submit')
    if (confirmForm) {
      confirmForm.addEventListener('submit', this.confirmSubmitHandler)
    }
  }

  disconnect() {
    const confirmForm = document.getElementById('confirm_submit')
    if (confirmForm) {
      confirmForm.removeEventListener('submit', this.confirmSubmitHandler)
    }
  }

  /**
   * Fires when the global confirm modal's form submits (user clicked "Proceed").
   * Checks if the action URL is a KPI reject path and captures the KPI data
   * from the original reject button's data attributes.
   */
  handleConfirmSubmit() {
    const confirmForm = document.getElementById('confirm_submit')
    if (!confirmForm) return

    const action = confirmForm.getAttribute('action') || ''
    if (!action.includes('/reject')) return

    // The confirm controller stores the original form that triggered the popup.
    // Find the reject button inside it — it has the data-rejection-* attributes.
    // The confirm controller's Stimulus instance has this.deleteForm, but we can't
    // access it from here. Instead, find all reject forms on the page and match
    // by action URL.
    const originalForms = this.element.querySelectorAll('form.rejectButton')
    for (const form of originalForms) {
      if (form.action === confirmForm.action || form.getAttribute('action') === action) {
        const btn = form.querySelector('button[data-rejection-name]')
        if (btn) {
          const list = this.rejectedKpis
          list.push({
            name: btn.dataset.rejectionName,
            period: btn.dataset.rejectionPeriod || '',
            value: btn.dataset.rejectionValue || ''
          })
          this.rejectedKpis = list
          // Turbo Stream removes the cell without a full reload, so refresh the badge now
          this.updateBadge()
        }
        return
      }
    }
  }

  /** Opens the summary modal and populates it from sessionStorage. */
  openPanel() {
    const list = this.rejectedKpis
    if (!this.hasListTarget) return

    this.listTarget.innerHTML = ''
    list.forEach((kpi) => {
      const li = document.createElement('li')
      li.className = 'list-group-item'
      li.innerHTML = `<strong>${this.escapeHtml(kpi.name)}</strong> — ${this.escapeHtml(kpi.period)} — ${this.escapeHtml(kpi.value)}`
      this.listTarget.appendChild(li)
    })

    if (this.hasPanelCountTarget) {
      this.panelCountTarget.textContent = list.length
    }

    if (this.hasPanelTarget) {
      const modal = new bootstrap.Modal(this.panelTarget)
      modal.show()
    }
  }

  /** POST the rejection list + reason to the notify_rejection endpoint. */
  async notify() {
    const reason = this.hasReasonInputTarget ? this.reasonInputTarget.value.trim() : ''
    if (!reason) {
      if (this.hasReasonInputTarget) this.reasonInputTarget.classList.add('is-invalid')
      return
    }

    const list = this.rejectedKpis
    if (list.length === 0) return

    if (this.hasNotifyBtnTarget) {
      this.notifyBtnTarget.disabled = true
      this.notifyBtnTarget.textContent = 'Sending…'
    }

    try {
      const csrfToken = document.querySelector('meta[name="csrf-token"]')?.content
      const response = await fetch(this.notifyUrlValue, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'X-CSRF-Token': csrfToken,
          'Accept': 'application/json'
        },
        body: JSON.stringify({ rejected_kpis: list, reason })
      })

      if (response.ok) {
        this.clearTracker()
        if (this.hasPanelTarget) {
          bootstrap.Modal.getInstance(this.panelTarget)?.hide()
        }
        window.location.reload()
      } else {
        alert('Failed to send notification. Please try again.')
      }
    } catch (e) {
      alert('Failed to send notification. Please try again.')
    } finally {
      if (this.hasNotifyBtnTarget) {
        this.notifyBtnTarget.disabled = false
        this.notifyBtnTarget.textContent = 'Notify portco'
      }
    }
  }

  /** Clears sessionStorage for this portco and hides the badge. */
  clearTracker() {
    try {
      sessionStorage.removeItem(this.storageKey)
    } catch { /* storage blocked — no-op */ }
    this.updateBadge()
  }

  // ── Private helpers ────────────────────────────────────────────────

  get storageKey() {
    return `kpi_rejections_${this.portfolioCompanyIdValue}`
  }

  get rejectedKpis() {
    try {
      return JSON.parse(sessionStorage.getItem(this.storageKey) || '[]')
    } catch { return [] }
  }

  set rejectedKpis(list) {
    try {
      sessionStorage.setItem(this.storageKey, JSON.stringify(list))
    } catch { /* storage full or blocked — degrade gracefully */ }
  }

  /** Shows/hides the badge and updates the count. */
  updateBadge() {
    const count = this.rejectedKpis.length
    if (this.hasBadgeTarget) {
      this.badgeTarget.classList.toggle('d-none', count === 0)
    }
    if (this.hasBadgeCountTarget) {
      this.badgeCountTarget.textContent = count
    }
  }

  /** Escapes HTML to prevent XSS from KPI names/values. */
  escapeHtml(str) {
    const div = document.createElement('div')
    div.textContent = str || ''
    return div.innerHTML
  }
}
