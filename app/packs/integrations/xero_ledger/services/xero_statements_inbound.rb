# ① From Xero for a fund without the ledger (openspec/changes/xero-statements-funds D4–D7): each closed month's
# movement of the From Xero accounts becomes fund-level account entries, one per entry type + name, dated the
# month end, under the mapping rule the account is mapped to — so the financial statements pick them up through
# that rule like any uploaded entry. Xero's figures are in the statement account's natural sign; an account that
# flips its sign gets the entry flipped too, so the statement shows Xero's figure.
#   exact-name rule  → entry type + name of the rule (several Xero accounts on it are added into one entry)
#   any-name rule    → the rule's entry type + the Xero account's name (one entry per Xero account)
#   balancing rule   → optional: one entry that balances the month (assets/expenses one side, the rest the other)
# Every entry written is linked (IntegrationRecordLink, external type "AccountEntry <YYYY-MM>", external id the
# entry type + name) so a corrected month replaces exactly those entries — updated in place, added or removed —
# and never touches an entry someone made. Refused, that month alone (D6):
#   - entries made in CapHive already feed the same rule that month (it would count twice)
#   - the month is inside locked statements and something would change
#   - an any-name rule would write a name another rule of the type claims (the statements would route it elsewhere)
#   - the entry key is reported as a running total (the statements would read only those rows)
# Worked examples H4, H5, E3–E7, X7–X11, X13.
class XeroStatementsInbound < XeroLedgerInbound
  CLEARING_NAME = "Xero clearing".freeze

  def self.link_type(month) = "AccountEntry #{month.strftime('%Y-%m')}"

  # The entry type + name a mapped account's figure is written under
  def self.entry_key(mapping, rule)
    [rule.entry_type, rule.any_name? ? mapping.name.to_s.strip.squeeze(" ").first(125).presence || mapping.label.first(125) : rule.name]
  end

  def self.clearing_key(rule) = [rule.entry_type, rule.any_name? ? CLEARING_NAME : rule.name]

  # @return [Hash] written:, skipped:, failed:, errors: [String]
  def call(months)
    out = { written: 0, skipped: 0, failed: 0, errors: [] }
    mappings = IntegrationAccountMapping.inbound.where(integration_connection_id: @connection.id, target_type: "FinancialStatementMappingRule").to_a
    return out if mappings.empty? || months.empty?

    load_rules(mappings)
    clearing = clearing_rule
    if clearing == :invalid
      out[:failed] += 1
      out[:errors] << "The balancing rule is no longer one of #{@fund.name}'s rules: choose it again on the Mapping tab"
      return out
    end
    usable = mappings.select { |m| @rules[m.target_id] }
    (mappings - usable).each do |m|
      out[:failed] += 1
      out[:errors] << "#{m.label}: its mapping rule was removed or now excludes its entries; map it again on the Mapping tab"
    end
    return out if usable.empty?

    figures = monthly_figures(usable, months)
    months.each do |month|
      result = sync_month(month, usable, figures, clearing)
      if result.is_a?(String)
        out[:failed] += 1
        out[:errors] << "#{I18n.l(month, format: '%b %Y')}: #{result}"
      else
        out[result == :unchanged ? :skipped : :written] += 1
      end
    end
    out
  end

  # ④ — { entry key => cents as stored } of the entries this connection wrote for the month (still there)
  def booked(month)
    links = month_links(month)
    AccountEntry.where(id: links.map(&:local_id), fund_id: @fund.id, capital_commitment_id: nil).pluck(:id, :amount_cents).to_h
                .then { |amounts| links.to_h { |link| [JSON.parse(link.external_id), amounts.fetch(link.local_id, 0).to_d] } }
  end

  # ④ — the rules the mappings point at (the Reconcile tab reads them too)
  def load_rules(mappings)
    ids = mappings.map(&:target_id) + [@connection.settings_hash["clearing_rule_id"]].compact.map(&:to_i)
    @rules = FinancialStatementMappingRule.where(fund_id: @fund.id, id: ids, excluded: false).where.not(financial_statement_account_id: nil)
                                          .includes(:account).index_by(&:id)
    # Exact names claimed per entry type: an any-name rule must never write one of them (E6)
    @exact = FinancialStatementMappingRule.where(fund_id: @fund.id).where.not(name: "").pluck(:entry_type, :name)
                                          .to_set { |type, name| [type, name] }
    @rules
  end

  private

  def clearing_rule
    id = @connection.settings_hash["clearing_rule_id"]
    return nil if id.blank?

    @rules[id.to_i] || :invalid
  end

  # { entry key => { cents: raw cents to store, labels: [Xero account labels] } } for one month, or an error
  def wanted(month, mappings, figures, clearing)
    lines = {}
    natural = Hash.new(0.to_d)
    mappings.each do |mapping|
      amount = figures.dig(mapping.external_id, month).to_d
      next if amount.zero?

      rule = @rules[mapping.target_id]
      key = self.class.entry_key(mapping, rule)
      return "#{key.join(' · ')} has a rule of its own, so the statements wouldn't put #{mapping.label} where it is mapped; map it to that rule" if rule.any_name? && @exact.include?(key)

      line = lines[key] ||= { rule:, natural: 0.to_d, labels: [] }
      line[:natural] += (amount * 100).round(2)
      line[:labels] << mapping.label
      natural[rule.account.account_type] += (amount * 100).round(2)
    end
    if clearing && lines.any?
      key = self.class.clearing_key(clearing)
      return "#{key.join(' · ')} has a rule of its own; choose that rule as the balancing rule" if clearing.any_name? && @exact.include?(key)

      add_clearing(lines, natural, clearing)
    end
    lines.transform_values { |l| l.merge(cents: (l[:rule].account.flip_sign ? -l[:natural] : l[:natural])) }
         .reject { |_, l| l[:cents].abs < 1 }
  end

  def add_clearing(lines, natural, clearing)
    imbalance = natural.sum { |type, cents| FundLedgerLegs::DEBIT_TYPES.include?(type) ? cents : -cents }
    cents = FundLedgerLegs::DEBIT_TYPES.include?(clearing.account.account_type) ? -imbalance : imbalance
    lines[self.class.clearing_key(clearing)] = { rule: clearing, natural: cents.round(2), labels: ["balancing entry"] }
  end

  def month_links(month)
    IntegrationRecordLink.where(integration_connection_id: @connection.id, local_type: "AccountEntry", external_type: self.class.link_type(month)).to_a
  end

  def sync_month(month, mappings, figures, clearing)
    want = wanted(month, mappings, figures, clearing)
    return want if want.is_a?(String)

    links = month_links(month).index_by { |l| JSON.parse(l.external_id) }
    entries = AccountEntry.where(id: links.values.map(&:local_id), fund_id: @fund.id, capital_commitment_id: nil).index_by(&:id)
    conflict = conflict_for(month, want, entries.keys)
    return conflict if conflict

    changes = (want.keys | links.keys).reject { |key| same?(entries[links[key]&.local_id], key, want[key], month) }
    return :unchanged if changes.empty?

    locked = FinancialStatement.locked.where(fund_id: @fund.id).where(end_date: month.end_of_month..).order(:end_date).first
    return "#{@fund.name}'s statements for #{locked.period_label} are locked; unlock them to bring Xero's change in" if locked

    write!(month, changes, want, links, entries)
    :written
  rescue ActiveRecord::RecordInvalid => e
    e.record.errors.full_messages.to_sentence
  end

  # The entry written for key is still what the month wants (a link whose entry is gone and isn't wanted: nothing to do)
  def same?(entry, key, line, month)
    return entry.nil? if line.nil?

    entry.present? && entry.amount_cents.to_d == line[:cents] && entry.reporting_date == month.end_of_month &&
      [entry.entry_type, entry.name] == key && !entry.cumulative
  end

  # D6 — entries someone made in CapHive that feed one of the month's rules: Xero's would be counted twice
  def conflict_for(month, want, own_ids)
    want.values.map { |l| l[:rule] }.uniq.each do |rule|
      scope = AccountEntry.where(fund_id: @fund.id, capital_commitment_id: nil, entry_type: rule.entry_type,
                                 reporting_date: month..month.end_of_month)
      scope = rule.any_name? ? scope.where.not(name: @exact.select { |t, _| t == rule.entry_type }.map(&:last)) : scope.where(name: rule.name)
      scope = scope.where.not(id: own_ids) if own_ids.any?
      next unless scope.exists?

      return "#{rule.key_label} already has entries made in CapHive for this month, so Xero's figure would be counted twice. " \
             "Remove them, or map the Xero account to another rule"
    end
    running_total_for(want.keys)
  end

  # X13 — a key reported as a running total: the statements read only its running-total rows, so Xero's monthly
  # movements would be ignored silently
  def running_total_for(keys)
    key = keys.find { |type, name| AccountEntry.exists?(fund_id: @fund.id, capital_commitment_id: nil, entry_type: type, name:, cumulative: true) }
    return unless key

    "#{key.join(' · ')} is reported as a running total in CapHive, and Xero sends monthly movements; map the Xero account to a rule for movements"
  end

  def write!(month, changes, want, links, entries)
    AccountEntry.transaction do
      changes.each do |key|
        link = links[key]
        entry = link && entries[link.local_id]
        line = want[key]
        next remove!(link, entry) unless line

        if entry && entry.reporting_date == month.end_of_month
          entry.update!(entry_type: key[0], name: key[1], amount_cents: line[:cents], cumulative: false, notes: notes(month, line))
        else
          entry&.destroy!
          fresh = AccountEntry.create!(entity_id: @fund.entity_id, fund: @fund, reporting_date: month.end_of_month, entry_type: key[0], name: key[1],
                                       amount_cents: line[:cents], cumulative: false, rule_for: "accounting", notes: notes(month, line))
          if link
            link.update!(local: fresh, last_synced_at: Time.current)
          else
            IntegrationRecordLink.link!(@connection, fresh, external_type: self.class.link_type(month), external_id: key.to_json, origin: "external")
          end
        end
      end
    end
  end

  def remove!(link, entry)
    entry&.destroy!
    link.destroy!
  end

  def notes(month, line)
    "From Xero · #{I18n.l(month, format: '%b %Y')} · #{line[:labels].join(', ')} (#{@connection.name})".first(1000)
  end
end
