# frozen_string_literal: true

# The words of a proposed change to a distribution, for Jarvis's card and the confirmation popup
module DistributionActionsHelper
  def distribution_action_label(proposal)
    proposal.creates? ? "Create distribution" : DistributionActionPlan::LABELS.fetch(proposal.action_key)
  end

  # The distribution it is about; for a new one, the name it will have
  def distribution_action_subject(proposal)
    proposal.creates? ? proposal.options["title"] : proposal.capital_distribution.to_s
  end
end
