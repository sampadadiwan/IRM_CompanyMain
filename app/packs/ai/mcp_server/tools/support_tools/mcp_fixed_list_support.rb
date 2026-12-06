# frozen_string_literal: true

# The shared body of the add-support-assistant-coverage lookups that take fixed inputs (a fund, a date window,
# a status) rather than a free Ransack query: their models allowlist no search fields, and fixed inputs cannot
# silently widen a result (design D5). Limits, windows and text cutting live here so every lookup applies the
# same rules (proposal › Validation Rules).
#
# @see openspec/changes/add-support-assistant-coverage/design.md (card ④ Lookups)
module McpFixedListSupport
  DEFAULT_LIMIT = 50
  MAX_LIMIT = 100
  DEFAULT_WINDOW_DAYS = 90
  MAX_WINDOW_DAYS = 366

  # E14 — at most 100 rows, 50 when not given
  # @param limit [Integer, String, nil]
  # @return [Integer] 1..100
  def capped_limit(limit)
    limit.present? ? limit.to_i.clamp(1, MAX_LIMIT) : DEFAULT_LIMIT
  end

  # E15, E16 — a date window of at most 366 days; the last 90 days when neither end is given
  # @param from_date [String, nil] YYYY-MM-DD
  # @param to_date [String, nil] YYYY-MM-DD
  # @return [Range<Date>, String] the window, or why it cannot be used
  def date_window(from_date, to_date)
    to = to_date.present? ? Date.iso8601(to_date.to_s) : Time.zone.today
    from = from_date.present? ? Date.iso8601(from_date.to_s) : to - DEFAULT_WINDOW_DAYS
    return "to_date must be on or after from_date" if to < from
    return "The date window can be at most #{MAX_WINDOW_DAYS} days; narrow from_date and to_date" if (to - from).to_i > MAX_WINDOW_DAYS

    from..to
  rescue Date::Error
    "from_date and to_date must be dates as YYYY-MM-DD"
  end

  # E12 — rich or HTML text as plain text, cut to `max` characters (notes 300, templates 500)
  # @param text [String, ActionText::RichText, nil]
  # @return [String, nil]
  def cut_text(text, max)
    plain = text.respond_to?(:to_plain_text) ? text.to_plain_text : ActionText::Content.new(text.to_s).to_plain_text
    plain.squish.truncate(max, omission: "…").presence
  end

  # Rows plus whether the cap cut the list, so the assistant can say "the list was cut" (E14)
  # @param relation [ActiveRecord::Relation]
  # @param limit [Integer, String, nil]
  # @yieldparam record [ActiveRecord::Base]
  # @yieldreturn [Hash] its named fields
  # @return [MCP::Tool::Response]
  def fixed_list(relation, limit: nil, &serialize)
    cap = capped_limit(limit)
    # One extra row tells us the list was cut without a second COUNT query
    records = relation.limit(cap + 1).to_a
    json(rows: records.first(cap).map(&serialize), limited: records.size > cap)
  end
end
