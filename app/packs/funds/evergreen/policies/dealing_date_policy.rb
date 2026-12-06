# Dealing dates are GP-only: fund users see them; fund update rights confirm, undo, close and settle.
# Worked examples H17, H21, E33, X18 — openspec/changes/open-ended-funds/design.md#worked-examples
class DealingDatePolicy < EvergreenBasePolicy
  # Dealing days are GP-only (show? above refuses investors), but without its own Scope this inherited
  # FundBasePolicy's, whose investor branch lists every dealing day of a fund the LP invests in.
  # X13, E24 — add-support-assistant-coverage, card ⑤
  class Scope < FundBasePolicy::Scope
    def resolve
      # X13 — the investor persona and RMs (investor-side) are never listed dealing days
      return scope.none if user.curr_role_investor? || user.has_cached_role?(:rm)

      # E24 — the fund team's list is unchanged
      super
    end
  end

  def show?
    entity_enabled? && fund_employee?(:read)
  end

  def confirm?
    update? && record.open?
  end

  def undo?
    update? && record.confirmed?
  end

  def close?
    update? && record.confirmed?
  end

  # § Dealing-date documents: anyone who can settle generates; only approvers approve & send
  def generate_documents?
    update? && record.confirmed?
  end

  def approve_documents?
    generate_documents? && approver?
  end
end
