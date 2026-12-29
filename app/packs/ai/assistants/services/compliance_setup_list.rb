# frozen_string_literal: true

# What has the firm entered in Compliance › Setup, who changed it last, and what is still missing? (get_compliance_setup)
#
# A figure entered there is typed by a person and does not follow the books: a running-costs check passes or fails on the typed figure. So each one is
# given with the day it was entered, for the assistant to say so and to compare with the ledger.
class ComplianceSetupList
  # Changes read back through; a setup is edited a few times a year
  MAX_CHANGES = 100

  # Is this input entered for this fund?
  def self.filled?(setup, input, fund)
    case input["type"]
    when "fund_figure" then !setup.fund_figure(input["key"], fund).nil?
    when "investor_group" then setup.group_categories(input["key"]).present?
    when "document" then setup.document_mapping(input["key"]).present?
    else true
    end
  end

  def initialize(user:, fund_ids: nil)
    @user = user
    @funds = ComplianceFunds.new(user, fund_ids)
  end

  def call
    return { error: @funds.error } if @funds.error

    setup = @funds.setup
    { compliance_owner: setup.owner&.full_name || "nobody", runs_every_night: setup.monitoring_enabled, inputs: inputs, you_can_change_it: ComplianceAccess.editor?(@user), not_monitored: @funds.not_monitored,
      reminder: "These are typed in or chosen by a person and do not follow the books. A change is tested at the next run.", view_link: "/compliance/setup" }.compact
  end

  private

  def inputs
    reader = ComplianceInputs.new(@user.entity, setup: @funds.setup, fund_packs: @funds.packs)
    reader.inputs.map do |input|
      { input: input.label, used_by: input.packs, optional: (true if input.optional), **value(input), checks_that_need_it: reader.blocked_checks_count([input.key]) }.compact
    end
  end

  def value(input)
    setup = @funds.setup
    case input.type
    when "fund_figure" then figures(input)
    when "investor_group" then { investor_categories: setup.group_categories(input.key) || "not chosen", **(input.mapped ? changed(input.key) : {}) }
    when "document"
      document = setup.document_mapping(input.key)
      { document_found_by: document ? document.slice("tag", "name", "folder").compact_blank : "not chosen", **(document ? changed(input.key) : {}) }
    else {}
    end
  end

  # One figure for each fund whose rules read it
  def figures(input)
    funds = @funds.packs.select { |pack| pack.compliance_pack_version&.inputs&.any? { |row| row["key"] == input.key } }.map(&:fund).uniq(&:id)
    rows = funds.map do |fund|
      typed = @funds.setup.fund_figure(input.key, fund)
      { fund: fund.name, entered: typed.nil? ? "not entered" : ComplianceFormat.amount(typed, fund.currency.presence || "INR"), **(typed.nil? ? {} : changed(input.key, fund.id.to_s)) }
    end
    { for_each_fund: rows }
  end

  # The last change of one entry, from the setup's own history. Without one it still stands as it was first entered
  def changed(key, fund_id = nil)
    found = history.find do |audit|
      was, now = audit.audited_changes["input_mappings"]
      [was, now].map { |side| entry(side, key, fund_id) }.uniq.size > 1
    end
    return { changed_on: found.created_at.to_date, changed_by: found.user.try(:full_name) }.compact if found

    { entered_on: @funds.setup.created_at&.to_date }.compact
  end

  def entry(side, key, fund_id)
    side = JSON.parse(side) if side.is_a?(String) && side.present?
    value = side.is_a?(Hash) ? side[key] : nil
    fund_id && value.is_a?(Hash) ? value[fund_id]&.to_d : value
  end

  def history
    @history ||= if @funds.setup.persisted?
                   @funds.setup.audits.includes(:user).reorder(id: :desc).limit(MAX_CHANGES).select { |audit| audit.audited_changes["input_mappings"].is_a?(Array) }
                 else
                   []
                 end
  end
end
