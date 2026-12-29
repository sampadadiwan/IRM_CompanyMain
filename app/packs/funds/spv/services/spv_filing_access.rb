# ⑦ Who sees and edits US SPV filings: the staff of a firm with the SPV feature on (SpvPolicy), never investors or
# investor advisors, and only funds they can see. FundPolicy#show? alone is not enough: it also admits investors.
# Worked examples E12, X7, X12 — openspec/changes/us-spv-filings/business-rules.md
module SpvFilingAccess
  module_function

  # The code can be live before the tables are (a branch checkout, a deploy in progress): until then the feature is off,
  # so no menu, calendar or fund page asks for a missing table. This file sits in the spv pack, not spv_filings, because a
  # running server does not know a folder added after it started
  def ready?
    defined?(SpvFiling).present? && SpvFiling.table_exists?
  end

  def staff?(user)
    user.present? && !user.investor_advisor? && SpvPolicy.new(user, :spv).index? && ready?
  end

  # Staff of a firm that has a US SPV: decides the menu entry and the calendar source
  def viewer?(user)
    staff?(user) && us_spvs.exists?(entity_id: user.entity_id)
  end

  def fund_viewable?(user, fund)
    # The cheap test first: every fund page asks this
    fund.present? && fund.us_spv? && fund.entity_id == user&.entity_id && staff?(user) && FundPolicy.new(user, fund).show?
  end

  def fund_editable?(user, fund)
    fund_viewable?(user, fund) && FundPolicy.new(user, fund).update?
  end

  # The US SPVs of every firm; snapshots of a fund are copies and owe nothing
  def us_spvs
    Fund.where(vehicle_type: "spv", market: "us", snapshot: false)
  end

  # What scheduled jobs work through: only firms with the feature on, or just one firm
  def active_us_spvs(entity_id = nil)
    return Fund.none unless ready?

    funds = us_spvs.where(entity_id: Entity.where_permissions(:enable_spv).select(:id))
    entity_id ? funds.where(entity_id:) : funds
  end
end
