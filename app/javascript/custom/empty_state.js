// The JS twin of EmptyStateHelper#empty_state (app/packs/core/base/helpers/empty_state_helper.rb): the same
// muted icon + message + hint block, for empty states a grid draws itself. The grid already knows it has no
// rows once its data has arrived, so none of these fire a query.

// Escape text that ends up inside an HTML string
const escapeHtml = (text) =>
  String(text).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]))

// The compact block: no outer card, since a grid (or the card around it) is already the container
export function emptyStateHtml(message, { hint = null, icon = "inbox" } = {}) {
  const hintHtml = hint ? `<p class="text-muted mb-0">${escapeHtml(hint)}</p>` : ""
  return `<div class="text-center py-4" data-empty-state="true">` +
    `<i class="ti ti-${escapeHtml(icon)} fs-7 text-muted" aria-hidden="true"></i>` +
    `<p class="mb-1 mt-2">${escapeHtml(message)}</p>${hintHtml}</div>`
}

// DataTables `language` keys: emptyTable when the table has no rows at all, zeroRecords when a search or
// filter matched none (DataTables puts these inside its single "dataTables_empty" cell)
export const emptyStateDataTableLanguage = {
  emptyTable: emptyStateHtml("No records found."),
  zeroRecords: emptyStateHtml("No records match your search.", { icon: "search" }),
}

// ag-Grid options: the overlay shown over the grid body when it has no rows (including when a filter hides
// every row). Spread into gridOptions next to localeDateGridOptions.
export const emptyStateGridOptions = {
  overlayNoRowsTemplate: emptyStateHtml("No records found."),
}
