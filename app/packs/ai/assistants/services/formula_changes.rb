# frozen_string_literal: true

# View changes: what was changed in a fund's rules since a day, by whom; or how its rules differ from another fund's. The text of a rule is
# compared here and never returned.
class FormulaChanges
  MAX_ROWS = 50
  # A setting of a rule, and how it is said
  SETTINGS = { "formula" => "what it works out", "name" => "its name", "sequence" => "its place in the order", "enabled" => "switched on or off", "rule_type" => "the kind of rule", "entry_type" => "the entry type",
               "rule_for" => "accounting or reporting", "roll_up" => "its running total", "generate_ytd_qtly" => "its quarterly and yearly totals", "tag_list" => "its tags", "meta_data" => "its settings" }.freeze
  MAX_AUDITS = 500
  # AI descriptions and run times are saved to the history too, and crowd out the edits. The words are this class's own, none is a user's
  CHANGES_A_SETTING = SETTINGS.keys.map { |key| "audited_changes LIKE '%#{key}%'" }.join(" OR ").then { |any| "(#{any})" }.freeze
  COMPARED = SETTINGS.keys - %w[name sequence]
  UNTRACED = "Enable All and Disable All leave no trace in the change history, and nor does the renumbering of other rules when one is moved."

  # @param since [Date, nil] from this day on; when left out, since the last locked run was locked
  # @param other [FormulaCheckData, nil] a second fund
  def initialize(data, name: nil, since: nil, other: nil)
    @data = data
    @name = name
    @since = since
    @other = other
  end

  def call = @other ? compared : changed

  private

  attr_reader :data

  # ---- Since a day -------------------------------------------------------------------------------------------------------------------------

  def changed
    from, words = start
    rows = history(from)
    shown = rows.first(MAX_ROWS)
    { since: words, history_cut: ("only the newest #{MAX_AUDITS} records of the change history were read: there may be older changes" if @cut), overall: rows.empty? ? "no rule was added, edited or removed since then, as far as the change history shows; #{set_up_words}" : "#{rows.size} #{'change'.pluralize(rows.size)} to #{rows.pluck(:rule).uniq.size} #{'rule'.pluralize(rows.pluck(:rule).uniq.size)}",
      rows: shown, limited: (true if rows.size > shown.size), changes_total: rows.size, not_recorded: UNTRACED, who_may: "People who may edit the fund can change a rule's name, order and tags and switch it on or off; only CapHive support can change what it works out." }.compact
  end

  # When a run was locked is not stored: the last change to it is the nearest thing
  def start
    return [@since.beginning_of_day, data.date(@since)] if @since

    locked = data.periods.find(&:locked)
    return [Time.zone.at(0), "the fund was set up (no run is locked)"] unless locked

    [locked.touched_at, "the run for #{data.period_words(locked.dates)} was locked, on #{data.date(locked.touched_at)} (the last change to that run; when it was locked is not recorded)"]
  end

  # Deleted rules too: their history is all that is left of them
  def rules = @rules ||= data.visible(FundFormula.with_deleted).where(fund_id: data.fund.id).unscope(:order).pluck(:id, :name, :created_at).to_h { |id, name, made| [id, [name, made]] }

  def history(from)
    ids = @name ? rules.select { |_, (name, _)| name.to_s.casecmp?(@name) }.keys : rules.keys
    raise FundMoneyReading::Refused, "#{data.fund.name} has no rule named #{@name}." if @name && ids.empty?

    audits = Audited.audit_class.where(auditable_type: "FundFormula", auditable_id: ids).where("created_at > ?", from).unscope(:order).order(created_at: :desc, id: :desc).where("action <> 'update' OR #{CHANGES_A_SETTING}").limit(MAX_AUDITS)
                    .select(:id, :auditable_id, :action, :audited_changes, :user_id, :user_type, :created_at).to_a
    @cut = audits.size == MAX_AUDITS
    people = User.where(id: audits.map(&:user_id).uniq.compact).to_h { |user| [user.id, user.full_name] }
    audits.filter_map { |audit| history_row(audit, people) }
  end

  def history_row(audit, people)
    settings = audit.audited_changes.to_h.slice(*SETTINGS.keys)
    # A description, or the time a run took, changes no figure
    return if audit.action == "update" && settings.empty?

    { rule: rules[audit.auditable_id].first, change: change_words(audit.action, settings), what: (settings.keys.map { |key| SETTINGS[key] }.to_sentence if audit.action == "update"), changed_on: data.date(audit.created_at), changed_by: people[audit.user_id] || "not recorded",
      view_link: ("/fund_formulas/#{audit.auditable_id}" unless audit.action == "destroy") }
  end

  def change_words(action, settings)
    return { "create" => "added", "destroy" => "removed" }.fetch(action, action) unless action == "update"
    return "edited" unless settings.keys == ["enabled"]

    Array(settings["enabled"]).last ? "switched on" : "switched off"
  end

  def set_up_words
    days = rules.slice(*data.book.rules.map(&:id)).values.map { |_, made| made.to_date }.uniq.sort
    days.one? ? "all #{data.book.rules.size} were set up before that, on #{data.date(days.first)}" : "the newest was set up on #{data.date(days.last)}"
  end

  # ---- Against another fund ----------------------------------------------------------------------------------------------------------------

  # Rules are paired by name, in order; many can share one
  def compared
    raise FundMoneyReading::Refused, "Name two different funds." if @other.fund.id == data.fund.id
    raise FundMoneyReading::Refused, "since goes with one fund's own history. Two funds are compared as they stand today: leave it out." if @since

    mine, theirs = [data, @other].map { |fund| paired(fund.book.rules.select { |rule| @name.nil? || rule.name.to_s.casecmp?(@name) }) }
    raise FundMoneyReading::Refused, "Neither fund has a rule named #{@name}." if mine.empty? && theirs.empty?

    rows = (mine.keys & theirs.keys).filter_map { |key| difference(mine[key], theirs[key]) } +
           (mine.keys - theirs.keys).map { |key| only(mine[key], data) } + (theirs.keys - mine.keys).map { |key| only(theirs[key], @other) }
    shown = rows.first(MAX_ROWS)
    { compared_with: @other.fund.name, overall: compared_words(rows, mine, theirs), rules: [data, @other].to_h { |fund| [fund.fund.name, { in_all: fund.rules_in_all, **fund.rules_by_kind }] }, rows: shown, limited: (true if rows.size > shown.size), differences_total: rows.size,
      same_order: same_order?(mine, theirs), class_rates: class_words, remember: FundFormulaChecks::REMEMBER }.compact
  end

  def paired(rules)
    rules.group_by { |rule| rule.name.to_s.downcase }.flat_map { |name, same| same.each_with_index.map { |rule, index| [[name, index], rule] } }.to_h
  end

  def difference(mine, theirs)
    what = COMPARED.reject { |key| said(mine, key) == said(theirs, key) }
    { rule: mine.name, how_it_differs: "in both, not the same", what: what.map { |key| SETTINGS[key] }.to_sentence, view_link: mine.link } if what.any?
  end

  # Spaces and line breaks change nothing; nil and false are both "no"
  def said(rule, key)
    value = rule.record[key]
    value.is_a?(String) ? value.squish : (value || nil)
  end

  def only(rule, fund) = { rule: rule.name, how_it_differs: "only in #{fund.fund.name}", what: ("switched off there" unless rule.on?), view_link: rule.link }

  def compared_words(rows, mine, theirs)
    return "they are not different: the same #{mine.size} #{'rule'.pluralize(mine.size)}, word for word" if rows.empty?

    both = (mine.keys & theirs.keys).size
    # The rows of rules in both are the ones that differ; the rest are the same word for word, which their names alone do not show
    unlike = (mine.keys & theirs.keys).count { |key| difference(mine[key], theirs[key]) }
    "#{rows.size} #{'difference'.pluralize(rows.size)}; #{both} #{'rule'.pluralize(both)} by the same name in both funds, #{unlike.zero? ? 'every one' : both - unlike} the same word for word"
  end

  def same_order?(mine, theirs)
    common = mine.keys & theirs.keys
    common.size > 1 ? common == theirs.keys.select { |key| mine.key?(key) } : nil
  end

  def class_words
    mine, theirs = [data, @other].map { |fund| fund.classes.transform_values { |rates| rates.first(2).map(&:to_d) } }
    return "the same" if mine == theirs

    [data, @other].map { |fund| "#{fund.fund.name}: #{fund.classes.map { |name, (fee, carry)| "#{name} #{number(fee)}% fee, #{number(carry)}% carry" }.join('; ').presence || 'no classes'}" }.join(". ")
  end

  def number(rate) = rate.to_d.round(4).to_s("F").sub(/\.?0+\z/, "")
end
