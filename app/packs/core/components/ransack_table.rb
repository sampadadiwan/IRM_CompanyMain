class RansackTable < ViewComponent::Base
  include Ransack::Helpers::FormHelper
  include Pagy::Frontend
  include ApplicationHelper

  # sortable: false renders plain header labels instead of Ransack sort links.
  # Use it for tables that rely on client-side (jQuery DataTables) sorting only,
  # to avoid showing two sets of sort arrows per column.
  # required_columns / excluded_columns: see RansackTableHeader.
  def initialize(model, q:, turbo_frame:, pagy:, default_columns_map: nil, entity: nil, current_user: nil, records: nil, report_id: nil, id: "", header_css_class: "", table_css_class: "", referrer: nil, snapshot: nil, actions_column: true, sortable: true, required_columns: nil, excluded_columns: nil)
    super()
    @records = records
    @model = model
    @partial_base_path = @model.model_name.plural
    @partial_name = @model.model_name.element
    @turbo_frame = turbo_frame
    @pagy = pagy
    @actions_column = actions_column
    @table_css_class = table_css_class

    @ransack_table_header = RansackTableHeader.new(model, q: q, turbo_frame: turbo_frame, default_columns_map: default_columns_map, entity: entity, current_user: current_user, records: records, report_id: report_id, id: id, css_class: header_css_class, referrer: referrer, snapshot: snapshot, actions_column: actions_column, sortable: sortable, required_columns: required_columns, excluded_columns: excluded_columns)
  end
  # rubocop:enable Naming/MethodParameterName

  # The columns this table shows (worked out when it is built, before it renders), so another view of the same
  # records - e.g. the KYC tab's cards - can list exactly the grid's columns
  delegate :columns, to: :@ransack_table_header

  # The empty row spans every header cell: one per column, plus the actions column when shown
  def empty_colspan
    @ransack_table_header.columns.size + (@ransack_table_header.actions_column ? 1 : 0)
  end

  # A search or filter that matched nothing says so; otherwise the list is just empty ("No capital commitments found.")
  # (q[s] is only the column sort, not a filter, so it doesn't count)
  def empty_searched?
    filters = request.params["q"].is_a?(Hash) ? request.params["q"].except("s") : {}
    request.params.dig("search", "value").present? || filters.values.any?(&:present?)
  end

  def empty_message
    plural = @model.model_name.human(count: 2).downcase
    empty_searched? ? "No #{plural} match your search or filters." : "No #{plural} found."
  end

  # D21 — for a list sorted in the page by jQuery DataTables: the 0-based positions of its money / number columns
  # (css amount-col / num-col), as the datatable controller's money-columns value wants them. Worked out from the
  # columns shown, so it follows a firm's own column choice.
  def money_column_indexes
    @ransack_table_header.columns.each_with_index.filter_map do |(label, key), index|
      index if "#{label} #{key}".match?(/\b(amount-col|num-col)\b/)
    end.join(",")
  end
end
