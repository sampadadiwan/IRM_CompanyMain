# The investors a capture may go on: only those the user can see in CapHive, of the connection's firm
# (slack-capture card ⑤). An id outside that scope is refused the same way whether it exists or not.
# Worked examples H2, X11, X12, X17.
module IntegrationOwnerPicker
  LIMIT = 20

  module_function

  def scope(connection, user)
    Pundit.policy_scope!(user, Investor).where(entity_id: connection.entity_id)
  end

  # @return [[id, name], …] at most 20; a blank query gives the first 20 by name
  def search(connection, user, query)
    relation = scope(connection, user)
    relation = relation.where("investor_name LIKE ?", "%#{Investor.sanitize_sql_like(query.to_s.strip)}%") if query.to_s.strip.present?
    relation.order(:investor_name).limit(LIMIT).pluck(:id, :investor_name)
  end

  def find(connection, user, id)
    scope(connection, user).find_by(id: id.to_i)
  end

  # Case-insensitive exact name (E18)
  def exact(connection, user, name)
    scope(connection, user).where("LOWER(investor_name) = ?", name.to_s.strip.downcase).limit(2).to_a
  end
end
