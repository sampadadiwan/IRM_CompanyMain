module AllocationReview
  # What the last figure of a MoveTrail was built from: the folios that moved, the entries people put in, the
  # records its rule reads (RecordKinds) and the folio details it reads that were edited. Each row says what makes
  # it stand out, by the same three tests whatever the record: its share of the whole, its size for the folio's
  # commitment against what is usual, and whether it was entered after the earlier run for a day before it.
  class MoveSource
    MAX_ROWS = 5
    # A record this many times the usual size for the folio's commitment is pointed out
    OUT_OF_LINE = 5
    # How many records are read to learn what is usual
    MAX_PEERS = 500

    # Left to itself MySQL may take the index on the date alone, and read the period's entries of every firm
    BY_NAME = "INDEX(account_entries idx_fund_id_and_name_and_reporting_date)".freeze

    # @param step [MoveTrail::Step] the figure the trail ended at
    # @param window [MoveWindow]
    def initialize(user, facts, step, window)
      @user = user
      @facts = facts
      @name = step.name
      # Reached as an amount added between the periods, or as a running total, not as a change of the figure itself
      @added = step.measure == :added
      @running = step.measure == :running
      @window = window
    end

    def call
      inputs = MoveInputs.new(@facts, @window)
      found = { portfolio_companies: companies, entries_not_from_a_formula: uploaded_entries, records_read: records_read, folio_details_edited: folio_edits,
                fund_settings_edited: setting_edits, days_in_each_period: days, comes_from_the_master_fund: master_fund, figures_read_at_other_dates: inputs.read_at_other_dates(@name).presence }.compact
      { figure: @name, folios_that_moved: folios, **found,
        percentages_read: inputs.percentages(@name).first(MAX_ROWS).presence,
        # Said outright, so that a reason is not made up
        not_explained: found.empty? ? "Nothing dated or edited between the two periods was found behind this figure. Say how far the trail goes, and do not give a reason" : nil }.compact
    end

    private

    def rule = @rule ||= @facts.formula_for(@name)
    def companies = @companies ||= MoveParts.new(@user, @facts, @name, @window, running: @running).call

    # ── Folios ───────────────────────────────────────────────────────────────

    def moves
      @moves ||= begin
        was = @added ? {} : folio_amounts(@window.before)
        now = folio_amounts(@added ? @window.dates : @window.after)
        (was.keys | now.keys).map { |id| { id:, cents: now[id].to_d - was[id].to_d, first: !was.key?(id), gone: !now.key?(id) } }
                             .reject { |move| move[:cents].abs < @facts.rounding(@name) }.sort_by { |move| -move[:cents].abs }
      end
    end

    def folio_amounts(dates) = @running ? @facts.running_total_by_folio(dates, @name) : @facts.folio_amounts_between(dates, @name)

    def folios
      moves.first(MAX_ROWS).map do |move|
        note = if @added then nil
               elsif move[:gone] then "no entry in the later period"
               elsif move[:first] then "no entry in the earlier period"
               end
        @facts.folio_ref(move[:id]).merge({ (@added ? :added : :change) => @facts.amount(@name, move[:cents]), note: }.compact)
      end.presence
    end

    # What the rule reads of the folio itself (a fee rate, a unit class) that a person changed between the runs. Only
    # fields the rule's text names, so no personal detail is shown.
    def folio_edits
      return nil unless rule

      @window.edits_between("CapitalCommitment", moves.first(MAX_ROWS).pluck(:id)).flat_map { |audit| edited_fields(audit, @facts.folio_ref(audit.auditable_id)) }.first(MAX_ROWS).presence
    end

    # The fund's unit settings (a fee rate for each unit type), when the rule reads them
    def setting_edits
      return nil unless rule&.formula.to_s.include?("fund_unit_setting")

      settings = FundUnitSetting.where(fund_id: @facts.fund.id).pluck(:id, :name).to_h
      @window.edits_between("FundUnitSetting", settings.keys).flat_map { |audit| edited_fields(audit, { unit_type: settings[audit.auditable_id], view_link: "/fund_unit_settings/#{audit.auditable_id}" }) }
             .first(MAX_ROWS).presence
    end

    # A charge by the day moves with the length of the period
    def days
      counted = @window.days
      counted if rule&.formula.to_s.match?(/@end_date\s*-\s*@start_date/) && counted[:before] != counted[:after]
    end

    # A rule that shares out the master fund's entries has its cause there
    def master_fund
      master = @facts.fund.master_fund
      return nil unless master && rule&.rule_type.to_s.include?("MasterFund") && Pundit.policy_scope(@user, Fund).exists?(id: master.id)

      { fund: master.name, fund_id: master.id, view_link: "/funds/#{master.id}", figure: @name,
        next: "Trace this figure in the master fund for the period ending #{@window.after.last.iso8601}, or use compare_feeder_with_master" }
    end

    def edited_fields(audit, owner)
      changes = audit.audited_changes.to_h
      before, after = changes.delete("json_fields")
      fields = changes.to_h { |field, values| [field, Array(values)] }
      (before.to_h.keys | after.to_h.keys).each { |key| fields[key] = [before.to_h[key], after.to_h[key]] } if before.is_a?(Hash) && after.is_a?(Hash)
      fields.filter_map do |field, (was, now)|
        next if was == now || !rule.formula.to_s.match?(/\b#{Regexp.escape(field)}\b/)

        owner.merge(detail: RunFacts.words(field.delete_suffix("_cents")), before: value(field, was), after: value(field, now), edited_on: @facts.date(audit.created_at))
      end
    end

    def value(field, raw) = field.end_with?("_cents") ? @facts.money(raw) : raw.to_s.truncate(40).presence || "blank"

    # ── Entries ──────────────────────────────────────────────────────────────

    # Entries of this name that no formula wrote: uploaded or typed ones, and fund-level ones a rule shares out
    # Both periods, as an upload that was there before and is missing now moves a figure just as much.
    def uploaded_entries
      { in_later_period: people_entries(@window.dates), in_earlier_period: @added ? nil : people_entries(@window.before) }.compact.presence
    end

    def people_entries(dates)
      rows = entries.optimizer_hints(BY_NAME).where(name: @name, reporting_date: dates, cumulative: false)
      # A name no formula of this run writes is all input, whoever made the entries
      # and a rule that shares fund-level entries out among the folios has those as its source, whoever made them
      rows = rows.where(fund_formula_id: nil) if rule && !shares_out?
      rows = rows.where(capital_commitment_id: nil) if shares_out?
      count, total = rows.pick(Arel.sql("COUNT(*)"), Arel.sql("SUM(amount_cents)"))
      return nil if count.to_i.zero?

      largest = rows.reorder(Arel.sql("ABS(amount_cents) DESC")).limit(MAX_ROWS)
      { count:, total: @facts.money(total), largest: largest.map { |entry| entry_ref(entry).merge(amount: @facts.money(entry.amount_cents)) } }
    end

    def shares_out? = rule&.rule_type.to_s.start_with?("AllocateAccountEntry")

    def entries
      Pundit.policy_scope(@user, AccountEntry).where(fund_id: @facts.fund.id)
            .select(:id, :name, :folio_id, :parent_name, :reporting_date, :amount_cents, :allocation_run_id, :import_upload_id, :created_at)
    end

    def entry_ref(entry)
      { name: entry.name, folio: entry.folio_id.presence || "whole fund", for: entry.parent_name.presence, date: @facts.date(entry.reporting_date),
        entered_by: entered_by(entry), entered_on: @facts.date(entry.created_at), view_link: "/account_entries/#{entry.id}" }.compact
    end

    def entered_by(entry)
      return "an allocation run" if entry.allocation_run_id

      entry.import_upload_id ? "an upload" : "a person, or an earlier run"
    end

    # ── Records the rule reads ───────────────────────────────────────────────

    def records_read
      return nil unless rule

      kinds = RecordKinds.read_by(rule.formula)
      # A figure kept for each investment moves with what was bought and sold, whatever its rule's text names
      kinds |= RecordKinds::ALL.select { |kind| kind.model == "PortfolioInvestment" } if companies
      kinds.filter_map { |kind| kind_found(kind) }.presence
    end

    def kind_found(kind)
      amount = amount_sql(kind)
      rows = scope(kind)
      new_rows = rows.where(kind.date => @window.dates)
      # Dated before the earlier period ended, and entered only after its run: the earlier figure did not have them
      late = @window.before_run_at && @window.after_run_at ? rows.where(kind.date => ..@window.before.last, created_at: @window.before_run_at..@window.after_run_at) : rows.none
      # A rule that counts only its own period no longer has what the earlier one had
      dropped = rule.formula.to_s.include?(MoveInputs::OPENING) && !@added ? rows.where(kind.date => @window.before) : rows.none
      edited = edited_records(kind, rows)
      found = { edited_between_the_runs: edited, dated_between: group(kind, new_rows, amount), entered_late: group(kind, late, amount), counted_in_the_earlier_period_only: group(kind, dropped, amount) }.compact
      found.any? ? { what: kind.what, adds_up: kind.amounts_in(rule.formula).map { |column| RunFacts.words(column.delete_suffix("_cents")) }, **found } : nil
    end

    # Records of earlier days whose amount a person changed after the earlier run
    def edited_records(kind, rows)
      return nil unless @window.before_run_at && kind.klass.respond_to?(:auditing_enabled)

      ids = rows.where(kind.date => ..@window.after.last).where(kind.klass.arel_table[:updated_at].gt(@window.before_run_at)).limit(MAX_PEERS).pluck(:id)
      columns = kind.amounts_in(rule.formula)
      @window.edits_between(kind.model, ids).flat_map do |audit|
        audit.audited_changes.to_h.slice(*columns).map do |column, (was, now)|
          { detail: RunFacts.words(column.delete_suffix("_cents")), before: shown(kind, was), after: shown(kind, now), edited_on: @facts.date(audit.created_at), view_link: "/#{kind.path}/#{audit.auditable_id}" }
        end
      end.first(MAX_ROWS).presence
    end

    def scope(kind)
      rows = Pundit.policy_scope(@user, kind.klass).unscope(:order)
      # A rate belongs to the firm; every other record to the fund
      kind.klass.column_names.include?("fund_id") ? rows.where(fund_id: @facts.fund.id) : rows.where(entity_id: @facts.fund.entity_id)
    end

    # The columns the rule adds up, quoted by the connection; the names are columns of the table (Kind#amounts_in)
    def amount_sql(kind)
      table = kind.klass.quoted_table_name
      kind.amounts_in(rule.formula).map { |column| "COALESCE(#{table}.#{kind.klass.connection.quote_column_name(column)}, 0)" }.join(" + ")
    end

    def group(kind, rows, amount)
      count, total = rows.pick(Arel.sql("COUNT(*)"), Arel.sql("SUM(#{amount})"))
      return nil if count.to_i.zero?

      peers = rows.reorder(Arel.sql("ABS(#{amount}) DESC")).limit(MAX_PEERS).pluck(:id, kind.date, Arel.sql(amount), kind.folio || Arel.sql("NULL"), :created_at)
      usual = usual_rate(peers)
      { count:, total: (shown(kind, total) unless kind.model == "ExchangeRate"),
        largest: peers.first(MAX_ROWS).map { |row| described(kind, row, total.to_d, usual) } }.compact
    end

    def described(kind, row, total, usual)
      id, date, cents, commitment_id, created_at = row
      times = usual&.positive? && rate(commitment_id, cents) ? (rate(commitment_id, cents) / usual).round : nil
      { folio: commitment_id && @facts.folio_ref(commitment_id)[:folio], date: @facts.date(date), amount: shown(kind, cents), entered_on: @facts.date(created_at),
        view_link: "/#{kind.path}/#{id}", part_of: part_of(kind, id),
        out_of_line: times && times >= OUT_OF_LINE ? "#{times} times the usual size for the folio's commitment" : nil,
        made_of: RecordLines.new(@facts, entries, kind, id).call(whole: total) }.compact
    end

    # The call or distribution this record is one investor's share of
    def part_of(kind, id)
      return nil unless kind.part_of

      association, column = kind.part_of
      whole = kind.klass.find_by(id:)&.public_send(association)
      whole && { name: whole.public_send(column), view_link: "/#{association.to_s.pluralize}/#{whole.id}" }
    end

    # Amount for each unit of commitment: what makes folios of different size comparable
    def rate(commitment_id, cents)
      committed = @facts.folios[commitment_id]&.committed_cents.to_d
      cents.to_d.abs / committed if committed.positive?
    end

    def usual_rate(peers)
      rates = peers.filter_map { |row| rate(row[3], row[2]) }.reject(&:zero?).sort
      rates[rates.size / 2] if rates.size >= DeepChecks::MIN_PEERS
    end

    def shown(kind, number)
      return nil if number.nil?
      return @facts.money(number) if kind.money

      ActiveSupport::NumberHelper.number_to_rounded(number, precision: 6, strip_insignificant_zeros: true, delimiter: ",")
    end
  end
end
