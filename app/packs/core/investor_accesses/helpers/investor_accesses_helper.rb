# The Stakeholder Users list's columns: the firm's own choice (Configure Grids / the columns icon), else
# InvestorAccess::LIST_COLUMNS. One place builds the header so the full table and the single rows that
# create/update turbo streams render agree on the columns.
module InvestorAccessesHelper
  # @param records [Enumerable<InvestorAccess>] the rows shown, used to find the firm when no entity is given
  # @param entity [Entity, nil] the firm whose saved columns apply
  # @param on_investor_page [Boolean] true on an investor's own page, where the stakeholder column is dropped
  # @return [RansackTableHeader]
  def investor_access_table_header(records: [], entity: nil, on_investor_page: false)
    RansackTableHeader.new(InvestorAccess, q: nil, turbo_frame: "_top", records:, entity:, current_user:,
                                           default_columns_map: InvestorAccess::LIST_COLUMNS,
                                           # Sorting stays client-side (jQuery DataTables), as before
                                           sortable: false,
                                           excluded_columns: (InvestorAccess::INVESTOR_PAGE_EXCLUDED_COLUMNS if on_investor_page))
  end
end
