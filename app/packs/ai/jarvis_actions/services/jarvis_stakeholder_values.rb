# frozen_string_literal: true

# What creating and changing a stakeholder share. The email, PAN and bank details stay on the stakeholder's page: the email decides which
# account the stakeholder is linked to, and the others are too easily misheard.
module JarvisStakeholderValues
  private

  # The firm's own list, as the form offers it
  def category
    categories.find { |known| known.casecmp?(inputs["category"].to_s) }
  end

  def categories = @categories ||= Investor.INVESTOR_CATEGORIES(user.entity).uniq

  def category_problem = ("There is no category #{inputs['category']}. Use one of: #{categories.join(', ')}." if inputs["category"] && category.nil?)
end
