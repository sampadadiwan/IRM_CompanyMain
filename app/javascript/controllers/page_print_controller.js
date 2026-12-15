import { Controller } from "@hotwired/stimulus"

// The breadcrumb's Print button (layouts/_breadcrumbs): print the page, or save it as a PDF from the
// browser's print dialog. The look on paper is app/assets/stylesheets/print.css (all under @media print);
// this controller does the part CSS cannot:
//
//   - every ag-Grid on the page is switched to domLayout "print", which draws ALL its rows with no inner
//     scrolling (the normal layout draws only the rows in the scrolled window, so a 300-row grid would
//     print as a dozen rows);
//   - every client-side DataTable shows all its rows instead of one page of them;
//   - every closed <details> is opened, so what is folded away on screen is on paper too;
//   - when the dialog closes ("afterprint") the grids and the <details> go back as they were.
//
// Ctrl+P / the browser's File > Print go through "beforeprint" / "afterprint", so they get the same
// preparation as the button; the button just adds a short wait so the grids have drawn before the
// browser takes its picture of the page.
//
// Usage: the controller sits on <body> in every layout that renders the breadcrumbs (modernize, application,
// admin/application), so Ctrl+P is covered on every page; the breadcrumbs' button only calls it:
//   <body data-controller="... page-print">  …  <button data-action="page-print#print">...</button>
export default class extends Controller {
  connect() {
    // One state object per print: what was changed, so afterprint can undo exactly that and nothing else
    this.state = null
    this.prepare = this.prepare.bind(this)
    this.restore = this.restore.bind(this)
    window.addEventListener("beforeprint", this.prepare)
    window.addEventListener("afterprint", this.restore)
  }

  disconnect() {
    window.removeEventListener("beforeprint", this.prepare)
    window.removeEventListener("afterprint", this.restore)
  }

  // The button: prepare the page, give the grids two frames to draw, then open the print dialog
  print(event) {
    if (event) event.preventDefault()
    this.prepare()
    // Two frames for the layout switch, and a moment for the grids to draw the columns the wider box now shows
    requestAnimationFrame(() => requestAnimationFrame(() => setTimeout(() => window.print(), 300)))
  }

  // Every ag-Grid the page has built. Each grid controller (BaseAgGrid and its subclasses) keeps the grid's
  // API on gridOptions.api, and Stimulus lists every live controller, so no grid needs to register itself.
  gridControllers() {
    const application = window.Stimulus
    if (!application || !application.controllers) return []
    return application.controllers.filter((c) => c.gridOptions && c.gridOptions.api)
  }

  // The width of the printable area of an A4 sheet (210mm less the 12mm margins either side, print.css @page)
  // in CSS pixels: 186mm at 96 per inch
  static SHEET_WIDTH_PX = 703

  // Give every flex column a fixed width (the one it has now). Returns [{ colId, flex }] so restore() can give
  // the flex back.
  pinFlexColumns(controller) {
    const columnApi = controller.gridOptions.columnApi
    if (!columnApi) return []
    const flexed = columnApi.getAllDisplayedColumns()
      .filter((column) => column.getColDef().flex)
      .map((column) => ({ colId: column.getColId(), flex: column.getColDef().flex, width: column.getActualWidth() }))
    if (flexed.length) columnApi.applyColumnState({ state: flexed.map(({ colId, width }) => ({ colId, flex: null, width })) })
    return flexed
  }

  // Make one wide grid fit the sheet. In "print" layout ag-Grid draws every column (no column virtualisation),
  // but a grid wider than the sheet would be clipped at the right edge. So the box is zoomed out until its
  // columns' total width equals the sheet's (zoom scales width and height together, so rows keep their
  // proportions). Never below 45%: past that the text is unreadable and the far-right columns are cut instead.
  // Returns what restore() needs to undo it, or null when the grid already fits the sheet.
  fitToSheet(controller) {
    const columnApi = controller.gridOptions.columnApi
    const element = controller.gridElement
    if (!columnApi || !element) return null
    // The grid's real width: its displayed columns added up
    const needed = columnApi.getAllDisplayedColumns().reduce((sum, column) => sum + column.getActualWidth(), 0)
    const sheet = this.constructor.SHEET_WIDTH_PX
    if (needed <= sheet) return null
    const saved = { element, zoom: element.style.zoom }
    element.style.zoom = Math.max(0.45, sheet / needed)
    return saved
  }

