# ③ State rules: CapHive's defaults and the firm's own. A change is a new row in force from a date, never an edit.
# Worked examples H5, E16, E28, X3, X4 — openspec/changes/us-spv-filings/business-rules.md
class UsStateFilingRulesController < ApplicationController
  def index
    authorize UsStateFilingRule
    # At most 54 states, all shown; the ones in force, the firm's own beating the default
    @rules = policy_scope(UsStateFilingRule).in_force_for(current_user.entity_id)
    if params[:search].present?
      term = params[:search].strip.downcase
      @rules = @rules.select { |rule| rule.state.downcase == term || UsStateFilingRule.state_name(rule.state).downcase.include?(term) }
    end
    @rules = @rules.reject(&:default?) if params[:source] == "firm"
    @rules = @rules.select(&:pending_legal_review?) if params[:source] == "pending"
    @bread_crumbs = crumbs("State rules" => nil)
  end

  def new
    base = policy_scope(UsStateFilingRule).find_by(id: params[:rule_id])
    # Starts from the rule being changed; a person re-reads the source, so no review carries over
    @us_state_filing_rule = UsStateFilingRule.new(base ? base.slice(*COPIED) : {})
    @us_state_filing_rule.assign_attributes(entity_id: owner_id, effective_from: Time.zone.today)
    authorize @us_state_filing_rule
    form_crumbs
  end

  def create
    @us_state_filing_rule = UsStateFilingRule.new(rule_params)
    # Whose rule it is comes from the user, never from a posted firm id
    @us_state_filing_rule.assign_attributes(entity_id: owner_id, created_by: current_user)
    authorize @us_state_filing_rule
    if @us_state_filing_rule.save
      # E16 — open filings move to the new rule; a default touches every firm
      SpvFilingNightlyJob.perform_later(@us_state_filing_rule.entity_id)
      redirect_to us_state_filing_rules_path, notice: "Rule saved. Filings not yet filed are being updated."
    else
      form_crumbs
      render :new, status: :unprocessable_entity
    end
  end

  # E28 — a lawyer has checked this rule
  def review
    rule = policy_scope(UsStateFilingRule).find(params[:id])
    authorize rule
    UsStateRuleReview.call(rule, current_user)
    redirect_to us_state_filing_rules_path, notice: "Legal review recorded for #{UsStateFilingRule.state_name(rule.state)}"
  end

  private

  COPIED = %w[state required days_after_sale renewal_months fee_cents fee_note late_fee_note renewal_fee_note filing_method source_url].freeze
  private_constant :COPIED

  # nil = a CapHive default, which only support may write (UsStateFilingRulePolicy#create?)
  def owner_id
    default = ActiveModel::Type::Boolean.new.cast(params[:default])
    default ? nil : current_user.entity_id
  end

  def rule_params
    params.require(:us_state_filing_rule).permit(:state, :required, :days_after_sale, :renewal_months, :fee, :fee_note,
                                                 :source_url, :checked_on, :effective_from)
  end

  def crumbs(last)
    (SpvFilingPolicy.new(current_user, SpvFiling).index? ? { Filings: spv_filings_path } : {}).merge(last)
  end

  def form_crumbs
    @bread_crumbs = crumbs("State rules" => us_state_filing_rules_path, "New rule" => nil)
  end
end
