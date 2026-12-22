# frozen_string_literal: true

# A record's private email address: for the firm's own staff who can see the record, never an investor (E22, X9).
# openspec/changes/smart-email-filing/business-rules.md#4-record-addresses--phase-3
class RecordEmailAddressPolicy < ApplicationPolicy
  def show?
    IncomingEmailPolicy.staff_may_file?(user, record.owner)
  end

  # Replacing it is open to the same people: a leaked address must be quick to stop
  def create?
    show?
  end
end
