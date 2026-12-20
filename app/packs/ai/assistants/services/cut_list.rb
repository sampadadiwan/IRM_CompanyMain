# frozen_string_literal: true

# A lookup's rows when more records matched than were returned (the 500 cap, or the caller's own limit). Still an Array, so
# every reader of the rows works as before, and it carries the true count so that nobody counts or totals the part as the whole
# ("612 unpaid" was answered as 500; jarvis_capabilities_review.md §2.1).
class CutList < Array
  # nil when it cannot be said: rows were also hidden by a per-record permission check, and the count would include them
  attr_reader :total_count

  def initialize(rows, total_count:)
    super(rows)
    @total_count = total_count
  end

  # @param bounded [ActiveRecord::Relation] the limited relation the rows were read from
  def self.map(bounded, &)
    of(bounded.map(&), bounded)
  end

  # @return [Array, CutList] `rows` unchanged when nothing was left out. A COUNT is run only when the page came back full;
  #   the matching records are never loaded to be counted.
  def self.of(rows, bounded)
    fetched = bounded.size
    return rows if bounded.limit_value.nil? || fetched < bounded.limit_value.to_i

    total = bounded.unscope(:limit, :offset, :order).count(:all)
    total = total.size if total.is_a?(Hash)
    total > fetched ? new(rows, total_count: (total if rows.size == fetched)) : rows
  end

  # What a model is given beside the rows: the JSON of any result, followed by the notice when the rows are cut
  def self.text(result)
    result.is_a?(CutList) ? "#{result.to_json}\n#{result.notice.to_json}" : result.to_json
  end

  # `truncated` stays the first key: McpToolBridge.split_cut finds the notice by it
  def notice
    { truncated: true, returned: size, total_count: total_count,
      note: "Only #{size} of #{total_count || 'more'} matching rows are returned. Do not count or total these rows: " \
            "for a total or a count, call the lookup again with aggregate." }.compact
  end
end
