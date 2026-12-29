# frozen_string_literal: true

# A firm's Jarvis review templates (owner, Dec 19, 2026): one JSON document, a template per review kind (JarvisHouseRule#review_templates)
class AddReviewTemplatesToJarvisHouseRules < ActiveRecord::Migration[8.1]
  def change
    add_column :jarvis_house_rules, :review_templates, :json
  end
end