  // Plain <table>s: print.css lets text cells wrap but keeps figures and dates on one line, so a table with many
  // figure columns can still be wider than the sheet and be cut at the right edge. For each table, measure the
  // NARROWEST it can be (min-content: every text cell wrapped), scaled from the screen's font to the 8.5pt print
  // font; only a table that cannot fit even then is zoomed out, never below 55%. Tables inside ag-Grids are the
  // grids' own (fitToSheet) and hidden tables (other tabs) are skipped.
  fitTables() {
    // The sheet's width less a card's border and padding either side
    const sheet = this.constructor.SHEET_WIDTH_PX - 30
    // print.css is media="print", so on screen the cells still have the screen's font, padding and buttons, and
    // a table measured as it is would look far wider than it prints. For the measurement only, give the cells
    // print.css's own cell rules (8.5pt, 4–5px padding, text wraps, figures and dates on one line, no buttons).
    // DataTables writes fixed pixel widths onto header cells (autoWidth); on paper the 100%-wide table overrides
    // them, so they are cleared here too, along with the sort arrows print.css hides
    const measuring = document.createElement("style")
    measuring.textContent = `
      table td, table th { font-size: 8.5pt !important; padding: 4px 5px !important; white-space: normal !important;
                           overflow-wrap: break-word; width: auto !important; min-width: 0 !important; }
      table td.num-col, table td.date-col { white-space: nowrap !important; }
      table .btn, table button, table .dropdown, table th.action-col, table td.action-col, th .arrow, .sort-icons { display: none !important; }`
    document.head.appendChild(measuring)
    const tooWide = []
    try {
      document.querySelectorAll("table").forEach((table) => {
        if (table.closest(".ag-root-wrapper") || !table.offsetParent) return
        // The narrowest the table can be (min-content), then its own inline width back. "important", because
        // app CSS sets table widths with !important, which a plain inline width does not beat
        const width = table.style.getPropertyValue("width")
        const priority = table.style.getPropertyPriority("width")
        table.style.setProperty("width", "min-content", "important")
        const needed = table.scrollWidth
        if (width) table.style.setProperty("width", width, priority)
        else table.style.removeProperty("width")
        if (needed > sheet) tooWide.push({ table, needed })
      })
    } finally {
      measuring.remove()
    }
    // Zoom only the tables that cannot fit; remember each one's zoom so restore() puts it back
    tooWide.forEach(({ table, needed }) => {
      this.state.tables_zoomed.push({ element: table, zoom: table.style.zoom })
      table.style.zoom = Math.max(0.55, sheet / needed)
    })
  }

