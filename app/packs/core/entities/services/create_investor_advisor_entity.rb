# The advisory firm a new advisor user belongs to. A typed name is matched only among known_firms -
# the advisory firms the adding company already works with (InvestorAdvisor.advisor_firms_for) - and
# otherwise a new "Investor Advisor" entity is created.
#
# It used to match Entity.find_by(name:) across every company on the platform, so a name that happened
# to belong to another fund manager or a portfolio company put the new advisor's login inside that
# company. A firm the adding company has never worked with now gets its own entity, even if another
# company has one of the same name: a duplicate firm is harmless, a login in the wrong company is not.
class CreateInvestorAdvisorEntity < Trailblazer::Operation
  step :find_or_create_entity

  def find_or_create_entity(ctx, name:, primary_email:, known_firms: Entity.none, **)
    entity = known_firms.find_by(name: name.to_s.strip)
    if entity.nil?
      entity = Entity.new(name: name.to_s.strip, primary_email: primary_email, entity_type: "Investor Advisor")
      unless entity.save
        ctx[:entity] = entity
        ctx[:errors] = entity.errors.full_messages.join(", ")
        return false
      end
    end
    ctx[:entity] = entity
    true
  end
end
