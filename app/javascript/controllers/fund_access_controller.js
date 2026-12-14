import { Controller } from "@hotwired/stimulus"

// The employee "Fund Access" screen (users/fund_accesses/edit): filter the fund list, tick all
// shown funds, keep the "N funds selected" count and the Grant button in step, and open the
// "Immediate Actions" popup (_confirm_modal) showing exactly what is about to be granted.
export default class extends Controller {
  static targets = ["fund", "row", "filter", "selectAll", "count", "submit", "permission", "notify", "noResults", "summary",
                    "modal", "fundsTitle", "fundsList", "permsTitle", "deleteWarning", "notifyOn", "notifyOff"]

  connect() {
    this.update()
  }

  filter() {
    const term = this.filterTarget.value.trim().toLowerCase()
    let shown = 0
    this.rowTargets.forEach(row => {
      const match = row.dataset.name.includes(term)
      row.classList.toggle("d-none", !match)
      if (match) shown++
    })
    this.noResultsTarget.classList.toggle("d-none", shown > 0)
    this.update()
  }

  // Only the funds the filter is showing - a hidden fund is never ticked behind the user's back.
  toggleAll() {
    this.visibleFunds().forEach(box => { box.checked = this.selectAllTarget.checked })
    this.update()
  }

  update() {
    // The company-admin and no-funds versions of the page have no form - nothing to keep in step
    if (!this.hasSubmitTarget) return

    const count = this.selectedFunds().length
    this.countTarget.textContent = count
    this.submitTarget.disabled = count === 0

    // Ticked rows are highlighted and their status reads "Will be added"
    this.fundTargets.forEach(box => {
      const row = box.closest("tr")
      row.classList.toggle("table-primary", box.checked)
      row.querySelector("[data-fund-access-status]")?.classList.toggle("d-none", box.checked)
      row.querySelector("[data-fund-access-will-add]")?.classList.toggle("d-none", !box.checked)
      // Permissions column: a preview of the step-2 choice while ticked, a dash otherwise
      row.querySelector("[data-fund-access-perms]")?.replaceChildren(...(box.checked ? this.permissionChips() : [this.dash()]))
    })

    this.summaryTarget.replaceChildren(...this.summaryNodes(count))

    const visible = this.visibleFunds()
    if (this.hasSelectAllTarget) {
      const ticked = visible.filter(box => box.checked).length
      this.selectAllTarget.checked = visible.length > 0 && ticked === visible.length
      this.selectAllTarget.indeterminate = ticked > 0 && ticked < visible.length
    }
  }

  // "3 funds will be added with Read, Update · email on" - built as nodes, never as HTML
  summaryNodes(count) {
    const icon = document.createElement("i")
    if (count === 0) {
      icon.className = "ti ti-info-circle text-muted"
      return [icon, document.createTextNode(" Tick at least one fund to grant access.")]
    }
    icon.className = "ti ti-circle-check text-primary"
    const strong = document.createElement("strong")
    strong.textContent = `${count} ${count === 1 ? "fund" : "funds"}`
    const email = this.notifyTarget.checked ? "an email per fund" : "no email"
    return [icon, document.createTextNode(" "), strong,
            document.createTextNode(` will be added with ${this.permissionLabels().join(", ")} · ${email}`)]
  }

  // Chips in the same look as an existing grant's: Read always, then each ticked permission
  permissionChips() {
    const chosen = [{ label: "Read", icon: "ti-eye", tint: "info" }].concat(
      this.permissionTargets.filter(box => box.checked).map(box => box.dataset))
    return chosen.map(({ label, icon, tint }) => {
      const chip = document.createElement("span")
      chip.className = `badge bg-${tint}-subtle text-${tint}`
      const i = document.createElement("i")
      i.className = `ti ${icon}`
      chip.append(i, ` ${label}`)
      return chip
    })
  }

  dash() {
    const span = document.createElement("span")
    span.className = "text-muted"
    span.textContent = "\u2014"
    return span
  }

  permissionLabels() {
    return ["Read"].concat(this.permissionTargets.filter(box => box.checked).map(box => box.dataset.label))
  }

  // Fill the "Immediate Actions" popup (users/fund_accesses/_confirm_modal) from what is ticked,
  // then open it. Text goes in through textContent, so fund names are never parsed as HTML.
  review(event) {
    event.preventDefault()
    const funds = this.selectedFunds()
    if (funds.length === 0) return

    const count = `${funds.length} ${funds.length === 1 ? "fund" : "funds"}`
    this.fundsTitleTarget.textContent = `Access to ${count}`
    this.fundsListTarget.replaceChildren(...funds.map(box => {
      const li = document.createElement("li")
      li.textContent = box.dataset.name
      return li
    }))

    const ticked = this.permissionTargets.filter(box => box.checked)
    this.permsTitleTarget.textContent = `${this.permissionLabels().join(", ")} on each fund`

    this.deleteWarningTarget.classList.toggle("d-none", !ticked.some(box => box.value === "destroy"))
    const notify = this.notifyTarget.checked
    this.notifyOnTarget.classList.toggle("d-none", !notify)
    this.notifyOffTarget.classList.toggle("d-none", notify)

    bootstrap.Modal.getOrCreateInstance(this.modalTarget).show()
  }

  selectedFunds() {
    return this.fundTargets.filter(box => box.checked)
  }

  visibleFunds() {
    return this.fundTargets.filter(box => !box.closest("tr").classList.contains("d-none"))
  }
}
