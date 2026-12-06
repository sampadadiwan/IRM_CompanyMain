# Fixture: a commitment's unfunded amount
class CapitalCommitment
  # What is still to be called: the commitment less what has been called
  def unfunded_amount
    committed_amount - call_amount
  end

  def self.overdue
    []
  end
end
