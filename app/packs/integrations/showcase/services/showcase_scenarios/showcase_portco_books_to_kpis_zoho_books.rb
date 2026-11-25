# Showcase scenario (accounting-connectors ⑥ ZB): a portfolio company's Zoho Books organisation becomes KPIs to approve;
# a later correction waits for approval.
class ShowcasePortcoBooksToKpisZohoBooks < ShowcaseBooksToKpis
  scenario key: "portco_books_to_kpis_zoho_books", title: "Portco books → KPIs (Zoho Books)", milestone: "Accounting",
           description: "A portfolio company's Zoho Books P&L arrives as KPIs to approve; a later correction waits for approval.",
           vendor: "Zoho Books"
  books "zoho_books", "Zoho Books", amount_field: "account_code"
end
