module IoHelper
  def io_magic_link(io, current_user)
    signed_id = io.signed_id(expires_in: 7.days, purpose: "shared_by_#{current_user.id}")
    subdomain = io.entity.sub_domain
    no_password_show_investment_opportunities_url(signed_id:, subdomain:, preview: true, shared_by: current_user.id)
  end

  # The five EOI stat cards' numbers - { all:, approved:, verified:, unapproved:, unverified: } - from ONE query
  # (each card ran its own COUNT, and the cards render twice on the page). Same rows each card counted:
  # the policy-scoped list, then approved / verified = true / false (NULL counts in neither, as with where).
  def eoi_stat_counts(expression_of_interests)
    # Memoized per relation for this render: both copies of the cards share the answer
    @eoi_stat_counts ||= {}
    @eoi_stat_counts[expression_of_interests.to_sql] ||= begin
      # COUNT ignores order and the (preload-only) includes, so drop them here too
      scope = policy_scope(expression_of_interests).except(:order, :includes, :preload)
      yes = ExpressionOfInterest.connection.quoted_true
      no = ExpressionOfInterest.connection.quoted_false
      counts = scope.pick(Arel.sql("COUNT(*)"),
                          Arel.sql("SUM(CASE WHEN expression_of_interests.approved = #{yes} THEN 1 ELSE 0 END)"),
                          Arel.sql("SUM(CASE WHEN expression_of_interests.verified = #{yes} THEN 1 ELSE 0 END)"),
                          Arel.sql("SUM(CASE WHEN expression_of_interests.approved = #{no} THEN 1 ELSE 0 END)"),
                          Arel.sql("SUM(CASE WHEN expression_of_interests.verified = #{no} THEN 1 ELSE 0 END)"))
      # SUM over no rows is NULL: show 0, as COUNT did
      %i[all approved verified unapproved unverified].zip(counts.map(&:to_i)).to_h
    end
  end
end
