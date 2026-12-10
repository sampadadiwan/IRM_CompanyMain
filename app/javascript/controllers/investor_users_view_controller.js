import { Controller } from "@hotwired/stimulus"

// The Users tab on a stakeholder / portfolio company page: switch between Cards, Rows and Grid in the page (no
// reload) and remember the choice in a cookie, which InvestorAccessesHelper#investor_users_view reads so the next
// visit opens on the same view. The stakeholder page's KYC tab reuses it for Cards / Grid with its own cookie
// (InvestorKycsHelper#investor_kycs_view). Every view is already rendered; this only shows one and hides the others.
// Connects to data-controller="investor-users-view"
export default class extends Controller {
  static targets = ["button", "pane"]
  static values = { cookie: String }

  // A view button was clicked: its data-view names the pane to show
  show(event) {
    const view = event.currentTarget.dataset.view

    // Show the chosen pane, hide the others
    this.paneTargets.forEach(pane => pane.classList.toggle("d-none", pane.dataset.view !== view))

    // Mark the pressed button (for sight and screen readers)
    this.buttonTargets.forEach(button => {
      const on = button.dataset.view === view
      button.classList.toggle("active", on)
      button.setAttribute("aria-pressed", on)
    })

    // Remember the choice for a year, on every page that shows this tab
    document.cookie = `${this.cookieValue}=${view}; path=/; max-age=${60 * 60 * 24 * 365}; samesite=lax`

    // The grid was set up while hidden, so its column widths need measuring now that it is visible
    if (view === "grid") this.relayoutGrid()
  }

  // Re-measure the DataTables inside the grid pane (same calls as datatable_controller#scheduleRelayout)
  relayoutGrid() {
    if (!window.$ || !$.fn.dataTable) return

    requestAnimationFrame(() => {
      this.paneTargets
        .filter(pane => pane.dataset.view === "grid")
        .forEach(pane => {
          pane.querySelectorAll("table").forEach(table => {
            if (!$.fn.dataTable.isDataTable(table)) return
            const dt = $(table).DataTable()
            dt.columns.adjust()
            if (dt.responsive) dt.responsive.recalc()
          })
        })
    })
  }
}
