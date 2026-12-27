# frozen_string_literal: true

# The person's side of a plan. Every request finds the plan in their own scope, so anyone else's is "not found" (X6), and every POST has
# CSRF protection: neither Jarvis's tool channel nor another site can approve.
#
#   GET  index, show          My Jarvis plans; the card (a running card asks for itself as a Turbo stream)
#   GET  confirm              the popup of a plan that needs a passkey
#   POST challenge, approve   the passkey's question; the approval (JarvisPlanApprove)
#   GET  confirm_stop, POST stop, dismiss, finish
class JarvisPlansController < ApplicationController
  include JarvisPlanCards

  def index
    authorize JarvisPlan
    @bread_crumbs = { 'My Jarvis plans': nil }
    @pagy, @plans = pagy(policy_scope(JarvisPlan).where.not(status: "superseded").includes(:steps).order(id: :desc))
  end

  def show
    respond_to do |format|
      format.turbo_stream { render turbo_stream: card_stream }
      format.html { @bread_crumbs = { 'My Jarvis plans': jarvis_plans_path, @plan.title => nil } }
    end
  end

  def confirm
    render turbo_stream: turbo_stream.append_all("body", partial: "jarvis_plans/approve_modal", locals: { plan: @plan, passkey: current_user.webauthn_credentials.exists? })
  end

  # A new question each time, over the version on screen
  def challenge
    error = @plan.with_lock do
      next JarvisPlan.words(ApprovalConfirmation::USED) if !@plan.draft? || @plan.lapsed?
      next JarvisPlanApprove::OLD_VERSION unless @plan.version == params[:version].to_i
      next JarvisPlan.words(ApprovalConfirmation::NOT_FOUND_METHOD) unless current_user.webauthn_credentials.exists?

      @plan.start_challenge!
      nil
    end
    return render(json: { error: }, status: :unprocessable_content) if error

    render json: PasskeyAssertion.options(user: current_user, challenge_bytes: @plan.challenge_bytes)
  end

  def approve
    result = JarvisPlanApprove.call(plan: @plan, user: current_user, version: params[:version], assertion: params[:assertion].presence,
                                    ip: request.remote_ip, user_agent: request.user_agent)
    # X8, X10 and a refused passkey leave the plan as it was, so only the sentence is shown
    return refuse(result.sentence, redraw: result.redraw) unless result.ok?

    @plan.reload
    render turbo_stream: card_stream
  end

  def confirm_stop
    render turbo_stream: turbo_stream.append_all("body", partial: "jarvis_plans/stop_modal", locals: { plan: @plan })
  end

  # Between steps only: the runner reads this before each one
  def stop
    @plan.with_lock { @plan.update!(stop_requested_at: Time.current) if @plan.running? && @plan.stop_requested_at.nil? }
    render turbo_stream: card_stream
  end

  # Changes no record: an unwanted draft goes, or one that stopped, or lost its job, is left as it is
  def dismiss
    @plan.with_lock do
      if @plan.draft? then @plan.update!(status: "dismissed")
      elsif @plan.resumable? then @plan.update!(status: "closed")
      end
    end
    render turbo_stream: card_stream
  end

  def finish
    result = JarvisPlanner.new(current_user).finish(@plan)
    return refuse(result.refusal) unless result.ok?

    # The new card takes the old one's place, and is approved like any other
    render turbo_stream: card_stream(result.plan, replacing: @plan)
  end

  private

  def plan_id = params[:id]
end
