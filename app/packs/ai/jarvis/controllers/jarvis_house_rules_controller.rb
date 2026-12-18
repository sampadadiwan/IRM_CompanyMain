# frozen_string_literal: true

# Settings › Jarvis house rules: the firm's amount style, spoken decimals, English switch and preferences for Jarvis (voice)
# (openspec/changes/add-jarvis-console, design card ⑨). One record per firm, always the signed-in admin's own firm's: there is no id
# in the URL and the params can never name a firm (X113). A change applies from the next Jarvis session.
#
#   GET   /jarvis_house_rules/edit   edit    H106
#   PATCH /jarvis_house_rules        update  H106, E130, X109–X111, X112–X114
class JarvisHouseRulesController < ApplicationController
  SAVED = "House rules saved. They apply from the next Jarvis session."

  before_action :set_rule

  def edit
    authorize @rule
    @bread_crumbs = { Settings: nil, 'Jarvis house rules': nil }
    load_history
  end

  def update
    authorize @rule
    @rule.assign_attributes(rule_params.merge(updated_by: current_user))
    if save_rule
      redirect_to edit_jarvis_house_rules_path, notice: SAVED
    else
      @bread_crumbs = { Settings: nil, 'Jarvis house rules': nil }
      load_history
      render :edit, status: :unprocessable_content
    end
  end

  private

  def set_rule
    @rule = JarvisHouseRule.for(current_user.entity)
  end

  # The first save of a firm: two admins saving at once both build a new record; the unique entity_id lets one win and the other
  # saves over it (lld Transactions). A first save is version 1 (a created-then-updated record would start at 2).
  def save_rule
    @rule.save
  rescue ActiveRecord::RecordNotUnique
    existing = JarvisHouseRule.find_by!(entity_id: current_user.entity_id)
    existing.assign_attributes(rule_params.merge(updated_by: current_user))
    @rule = existing
    @rule.save
  end

  # Only these fields (the briefing switches are add-jarvis-wow D64); entity_id, updated_by and the version are never the browser's to set (X113)
  def rule_params
    params.require(:jarvis_house_rule).permit(:amount_style, :spoken_decimals, :answer_in_english, :preferences_text, :briefing_large_amount, briefing_kinds: [])
  end

  # The record's last 20 saves, newest first, with who made them (one query + the users)
  def load_history
    @audits = @rule.persisted? ? @rule.audits.includes(:user).reorder(id: :desc).limit(20).to_a : []
  end
end
