import { Controller } from "@hotwired/stimulus"

// On the "Document generated" toast (documents/_generated_alert, broadcast by DocumentGeneratedAlert
// from DocGenJob). If the page lists the new document's owner's documents (documents/_index puts
// data-documents-owner on that table), fetch the row as the viewing user and put it at the top of the
// list - taking off the rows of the same-named documents the generation replaced - so nobody has to
// refresh. Then the toast's hint becomes a "Show me" link that scrolls to the row.
export default class extends Controller {
  static targets = ["hint"]
  static values = { id: Number, owner: String, folderId: String, rowUrl: String, replacedIds: Array }

  async connect() {
    const table = this.findTable()
    if (!table) return

    let row = document.getElementById(`document_${this.idValue}`)
    if (!row) row = await this.insertRow(table)
    if (row) this.showHint()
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

  showHint() {
    if (!this.hasHintTarget) return
    this.hintTarget.innerHTML =
      'It\'s at the top of the Documents list on this page. ' +
      '<a href="#" class="alert-link" data-action="generated-document#reveal">Show me</a>'
  }

  reveal(event) {
    event.preventDefault()
    const row = document.getElementById(`document_${this.idValue}`)
    if (!row) return
    row.scrollIntoView({ behavior: "smooth", block: "center" })
    this.highlight(row)
  }

  highlight(row) {
    row.classList.remove("document-row-new")
    void row.offsetWidth // restart the animation
    row.classList.add("document-row-new")
  }
}
