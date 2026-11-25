# Showcase scenario (accounting-connectors ⑥ QB): a portfolio company's QuickBooks Online books become KPIs to approve;
# a later correction waits for approval.
class ShowcasePortcoBooksToKpisQuickbooks < ShowcaseBooksToKpis
  scenario key: "portco_books_to_kpis_quickbooks", title: "Portco books → KPIs (QuickBooks Online)", milestone: "Accounting",
           description: "A portfolio company's QuickBooks P&L arrives as KPIs to approve; a later correction waits for approval.",
           vendor: "QuickBooks Online"
  books "quickbooks", "QuickBooks Online", amount_field: "AcctNum"
end
