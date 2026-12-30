# The record a quick-captured task (and, in later phases, note or event) hangs off: the "linked
# record" of openspec/changes/quick-capture-notes-tasks-events/design.md, card ④ (Gatekeeper).
#
# Type and id arrive from the browser (the Quick menu's URL, the popup's chip), so they are never
# trusted: the type must be on ATTACHABLE_TYPES, the record must be inside the user's policy scope,
# and the user must be able to open it. This lookup only decides what the popup *shows*; the
# create actions keep their own policies, which are the authority on saving (design.md D2).
#
# A flat class rather than QuickCapture::Owner: every directory under app/packs is a Zeitwerk
# root, so a services/quick_capture/ folder would not be a namespace.
class QuickCaptureOwner
  # Record types Quick Capture may attach to (design.md D5). One list for the breadcrumb Quick
  # menu, the popup's chip and (phase 2) the notes list's owner filter. Add a type here and its
  # own policy's show?/update? decide who may use it.
  # Entity (the company) is linkable only as the user's own firm - see own_firm_ids.
  ATTACHABLE_TYPES = %w[
    Fund Investor CapitalCommitment CapitalCall CapitalRemittance CapitalDistribution InvestorKyc
    Deal DealInvestor PortfolioInvestment AggregatePortfolioInvestment InvestmentOpportunity
    SecondarySale Document KpiReport SideLetterObligation ComplianceDuty ComplianceRegisterItem
    Valuation Approval Entity Loan ExpressionOfInterest
  ].freeze

  # Breadcrumb records offered by the chip's "change" list: a capital call's fund, a fund's
  # investor... More than a handful means a deep trail, and the popup only needs the parents.
  TRAIL_MAX = 4

  # The record the user may see, or nil. Never raises for junk input (X3: "Kernel", "", a
  # non-numeric id, another firm's id) - the popup then falls back to "Just for me".
  def self.resolve(user, type, id)
    # Only a plain positive integer id names a record
    return nil unless id.to_s.match?(/\A\d+\z/)

    # X3 — the type must be on the allow-list (never a bare constantize of a param)
    klass = ApplicationRecord.model_class_from_param(type, allowed: ATTACHABLE_TYPES)
    return nil unless klass

    # Root cause 1 of the security review: load through the policy scope, never a bare find
    record = scope_for(user, klass).find_by(id: id.to_i)
    # E14 — a record in scope can still be one this user may not open
    record if record && openable?(user, record)
  end

  # The records of a type the user may link to: the type's own policy scope - except Entity, whose
  # scope is empty for staff and whose show? lets anyone see a company's public profile. There the
  # rule is "your own firm" (and, for a group company, its child firms) - E22, X10.
  def self.scope_for(user, klass)
    klass == Entity ? Entity.where(id: own_firm_ids(user)) : Pundit.policy_scope!(user, klass)
  end

  def self.openable?(user, record)
    record.is_a?(Entity) || Pundit.policy!(user, record).show?
  end

  # The user's firm, plus its child firms for a group company (ApplicationPolicy#users_firm?)
  def self.own_firm_ids(user)
    ids = [user.entity_id]
    ids += user.entity.child_ids if user.entity_type == "Group Company"
    ids
  end

  # H30, H31 — the contact (InvestorAccess) a note or task on `owner` is "with", or nil. Only a
  # contact of that very LP: owner was already resolved through the user's scope and policy, and
  # WithTouchPoint re-checks the pair on save (a tampered id is a validation error, not a leak).
  # X3-style junk (non-numeric, another LP's contact, no owner) resolves to nil - no contact.
  def self.resolve_touch_point(owner, id)
    return nil unless owner.is_a?(Investor) && id.to_s.match?(/\A\d+\z/)

    InvestorAccess.find_by(id: id.to_i, investor_id: owner.id)
  end

  # The breadcrumb trail ("Fund:383", "Investor:12") as records the user may see, in trail order,
  # without the page's own record (`except`) and without duplicates. E14: anything that does not
  # resolve is simply left out.
  def self.resolve_trail(user, pairs, except: nil)
    # "Type:id" - split once, so a stray colon in the id just fails the id check; junk dropped (X3)
    wanted = Array(pairs).first(TRAIL_MAX).filter_map do |pair|
      type, id = pair.to_s.split(":", 2)
      klass = ApplicationRecord.model_class_from_param(type, allowed: ATTACHABLE_TYPES)
      [klass, id.to_i] if klass && id.to_s.match?(/\A\d+\z/)
    end

    # One query per record type, not per crumb (Prosopite: a fund trail with two funds was two
    # identical queries), each through that type's policy scope
    found = wanted.group_by(&:first).each_with_object({}) do |(klass, entries), by_key|
      scope_for(user, klass).where(id: entries.map(&:last)).find_each do |record|
        by_key[[klass, record.id]] = record
      end
    end

    # Back in trail order; E14 — only what the user may open, never the page's own record
    wanted.filter_map { |key| found[key] }.uniq
          .select { |record| openable?(user, record) }
          .reject { |record| record == except }
  end
end
