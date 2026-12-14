# Showcase scenario (accounting-connectors ⑥ TA): a portfolio company on Tally exports its books (Masters + Day Book,
# the simulated company's sample export, as Tally writes it) and the admin uploads them; the export becomes KPIs to
# approve; a corrected, re-uploaded export waits for approval.
class ShowcasePortcoBooksToKpisTally < ShowcaseBooksToKpis
  scenario key: "portco_books_to_kpis_tally", title: "Portco books → KPIs (Tally export)", milestone: "Accounting",
           description: "A portfolio company's Tally export, uploaded, arrives as KPIs to approve; a corrected export waits for approval.",
           vendor: "Tally"
  books "tally", "Tally", amount_field: "Ledger",
                          fetch_title: "Export from Tally and upload: three months through the KPI import",
                          refetch_title: "Export and upload again: the correction waits, unapproved"

  private

  # Tally has no API: the pass is an upload of the simulated company's export (UTF-16, as Tally writes it)
  def run_pass!
    provider.upload!(connection, provider.sample_export(connection).values, user:, run_now: true)
  end
end