  // Put the page into its printable shape. Safe to call twice (the button and "beforeprint" both do):
  // the second call finds the state already taken and does nothing.
  prepare() {
    if (this.state) return
    this.state = { grids: [], tables: [], details: [], tables_zoomed: [], empty_footers: [] }

    // 1. Grids: remember each one's layout, then switch it to "print" so every row is drawn
    this.gridControllers().forEach((controller) => {
      const api = controller.gridOptions.api
      const before = controller.gridOptions.domLayout || "normal"
      try {
        // Flex columns first: in print layout the grid's width follows its columns, and a flex column fills the
        // width, so the two chase each other (one column grew to thousands of pixels). Pin each at its width.
        const flexed = this.pinFlexColumns(controller)
        if (api.setDomLayout) api.setDomLayout("print")
        else if (api.setGridOption) api.setGridOption("domLayout", "print")
        // A grid wider than the sheet would be clipped at the right edge, so shrink it to fit (zoom scales
        // the width and the height together, so the rows' proportions stay as they are)
        const zoomed = this.fitToSheet(controller)
        // Pagination: the grid shows 25 rows a page; one page as long as the data is what prints every row
        let pageSize = null
        if (api.paginationGetPageSize && api.paginationSetPageSize) {
          pageSize = api.paginationGetPageSize()
          api.paginationSetPageSize(Math.max(pageSize, api.getDisplayedRowCount()))
        }
        this.state.grids.push({ api, before, zoomed, pageSize, flexed, columnApi: controller.gridOptions.columnApi })
      } catch (e) {
        // A grid that refuses the switch still prints (as its scrolled window); never block the print
        console.warn("page-print: could not switch a grid to print layout", e)
      }
    })

    // 2. jQuery DataTables (client-side ones): show every row instead of the current page of 10/25/...
    //    (a server-side table cannot do this: its other rows are not in the browser)
    if (window.jQuery && window.jQuery.fn.dataTable) {
      window.jQuery("table.dataTable").each((_, el) => {
        try {
          const table = window.jQuery(el).DataTable()
          if (table.settings()[0].oFeatures.bServerSide) return
          const before = table.page.len()
          if (before === -1) return
          table.page.len(-1).draw(false)
          this.state.tables.push({ table, before })
        } catch (e) {
          console.warn("page-print: could not show every row of a table", e)
        }
      })
    }

    // 3. <details>: open the closed ones, remembering which they were
    document.querySelectorAll("details:not([open])").forEach((el) => {
      el.setAttribute("open", "")
      this.state.details.push(el)
    })

    // 4. Card footers that hold only controls: print.css hides the controls, so the footer would print as an
    //    empty bordered strip. A footer whose own text (controls left out) is blank is marked for print.css to hide
    const CONTROLS = ".btn, button, a[role='button'], .dropdown, .dropdown-menu, [data-controller~='mobile-actions']"
    document.querySelectorAll(".card-footer").forEach((footer) => {
      const copy = footer.cloneNode(true)
      copy.querySelectorAll(CONTROLS).forEach((control) => control.remove())
      if (copy.textContent.trim() !== "") return
      footer.classList.add("page-print-empty")
      this.state.empty_footers.push(footer)
    })

    // 5. Plain tables too wide for the sheet are shrunk to fit (after the DataTables above show all their rows)
    try { this.fitTables() } catch (e) { console.warn("page-print: could not fit a table to the sheet", e) }
  }

  // Undo prepare(): grids back to their own layout, <details> closed again
  restore() {
    if (!this.state) return
    const { grids, tables, details, tables_zoomed, empty_footers } = this.state
    this.state = null

    grids.forEach(({ api, before, zoomed, pageSize, flexed, columnApi }) => {
      if (zoomed) zoomed.element.style.zoom = zoomed.zoom
      if (flexed && flexed.length) {
        try { columnApi.applyColumnState({ state: flexed.map(({ colId, flex }) => ({ colId, flex })) }) } catch (e) { console.warn("page-print: could not restore flex columns", e) }
      }
      try {
        if (api.isDestroyed && api.isDestroyed()) return // the page moved on while the dialog was open
        if (pageSize) api.paginationSetPageSize(pageSize)
        if (api.setDomLayout) api.setDomLayout(before)
        else if (api.setGridOption) api.setGridOption("domLayout", before)
      } catch (e) {
        console.warn("page-print: could not restore a grid layout", e)
      }
    })
    // DataTables back to their page length (and their page)
    tables.forEach(({ table, before }) => {
      try {
        table.page.len(before).draw(false)
      } catch (e) {
        console.warn("page-print: could not restore a table's page length", e)
      }
    })
    details.forEach((el) => el.removeAttribute("open"))
    // Shrunk tables back to their own size
    tables_zoomed.forEach(({ element, zoom }) => { element.style.zoom = zoom })
    // Footers unmarked
    empty_footers.forEach((footer) => footer.classList.remove("page-print-empty"))
  }
}
