# ② Who fails a check, from one stored result, and what changed since the result an approver accepted.
# An accepted breach covers the names that were accepted, not the check: a name that was not there, or one that got
# worse, brings the item back. Reads only the results — no queries, nothing recalculated.
#
# Kavya (₹0.50 cr) is accepted against a ₹1.00 cr minimum:
#   Arun fails too, at ₹0.60 cr → new → "New: Arun Mehta" (H1)
#   Kavya at ₹0.45 cr           → worse → "Worse: Kavya Rao" (E1)
#   Kavya at ₹0.70 cr           → still accepted (E2)
#   Kavya renamed               → still accepted: names are matched by record id (E39)
#
# Worked examples H1, H2, E1–E5, E11, E14, E39 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class ComplianceFailures
  # type: what the name is — a group ("investor", "investee", "sector") or a source of records ("portfolio_investments")
  # value: the displayed figure as a number, nil for a document check · short: how far past the limit
  Row = Struct.new(:type, :id, :label, :value, :text, :short, :code, :document_id, :date, keyword_init: true) do
    def key = [type.to_s, id.to_s]
  end

  # What brings an accepted item back. reason: new_name or worse (ComplianceRegisterItem.reopened_reason)
  Changes = Struct.new(:reason, :text, :new_rows, :worse_rows, keyword_init: true) do
    # As the digest says it: "Arun Mehta is new", "Kavya Rao got worse", else the text ("1 more than accepted")
    def sentence
      return "#{ComplianceFailures.names(new_rows)} #{new_rows.one? ? 'is' : 'are'} new" if new_rows.any?

      worse_rows.any? && reason == "worse" ? "#{ComplianceFailures.names(worse_rows)} got worse" : text
    end
  end

  NAMED = 3

  # "Arun Mehta, Kavya Rao, Nila Foods and 4 more"
  def self.names(list)
    more = list.size - NAMED
    [list.first(NAMED).map(&:label).join(", "), ("and #{more} more" if more.positive?)].compact.join(" ")
  end

  def initialize(result, check)
    @result = result
    @check = check || {}
    @working = result&.working_hash || {}
  end

  # Every stored failing name. A check on a single figure (the sponsor's total) has none
  def rows
    @rows ||= if @result&.subject_id
                [subject_row]
              elsif @working["failures"]
                @working["failures"].map { |f| Row.new(**f.slice(*Row.members.map(&:to_s)).symbolize_keys) }
              else
                record_rows
              end
  end

  # How many fail in all: names are cut at 500, the count is not (E11)
  def total
    [@working["failing_count"].to_i, rows.size].max
  end

  # nil when everything failing now was accepted and is no worse
  def changes_since(accepted)
    before = self.class.new(accepted, @check)
    # No names on one side (a single figure, or a result stored before names were): compare the worst figure (E33, E34)
    return figure_change(accepted) if rows.empty? || before.rows.empty?

    known = before.rows.index_by(&:key)
    worse = rows.select { |r| (was = known[r.key]) && worse?(r.value, was.value) }
    fresh = before.cut? ? [] : rows.reject { |r| known.key?(r.key) }
    return Changes.new(reason: "new_name", text: "New: #{names(fresh)}", new_rows: fresh, worse_rows: worse) if fresh.any?

    # E11: with only 500 of the accepted names kept, a longer list is the only sign of a new one
    extra = total - before.total
    return Changes.new(reason: "new_name", text: "#{ComplianceFormat.count(extra)} more than accepted", new_rows: [], worse_rows: worse) if before.cut? && extra.positive?

    Changes.new(reason: "worse", text: "Worse: #{names(worse)}", new_rows: [], worse_rows: worse) if worse.any?
  end

  # Fewer names stored than fail
  def cut?
    total > rows.size
  end

  private

  # A record tested when it was made is its own failing name (E13, E14)
  def subject_row
    Row.new(type: @check["record_source"].presence || "portfolio_investments", id: @result.subject_id,
            label: @working["subject_label"].presence || "##{@result.subject_id}", value: @result.figure&.to_s("F"), text: @working["message"])
  end

  # Document and content checks: a record that only needs a person to look is not a failing one
  def record_rows
    Array(@working["failing_records"]).filter_map do |f|
      next if f["outcome"] == "needs_review"

      Row.new(type: @working["source"].presence || @check["source"].presence || "records", id: f["id"], label: f["label"], text: f["problem"],
              code: f["code"], document_id: f["document_id"], date: f["date"])
    end
  end

  def figure_change(accepted)
    return unless worse?(@result&.figure, accepted&.figure)

    Changes.new(reason: "worse", text: ComplianceRegisterItem::REOPENED_LABELS["worse"], new_rows: [], worse_rows: [])
  end

  # Both sides as displayed, so a difference nobody can see never reopens an item
  def worse?(now, was)
    return false if now.nil? || was.nil?

    ComplianceCheckEvaluator.worse?(now.to_d.round(2), was.to_d.round(2), ComplianceCheckEvaluator.compare_direction(@check))
  end

  def names(list) = self.class.names(list)
end
