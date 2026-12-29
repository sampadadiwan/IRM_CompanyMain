import { Controller } from "@hotwired/stimulus"

// On the "Document generated" toast (documents/_generated_alert, broadcast by DocumentGeneratedAlert
// from DocGenJob). If the page lists the new document's owner's documents (documents/_index puts
// data-documents-owner on that table), fetch the row as the viewing user and put it at the top of the
// list - taking off the rows of the same-named documents the generation replaced - so nobody has to
// refresh. Then the toast's hint becomes a "Show me" link that scrolls to the row.
//
// The row may already be there (e.g. the list was rendered after the job saved it) - then the hint just
// says where it is. "Show me" first opens the tab the list sits on (e.g. the commitment page's
// Documents tab while another tab is showing).
export default class extends Controller {
  static targets = ["hint"]
  static values = { id: Number, owner: String, folderId: String, rowUrl: String, replacedIds: Array }

  async connect() {
    const table = this.findTable()
    if (!table) return

    const existing = table.querySelector(`tr#document_${this.idValue}`)
    const row = existing || await this.insertRow(table)
    if (!row) return

    this.showHint(existing ? "It's in the Documents list on this page." : "It's at the top of the Documents list on this page.")
    if (existing && this.isVisible(row)) this.highlight(row)
  }

  // The list of this owner's documents - and, where the list shows one folder, that folder
  findTable() {
    return Array.from(document.querySelectorAll("table[data-documents-owner]")).find(table =>
      table.dataset.documentsOwner === this.ownerValue &&
      (!table.dataset.documentsFolderId || table.dataset.documentsFolderId === this.folderIdValue)
    )
  }

  async insertRow(table) {
    let html
    try {
      const response = await fetch(this.rowUrlValue, {
        headers: { Accept: "text/html", "X-Requested-With": "XMLHttpRequest" },
        credentials: "same-origin"
      })
      // A refused list_row redirects (Pundit) to a full page: never mistake one of its rows for ours
      if (!response.ok || response.redirected) return null
      html = await response.text()
    } catch (_e) {
      return null
    }

    // <template> parses a bare <tr>; a <div> would drop it
    const template = document.createElement("template")
    template.innerHTML = html.trim()
    const row = template.content.getElementById(`document_${this.idValue}`)
    if (!row || row.tagName !== "TR" || !this.element.isConnected) return null

    const dt = this.dataTable(table)
    this.removeReplacedRows(dt)

    const tbody = table.tBodies[0] || table.createTBody()
    // DataTables' "No data available in table" row
    tbody.querySelectorAll("td.dt-empty, td.dataTables_empty").forEach(td => td.closest("tr")?.remove())
    document.getElementById("documents_empty")?.remove()
    // An empty list is hidden behind that hint (documents/_index)
    table.closest("[data-documents-list]")?.classList.remove("d-none")

    // Register the row with DataTables (so search/sort keep it) but place it at the top ourselves:
    // a draw would put it wherever the current order says, i.e. last for the unsorted list
    if (dt) dt.row.add(row)
    tbody.prepend(row)
    if (dt && dt.responsive) dt.responsive.recalc()

    this.highlight(row)
    return row
  }

  removeReplacedRows(dt) {
    this.replacedIdsValue.forEach(id => {
      const old = document.getElementById(`document_${id}`)
      if (!old) return
      if (dt && dt.row(old).any()) dt.row(old).remove()
      old.remove()
    })
  }

  dataTable(table) {
    const $ = window.jQuery
    if (!$ || !$.fn.dataTable || !$.fn.dataTable.isDataTable(table)) return null
    return $(table).DataTable()
  }

  // text is one of the fixed strings above - never anything from the server
  showHint(text) {
    if (!this.hasHintTarget) return
    this.hintTarget.textContent = `${text} `
    const link = document.createElement("a")
    link.href = "#"
    link.className = "alert-link"
    link.dataset.action = "generated-document#reveal"
    link.textContent = "Show me"
    this.hintTarget.append(link)
  }

  reveal(event) {
    event.preventDefault()
    const row = document.getElementById(`document_${this.idValue}`)
    if (!row) return

    const pane = row.closest(".tab-pane")
    if (pane && !pane.classList.contains("active")) {
      // Open the list's tab first: a row in a hidden pane can't be scrolled to
      const trigger = document.querySelector(
        `[data-bs-toggle="tab"][href="#${pane.id}"], [data-bs-toggle="pill"][href="#${pane.id}"], [data-bs-target="#${pane.id}"]`
      )
      if (trigger && window.bootstrap?.Tab) {
        trigger.addEventListener("shown.bs.tab", () => this.scrollTo(row), { once: true })
        window.bootstrap.Tab.getOrCreateInstance(trigger).show()
        return
      }
    }
    this.scrollTo(row)
  }

  scrollTo(row) {
    row.scrollIntoView({ behavior: "smooth", block: "center" })
    this.highlight(row)
  }

  isVisible(row) {
    return row.offsetParent !== null
  }

  highlight(row) {
    row.classList.remove("document-row-new")
    void row.offsetWidth // restart the animation
    row.classList.add("document-row-new")
  }
}
