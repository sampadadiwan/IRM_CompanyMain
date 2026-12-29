# Security item 16 / X6, X8: SPV screens and actions are for the staff of a firm with the SPV feature on.
module SpvFeature
  def spv_feature?
    # Investors never get these screens, whatever their firm's switches say
    user.present? && !user.curr_role_investor? && user.entity.present? && user.entity.permissions.enable_spv?
  end
end
