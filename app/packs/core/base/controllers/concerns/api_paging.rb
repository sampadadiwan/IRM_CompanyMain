# Paging information for bearer-token callers of the list (.json) endpoints. Purely additive:
# website requests are untouched, and API callers get exactly the rows they got before.
#
# - Every pagy call adds the size headers (total-count, total-pages, current-page, page-limit, link)
#   for API callers. The body stays a plain JSON array, so the LP mobile app, which parses arrays,
#   is unaffected. per_page and `all` behave exactly as before (the app's own validate_page_limit
#   still applies) — existing clients must not see different results.
# - A page past the end, which used to raise (a 500), is an empty list with the real totals
#   (JSON) or the last page (HTML) — for bearer and website callers alike.
#
# openspec/changes/funds-json-api-hardening — design card ⑥, worked examples H5 E6.
module ApiPaging
  extend ActiveSupport::Concern

  private

  # pagy, plus the API caller's size headers. A page past the end never raises for anyone (website
  # or API): pagy's overflow extra is off app-wide, so every one of the ~70 pagy call sites would
  # otherwise 500 on a stale bookmark, a search that shrinks the list, or a grid asking for one page
  # too many (CapitalRemittancePaymentsController#index?page=4 of 3).
  def pagy(collection, **vars)
    begin
      pagy, page = super
    rescue Pagy::OverflowError => e
      pagy = e.pagy
      if api_request? || request.format.json?
        # E6: JSON callers (bearer API and the website's grids) get an empty list with the real totals
        page = collection.none
      else
        # HTML/other: show the last page, as FoldersController#folders_page does
        pagy, page = super(collection, **vars, page: e.pagy.last)
      end
    end
    # H5: size headers for API callers only
    response.headers.merge!(pagy_headers(pagy)) if api_request?
    [pagy, page]
  end

  # Same guarantee for the countless variant (AccountEntriesController). It has no known total, so it
  # raises "expected :page to be < N" when the requested page N comes back empty; N - 1 is the last page.
  def pagy_countless(collection, **vars)
    super
  rescue Pagy::OverflowError => e
    return [e.pagy, collection.none] if api_request? || request.format.json?

    super(collection, **vars, page: [e.pagy.page.to_i - 1, 1].max)
  end
end
