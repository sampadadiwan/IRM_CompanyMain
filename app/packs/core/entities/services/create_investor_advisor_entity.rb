# The advisory firm a new advisor user belongs to. Advisory firms are common across the fund companies
# on the platform, so a typed name is matched, in order, among:
#   1. known_firms - the advisory firms the adding company already works with (InvestorAdvisor.advisor_firms_for)
#   2. every "Investor Advisor" entity on the platform, whichever company added it (decided 2026-12-23)
# and only then is a new "Investor Advisor" entity created.
#
# Only "Investor Advisor" entities are ever matched. It once matched Entity.find_by(name:) of any type, so
# a name that happened to belong to another fund manager or a portfolio company put the new advisor's login
# inside that company. Keep the entity_type condition.
class CreateInvestorAdvisorEntity < Trailblazer::Operation
  step :find_or_create_entity

  def find_or_create_entity(ctx, name:, primary_email:, known_firms: Entity.none, **)
    name = name.to_s.strip
    # The company's own firm first: duplicates of a name exist from when each company got its own copy
    entity = known_firms.find_by(name:) || shared_firm(name)
    if entity.nil?
      entity = Entity.new(name:, primary_email: primary_email, entity_type: "Investor Advisor")
      unless entity.save
        ctx[:entity] = entity
        ctx[:errors] = entity.errors.full_messages.join(", ")
        return false
      end
    end
    ctx[:entity] = entity
    true
  end

  private

  # The oldest when several share the name, so every company settles on the same one
  def shared_firm(name)
    Entity.where(entity_type: "Investor Advisor", name:).order(:id).first
  end
end
