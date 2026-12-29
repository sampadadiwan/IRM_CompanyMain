# frozen_string_literal: true

# What the views of check_fund_formulas read of one fund: its rules, finished runs, investors, unit classes, and what was typed and written for a
# period.
#
# account_entries is the largest table (a fund can have over a million rows in it), so:
#   - which names and types a fund uses, and when each was last used, comes from one skip along an index: a row for each name, not for each entry
#   - what people typed for the fund is found from those names through the index that starts with the investor, which is empty for the fund's own
#     entries, and only for a period or the last PERIODS_BACK of them. What that leaves out is said (typed_before_words)
#   - what a run wrote is read for one period. Amounts are added up in SQL; no row and no wide column is loaded
# The number of queries does not grow with rules or investors. Nothing is written and no rule is evaluated.
class FormulaCheckData
  include FundMoneyReading

  Refused = FundMoneyReading::Refused
  Period = Struct.new(:from, :to, :run_ids, :locked, :touched_at) do
    def dates = from..to
  end
  Run = Struct.new(:id, :from, :to, :status, :locked, :touched_at, :created_at, :rule_for, :tags)
  Folio = Struct.new(:id, :investor_id, :investor, :folio_id, :unit_class, :joined, :cents, :share)
  # late: a rule shares its type, and no investor has a share of it
  Typed = Struct.new(:type, :name, :times, :last, :cents, :late)
  Known = Struct.new(:typed, :last)

  # A person's entries: uploaded, typed, or posted by a screen
  NOT_GENERATED = [false, nil].freeze
  MAX_RUNS = 400
  # Fund-level lines that are how something stands on a day, not a cost or income to share out. "Legal Fees Paid" is a cost
  STANDING = /\bbalances?\b|bank statement|cash in hand|\bnav\b|net (?:current )?assets|(?:opening|closing) (?:capital|value)/i
  PERIOD_NAME = /\A(?:quarterly|ytd|year to date|since inception)\s+/i
  PERIODS_BACK = 8
  # Runs whose limits (tags, accounting or reporting) say which rules run together
  RECENT_RUNS = 40
  # Names nobody makes that are looked up in the ledger one by one
  MAX_KNOWN = 40
  MAX_TYPED = 5_000

  # MySQL's own choice is an index on `generated` and dates, which reads the whole of a large fund. SQLite takes these for a comment
  BY_FUND_NAME = "INDEX(account_entries idx_ae_cc_name_date)"
  BY_RUN = "INDEX(account_entries index_account_entries_on_allocation_run_id)"
  BY_DAY = "INDEX(account_entries idx_ae_report_fund_cumulative_date)"

  attr_reader :fund, :user

  def initialize(user:, fund:)
    @user = user
    @fund = fund
    @fund_id = fund.id
  end

  public :visible, :date, :today

  def money(cents) = super(cents, fund.currency)
  # An amount worth a word
  def money_or_nil(cents) = (money(cents) if cents.to_d.round.nonzero?)

  # ---- Rules -------------------------------------------------------------------------------------------------------------------------------

  def book
    @book ||= FormulaRuleBook.new(records, written: written.group_by(&:first).transform_values { |rows| rows.filter_map(&:second) }, limits: run_limits)
  end

  # In run order. The id settles nothing in a run: it only keeps this list steady
  def records
    @records ||= visible(FundFormula).where(fund_id: fund.id).unscope(:order).order(:sequence, :id).limit(FormulaRuleBook::MAX_RULES).select(*FormulaRule::COLUMNS).to_a
                                     .each { |record| record.association(:fund).target = fund }
  end

  def rules_in_all = records.size < FormulaRuleBook::MAX_RULES ? records.size : visible(FundFormula).where(fund_id: fund.id).count

  # "84 rules" says little: most of them only write up what the others worked out
  # @return [Hash] { accounting: 14, reporting: 70 }
  def rules_by_kind
    @rules_by_kind ||= visible(FundFormula).where(fund_id: fund.id).unscope(:order).group(:rule_for).count.transform_keys { |kind| kind.to_s.downcase.presence || "neither" }.symbolize_keys
  end

  # ---- Runs and periods --------------------------------------------------------------------------------------------------------------------

  # The fund's allocation runs, the newest first; those made for the financial statements alone are not a period's allocation
  def runs
    @runs ||= AllocationReview::RunFacts.without_statements(AllocationRun.where(fund_id: fund.id, run_allocations: true)).order(id: :desc).limit(MAX_RUNS)
                                        .pluck(:id, :start_date, :end_date, :status, :locked, :updated_at, :created_at, :rule_for, :tag_list).map { |values| Run.new(*values) }
  end

  # How the fund's recent runs were limited: [accounting or reporting, tags], nil for no limit. Empty when nothing has been run
  def run_limits = runs.first(RECENT_RUNS).map { |run| limit_of(run) }.uniq
  def limit_of(run) = [run.rule_for.presence, run.tags.presence]

  # Finished periods, the newest first. A period made by several runs, one for each tag, is one period
  def periods
    @periods ||= runs.select { |run| run.status == "Success" && run.from && run.to }.group_by { |run| [run.from, run.to] }
                     .map { |(from, to), made| Period.new(from, to, made.map(&:id), made.any?(&:locked), made.map(&:touched_at).max) }
                     .sort_by { |period| [-period.to.jd, period.from.jd] }
  end

  def last_period = periods.first

  # The finished period ending on a day, or the last one
  def period(ending = nil)
    return last_period || raise(Refused, "No allocation run has finished for this fund, so there are no entries to check. Use view health for the rules, or inputs for what a run needs.") if ending.nil?

    periods.find { |found| found.to == ending } || raise(Refused, "No finished allocation run ends on #{date(ending)}. The last one ends on #{last_period ? date(last_period.to) : 'no day: none has finished'}.")
  end

  # The period a run would be made for next: as long as the last one, a month or a quarter
  def next_period(ending = nil)
    return Period.new(start_for(ending), ending, [], false) if ending

    @next_period ||= begin
      from = last_period ? last_period.to + 1 : today.beginning_of_quarter
      months = last_period ? ((last_period.to - last_period.from).to_i / 30.0).round.clamp(1, 12) : 3
      Period.new(from, months == 3 ? from.end_of_quarter : (from + (months - 1).months).end_of_month, [], false)
    end
  end

  def period_words(dates) = "#{date(dates.first)} to #{date(dates.last)}"

  # ---- Investors and classes ---------------------------------------------------------------------------------------------------------------

  def folios
    @folios ||= visible(CapitalCommitment).where(fund_id: fund.id).unscope(:order).order(:investor_name, :id)
                                          .pluck(:id, :investor_id, :investor_name, :folio_id, :unit_type, :commitment_date, :committed_amount_cents, :percentage)
                                          .map { |values| Folio.new(*values) }
  end

  # Checks of "did it reach everyone" mean something only to a user who may see everyone
  def every_investor_seen? = CapitalCommitment.where(fund_id: fund.id).count == folios.size

  # The setting that limits runs to a few test investors
  def test_list = @test_list ||= fund.custom_fields[:sample_commitment_ids_for_allocation].to_s.split(",").map { |id| id.strip.to_i }.reject(&:zero?)

  # Whom the engine takes for a run ending on a day (FundFormula#commitments)
  def folios_in(period)
    return folios.select { |folio| test_list.include?(folio.id) } if test_list.any?

    folios.select { |folio| folio.joined && folio.joined <= period.to }
  end

  # { class name => [fee, carry, the sponsor's own] }
  def classes
    @classes ||= visible(FundUnitSetting).where(fund_id: fund.id).unscope(:order).pluck(:name, :management_fee, :carry, :gp_units).to_h { |name, *rates| [name, rates] }
  end

  # [folio id, day, cents] of what raised or lowered a commitment after it was made
  def commitment_changes
    @commitment_changes ||= visible(CommitmentAdjustment).where(fund_id: fund.id, adjustment_type: CommitmentAdjustmentShared::ADJUST_COMMITMENT_TYPES).where.not(as_of: nil)
                                                         .unscope(:order).order(:as_of).pluck(:capital_commitment_id, :as_of, :amount_cents)
  end

  # ---- Entries -----------------------------------------------------------------------------------------------------------------------------

  def entries(dates) = AccountEntry.where(fund_id: fund.id, reporting_date: dates, deleted_at: nil).unscope(:order)

  # [rule id, entry name, entries] written by rules for the last period. The names only where a rule's settings do not say them, or the rule is
  # off or gone: names are not in the index, so asking for all would load every entry of the period
  def written
    return [] unless last_period

    @written ||= begin
      counts = entries(last_period.dates).where.not(fund_formula_id: nil).group(:fund_formula_id).count
      known = records.select(&:enabled).reject { |record| record.rule_type.to_s.match?(FormulaRule::SPLITS_BY_TYPE) }.map(&:id)
      unnamed = counts.keys - known
      named = unnamed.empty? ? [] : entries(last_period.dates).where(fund_formula_id: unnamed).group(:fund_formula_id, :name).count.map { |(id, name), number| [id, name, number] }
      named + counts.slice(*known).map { |id, number| [id, nil, number] }
    end
  end

  # { small letters => [as it is written, the last day it is dated] } of the entry names, or the types, in the fund's ledger. Deleted entries are
  # not left out, as testing for them would read every row
  def ledger(column)
    (@ledger ||= {})[column] ||= AccountEntry.unscoped.where(fund_id: fund.id).group(:fund_id, column).maximum(:reporting_date)
                                             .each_with_object({}) { |((_, word), last), found| found[word.to_s.downcase] = [word.to_s, [last&.to_date, found.dig(word.to_s.downcase, 1)].compact.max] if word }
  end

  # The fund's own entries that people typed: no investor, not made by a rule
  def typed_entries(dates)
    names = ledger(:name).values.select { |_, last| last && last >= dates.first }.map(&:first)
    entries(dates).optimizer_hints(BY_FUND_NAME).where(capital_commitment_id: nil, name: names, generated: NOT_GENERATED, cumulative: false)
  end

  def typed_rows(dates)
    typed_entries(dates).group(:entry_type, :name)
                        .pluck(:entry_type, :name, Arel.sql("COUNT(DISTINCT reporting_date)"), Arel.sql("MAX(reporting_date)"), Arel.sql("SUM(amount_cents)"))
                        .map { |type, name, times, last, cents| Typed.new(type.to_s, name.to_s, times, last&.to_date, cents.to_d) }
  end

  # The first day of what "typed" covers
  def typed_from = @typed_from ||= (periods.uniq(&:to).first(PERIODS_BACK).last || next_period).from
  def typed_before_words = "costs typed before #{date(typed_from)} were not looked at#{"; nor were more than #{MAX_TYPED} typed entries of the period" if @typed_cut}"

  # What people typed for the fund itself, by type and name, in the last periods
  def typed = @typed ||= typed_rows(typed_from..[today, next_period.to].max)

  # The rules in use that share out a typed line: by its name, or by its type
  def sharers(line)
    book.running.select { |rule| rule.shares_typed? && rule.name.to_s.casecmp?(rule.shares_by_type? ? line.type : line.name) }
  end

  # Costs and income typed for the fund whose type and name no rule shares, and that no rule reads either
  def unshared(lines)
    return [] if book.running.none?(&:shares_typed?)

    read = @read_words ||= book.running.flat_map { |rule| rule.reads.map { |figure| figure.name.to_s.downcase } + rule.text.strings.map(&:downcase) }.to_set
    lines.reject { |line| standing?(line) || read.include?(line.type.downcase) || read.include?(line.name.downcase) || sharers(line).any? }
  end

  def standing?(line) = [line.type, line.name].any? { |words| words.match?(STANDING) } || restated?(line)

  # "Quarterly Operating Expenses" typed beside "Operating Expenses", which a rule shares out: the same money said again for the period, not a
  # cost nobody carries. Only when the plain name is shared, so a cost kept under the period name alone is still reported
  def restated?(line)
    plain = line.name.sub(PERIOD_NAME, "")
    plain != line.name && book.running.any? { |rule| rule.shares_typed? && !rule.shares_by_type? && rule.name.to_s.casecmp?(plain) }
  end

  # What no investor has a share of in a finished period: no rule shares it, or one does and it was typed after the run
  def missed(period) = (@missed ||= {})[period.to_a] ||= unshared(typed_rows(period.dates)) + typed_late(period)

  # Names typed that were taken for balances, or for the period total of another entry, and left out of `missed`
  def left_out(period) = typed_rows(period.dates).select { |line| standing?(line) }.map(&:name).uniq

  # Names in the ledger, past the first MAX_KNOWN, that were taken for typed ones without looking
  def unlooked = @unlooked.to_i

  # Which of these names and types the ledger holds at all, and whether people typed the newest of them
  # @return [Hash{Array(Symbol, String) => Known}]
  def known(reads)
    %i[name type].flat_map do |kind|
      asked = reads.select { |read| read.kind == kind }.map { |read| read.name.to_s.downcase }.uniq
      newest(kind == :name ? :name : :entry_type, asked).map { |word, known| [[kind, word], known] }
    end.to_h
  end

  private

  # Typed or made by a rule is asked of each one's last day only: the whole history of a name can be a million rows
  def newest(column, words)
    days = ledger(column).slice(*words).values.select(&:last)
    found = days.to_h { |word, last| [word.downcase, Known.new(true, last)] }
    looked = days.first(MAX_KNOWN)
    @unlooked = @unlooked.to_i + days.size - looked.size
    return found if looked.empty?

    rows = looked.map { |word, last| entries(last).where(column => word) }.reduce(:or).group(column).pluck(column, Arel.sql("MIN(CASE WHEN account_entries.generated THEN 1 ELSE 0 END)"))
    rows.each { |word, made| found[word.to_s.downcase]&.typed = made.to_i.zero? }
    found
  end

  # A share names the entry it is a part of. Where a period's shares do not (older ones), the name has to do
  def typed_late(period)
    found = typed_entries(period.dates).where.not(amount_cents: 0).limit(MAX_TYPED).pluck(:id, :entry_type, :name, :reporting_date, :amount_cents)
    @typed_cut = true if found.size == MAX_TYPED
    lines = found
            .map { |id, type, name, day, cents| [id, Typed.new(type.to_s, name.to_s, 1, day, cents.to_d, true)] }
            .select { |_, line| !standing?(line) && sharers(line).any? }
    return [] if lines.empty?

    shares = AccountEntry.where(fund_id: fund.id, deleted_at: nil).unscope(:order).where.not(capital_commitment_id: nil)
    parents = shares.where(parent_type: "AccountEntry", parent_id: lines.map(&:first)).distinct.pluck(:parent_id).to_set
    shared, left = lines.partition { |id, _| parents.include?(id) }.map { |pairs| pairs.map(&:last) }
    return [] if left.empty?

    # A share with another parent, or none, still counts as one for a name of which no share says what it is a part of
    linked = shared.map { |line| line.name.downcase }
    unlinked = left.map(&:name).uniq.reject { |name| linked.include?(name.downcase) }
    by_name = unlinked.empty? ? [] : shares.where(name: unlinked, reporting_date: period.dates).distinct.pluck(:name).map(&:downcase)
    left.reject { |line| by_name.include?(line.name.downcase) }
  end

  def start_for(ending)
    made = runs.find { |run| run.to == ending && run.from }
    return made.from if made

    before = periods.find { |found| found.to < ending }
    before ? before.to + 1 : ending.beginning_of_quarter
  end
end
