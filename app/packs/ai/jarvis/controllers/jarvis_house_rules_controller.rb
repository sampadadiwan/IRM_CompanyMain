# frozen_string_literal: true

# Settings › Jarvis house rules: the firm's amount style, spoken decimals, English switch and preferences for Jarvis (voice)
# (openspec/changes/add-jarvis-console, design card ⑨). One record per firm, always the signed-in admin's own firm's: there is no id
# in the URL and the params can never name a firm (X113). A change applies from the next Jarvis session.
#
#   GET   /jarvis_house_rules/edit   edit    H106
#   PATCH /jarvis_house_rules        update  H106, E130, X109–X111, X112–X114
#   POST  /jarvis_house_rules/check_review_template   the firm's review template read by the model, shown for approval (nothing stored)
#   PATCH /jarvis_house_rules/apply_review_template   the approved template stored for one review kind (checked again here)
#   PATCH /jarvis_house_rules/reset_review_template   one review kind back to the defaults
class JarvisHouseRulesController < ApplicationController
  SAVED = "House rules saved. They apply from the next Jarvis session."
  TEMPLATE_APPLIED = "Review template applied. It shapes every review of this kind from now on."
  TEMPLATE_RESET = "Review template removed. Reviews of this kind use the defaults again."
  READ_FAILED = { "no_model" => "Jarvis can't read the template: the firm has no Gemini key set up for reviews.",
                  "model_error" => "Jarvis could not read the template just now. Try Check again." }.freeze

  before_action :set_rule

  def edit
    authorize @rule
    @bread_crumbs = { Settings: nil, 'Jarvis house rules': nil }
    load_history
    @review_kind = review_kind
  end

  # One model call (the firm's own Gemini Flash key), only on this button; the answer is checked against the catalogue before it is shown.
  # Nothing is stored: the preview carries the checked items to Apply. Rendered into the template's own frame.
  def check_review_template
    authorize @rule, :update?
    kind = review_kind
    text = params[:text].to_s.first(JarvisReviewTemplate::MAX_TEXT)
    check, error = read_template(kind, text)
    render partial: "jarvis_house_rules/review_template", locals: { rule: @rule, kind: kind, text: text, check: check, error: error }
  end

  # The items come back from the preview through the browser, so they are checked again (JarvisHouseRule#apply_review_template):
  # a crafted post can store only catalogue values
  def apply_review_template
    authorize @rule, :update?
    kind = review_kind
    items = JSON.parse(params[:items].to_s)
    @rule.apply_review_template(kind, text: params[:text], items: items, user: current_user)
    save_rule_or_alert(kind, TEMPLATE_APPLIED)
  rescue JSON::ParserError
    redirect_to edit_jarvis_house_rules_path(review_kind: kind, anchor: "review_templates"), alert: "The preview was not understood. Check the template again."
  end

  def reset_review_template
    authorize @rule, :update?
    kind = review_kind
    @rule.reset_review_template(kind, user: current_user)
    save_rule_or_alert(kind, TEMPLATE_RESET)
  end

  def update
    authorize @rule
    @rule.assign_attributes(rule_params.merge(updated_by: current_user))
    if save_rule_and_model
      redirect_to edit_jarvis_house_rules_path, notice: SAVED
    else
      @bread_crumbs = { Settings: nil, 'Jarvis house rules': nil }
      load_history
      # The page re-rendered with the refusal still shows the review templates card, which needs its kind
      @review_kind = review_kind
      render :edit, status: :unprocessable_content
    end
  end

  private

  # The deep-answer model (owner, 2026-12-19: "can be switched by the firm") is the firm's pin on its settings, the same column
  # CapHive's Admin › Entities sets. Saved with the rules or not at all: a model the firm has no key for (a crafted post) refuses both.
  def save_rule_and_model
    saved = false
    JarvisHouseRule.transaction do
      raise ActiveRecord::Rollback unless save_rule
      raise ActiveRecord::Rollback unless save_deep_model

      saved = true
    end
    saved
  end

  # Only when the form sent the field: a save without it (an older form) leaves the pin alone
  def save_deep_model
    return true unless params.fetch(:jarvis_house_rule, {}).key?(:deep_model)

    setting = current_user.entity.entity_setting
    setting.jarvis_slow_brain_model = params[:jarvis_house_rule][:deep_model]
    return true if !setting.jarvis_slow_brain_model_changed? || setting.save

    # The setting's own check ("The firm has no key for that model.") is what the admin sees
    setting.errors.full_messages.each { |message| @rule.errors.add(:base, message) }
    false
  end

  def set_rule
    @rule = JarvisHouseRule.for(current_user.entity)
  end

  # A catalogue kind or the first one: the param can only ever pick one of the catalogue's keys
  def review_kind
    kinds = JarvisReviewSettings.kinds
    kinds.include?(params[:review_kind].to_s) ? params[:review_kind].to_s : kinds.first
  end

  # @return [Array(JarvisReviewTemplate::Check, nil), Array(nil, String)] the checked items, or the words of what went wrong
  def read_template(kind, text)
    return [nil, "Write at least one rule first."] if text.strip.empty?

    [JarvisReviewTemplate.check(kind, JarvisReviewTemplateReader.call(entity: current_user.entity, kind: kind, text: text)), nil]
  rescue JarvisReviewTemplateReader::Failed => e
    [nil, READ_FAILED.fetch(e.message, READ_FAILED["model_error"])]
  end

  # A firm with no rules row yet gets one here; the rare first-save race (two admins at once) shows the alert and they apply again
  def save_rule_or_alert(kind, notice)
    path = edit_jarvis_house_rules_path(review_kind: kind, anchor: "review_templates")
    if @rule.save
      redirect_to path, notice: notice
    else
      redirect_to path, alert: @rule.errors.full_messages.to_sentence.presence || "The template could not be saved."
    end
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
