# frozen_string_literal: true

# What THIS user can do to one capital distribution now, what each thing would do, and what is in the way. One definition for four readers:
# the MCP lookup plan_capital_distribution_actions, Jarvis's proposal, the confirmation popup, and the re-check when the person confirms.
#
#   DistributionActionPlan.new(user, dist).actions
#   # => [#<Action key="approve", state="available", effects=[...]>, #<Action key="email_investors", state="blocked", reason="..."> ...]
#
# Whether the user MAY is always the policy the page's own button asks (CapitalDistributionPolicy); whether it makes sense now is the
# journey's own counts (DistributionActionFacts). Nothing is decided twice, so Jarvis can never offer what the page would refuse.
#
# Reads only.
class DistributionActionPlan
  LABELS = {
    "approve" => "Approve",
    "request_approval" => "Request approval",
    "generate_notices" => "Generate notices",
    "mark_payments_completed" => "Mark payments completed",
    "email_investors" => "Email investors",
    "redeem_units" => "Redeem units",
    "recompute_fees" => "Recompute fees",
    "edit_details" => "Change name or date"
  }.freeze
  KEYS = LABELS.keys.freeze

  EVERGREEN = "This distribution was made by a dealing date, so it is managed on the dealing date's page."
  NO_ACCESS = "You don't have edit access to this fund."
  # Done on a screen on purpose: a notice must be read before it is approved, and a deletion or a change of figures is never proposed by voice
  ON_SCREEN = "Approving notices, changing amounts, unit prices or fee lines, uploading payments and deleting are done on the distribution's page."

  # Named payments listed one by one; the rest are a count
  MAX_NAMED = 10

  Effect = Struct.new(:tone, :icon, :title, :desc, keyword_init: true)
  # state: available, done, blocked (something is in the way, see reason) or not_applicable (never for this distribution)
  # payments and cents: how many payments it touches and their net payable, nil when it is not about payments
  Action = Struct.new(:key, :state, :reason, :effects, :payments, :cents, keyword_init: true) do
    def label = LABELS.fetch(key)
    def available? = state == "available"
  end

  attr_reader :facts

  # @param user [User]
  # @param dist [CapitalDistribution]
  # @param options [Hash] the arguments of one action: payment_ids, title, distribution_date, said_count
  def initialize(user, dist, options = {})
    @user = user
    @dist = dist
    @options = options.to_h.stringify_keys
    @facts = DistributionActionFacts.new(dist, payment_ids: @options["payment_ids"]&.map(&:to_i))
    @policy = CapitalDistributionPolicy.new(user, dist)
  end

  # @return [Array<Action>] in the order the work is done
  def actions = KEYS.map { |key| action(key) }

  # @return [Action]
  def action(key)
    raise ArgumentError, "unknown action #{key}" unless KEYS.include?(key)
    return blocked(key, EVERGREEN) if evergreen?
    return blocked(key, NO_ACCESS) unless @policy.update?

    send(key)
  end

  private

  def evergreen? = defined?(@evergreen) ? @evergreen : (@evergreen = @dist.skip_journey?)

  # ---- Each action: is it done, may this user, is anything missing, and what would it do --------------------------------------------

  def approve
    return done("approve", "It is already approved.") if @dist.approved
    return blocked("approve", "You prepared it, and your firm requires a second person to approve. Request approval instead.") if @policy.awaiting_second_approver?
    return blocked("approve", "Approving needs the Approver role.") unless @policy.approve?
    # An approval of nothing locks nothing: the payments are made in the background after a distribution is created
    return blocked("approve", "It has no payments yet.") if @facts.payments_count.zero?

    available("approve", [
                effect("green", "circle-check", "#{@dist} is approved by you",
                       "#{payments_words(@facts.payments_count)}, net payable #{money(@dist.distribution_amount_cents)}. Approval is recorded in your name."),
                effect("blue", "lock-open", "Payments can be completed and investors emailed", "Neither happens now. No email is sent to investors by approving."),
                *warning_effects
              ], payments: @facts.payments_count, cents: @dist.distribution_amount_cents)
  end

  def request_approval
    return done("request_approval", "It is already approved.") if @dist.approved
    return not_applicable("request_approval", "Your firm does not require a second approver.") unless @dist.maker_checker_on?
    return not_applicable("request_approval", "You can approve it yourself.") unless @policy.request_approval?

    names = MakerCheckerNotices.checkers(@dist).map(&:full_name)
    return blocked("request_approval", "Nobody else can approve it. A company admin must give a colleague the Approver role.") if names.empty?

    asked_at = MakerCheckerNotices.last_request_at(@dist)
    return blocked("request_approval", "The approvers were already asked in the last hour.") if asked_at && asked_at > MakerCheckerNotices::THROTTLE.ago

    available("request_approval", [
                effect("blue", "mail-forward", "#{names.first(5).to_sentence}#{" and #{names.size - 5} more" if names.size > 5} #{names.one? ? 'is' : 'are'} asked to approve",
                       "By email and a bell alert. You can ask again after an hour."),
                effect("grey", "users", "Investors are not told", "Nothing about the distribution changes.")
              ])
  end

  def generate_notices
    return blocked("generate_notices", "It has no payments yet.") if @facts.payments_count.zero?
    return blocked("generate_notices", "The fund has no document tagged Distribution Template.") unless @facts.template?

    due = @facts.notice_count_due
    effects = [effect("blue", "file-text", "Notices are made for #{payments_words(due)}", "Each carries that investor's own amounts. An investor whose KYC is not verified is skipped, unless the template allows it.")]
    existing = @facts.notices_count
    effects << effect("amber", "replace", "#{existing} existing #{'notice'.pluralize(existing)} will be replaced", "The new ones must be approved again before they can be emailed.") if existing.positive?
    effects << effect("grey", "mail-off", "No email is sent", "The notices wait for approval on the Documents screen.")
    available("generate_notices", effects, payments: due)
  end

  def mark_payments_completed
    count = @facts.unpaid_count
    return blocked("mark_payments_completed", "It has no payments yet.") if @facts.payments_count.zero?
    return done("mark_payments_completed", "Every payment is already marked completed.") if count.zero?
    return blocked("mark_payments_completed", "It must be approved first.") unless @policy.payments_completed?

    left = @facts.payments_count - @facts.all_payments.where(completed: true).count - count
    effects = [effect("green", "cash", "#{payments_words(count)} marked completed: #{money(@facts.unpaid_cents)}",
                      "This records that the money has been paid out. It does not pay anyone. Fees are checked again, so you are told if an amount changes."),
               *named_effect(count)]
    effects << effect("grey", "clock", "#{payments_words(left)} #{left == 1 ? 'stays' : 'stay'} unpaid", "Only the ones you named are marked.") if left.positive?
    effects << effect("grey", "mail-off", "No email is sent by this", @facts.no_email || "Emailing the investors is a separate step.")
    effects << withdrawal_effect if approval_at_risk?
    available("mark_payments_completed", effects, payments: count, cents: @facts.unpaid_cents)
  end

  # WHO is marked, when only some were named: a misheard name must be seen before it is confirmed
  def named_effect(count)
    named = @facts.named_unpaid(MAX_NAMED)
    return [] if named.empty?

    lines = named.map { |investor, folio, cents| "#{investor} (#{folio}) #{money(cents)}" }
    lines << "and #{count - named.size} more" if count > named.size
    [effect("blue", "users", "Only these: #{lines.join(', ')}", nil)]
  end

  def email_investors
    reason = @facts.no_email
    return not_applicable("email_investors", "#{reason}.") if reason
    return done("email_investors", "Every investor has been emailed.") if @facts.everyone_emailed?
    return blocked("email_investors", "It must be approved first.") unless @policy.send_payment_notifications?
    return blocked("email_investors", "No payment waiting to be emailed is marked completed.") if @facts.to_email_count.zero?

    available("email_investors", email_effects, payments: @facts.to_email_count)
  end

  def email_effects
    investors = @facts.to_email_investors
    missing = @facts.to_email_without_notice
    later = @facts.not_yet_paid_count
    effects = [effect("red", "mail", "#{investors} #{'investor'.pluralize(investors)} emailed about #{payments_words(@facts.to_email_count)}", "Emails can't be recalled.")]
    effects << effect("amber", "file-alert", "#{missing} without a notice attached", "Their notice is missing or not approved, and only approved notices are attached.") if missing.positive?
    effects << effect("grey", "clock", "#{payments_words(later)} not emailed now", "They are not marked completed yet.") if later.positive?
    effects + warning_effects
  end

  def redeem_units
    return not_applicable("redeem_units", "It has no unit prices, so there are no units to redeem.") unless @policy.redeem_units?

    count = @facts.units_waiting_count
    if count.zero?
      paid = @facts.all_payments.exists?(completed: true)
      return paid ? done("redeem_units", "No units are waiting to be redeemed.") : blocked("redeem_units", "Units are redeemed for completed payments, and none is completed.")
    end

    unpriced = @facts.units_unpriced_count
    priced = count - unpriced
    return blocked("redeem_units", "#{payments_words(unpriced)} wait for units, but the distribution has no price for their unit type.") if priced.zero?

    effects = [effect("purple", "stack-pop", "Units are redeemed for #{payments_words(priced)}", "Each investor's holding goes down by the face value redeemed.")]
    effects << effect("amber", "alert-triangle", "#{payments_words(unpriced)} skipped", "The distribution has no price for their unit type.") if unpriced.positive?
    effects << effect("grey", "mail-off", "No email is sent", "You are told on screen when it finishes.")
    available("redeem_units", effects, payments: priced)
  end

  def recompute_fees
    return blocked("recompute_fees", "It has no payments yet.") if @facts.payments_count.zero?

    effects = [effect("blue", "calculator", "Fees and net payable are worked out again for #{payments_words(@facts.payments_count)}", "Completed payments are included. Amounts can change.")]
    effects << effect("amber", "file-alert", "Notices already made keep the old figures", "Generate them again if an amount changes.") if @facts.notices_count.positive?
    effects << withdrawal_effect if approval_at_risk?
    available("recompute_fees", effects, payments: @facts.payments_count)
  end

  # With nothing named yet this only says it can be done; the proposal passes the new values
  def edit_details
    title = @options["title"]
    date = @options["distribution_date"].presence && Date.iso8601(@options["distribution_date"])
    effects = []
    effects << effect("blue", "pencil", "Renamed to #{title}", "It is called #{@dist.title} now.") if title.present?
    effects.concat(date_effects(date)) if date
    available("edit_details", effects)
  end

  # The same consequences as the page's own "Change Distribution Date" popup
  def date_effects(date)
    effects = [effect("amber", "calendar-event", "Distribution date changes from #{I18n.l(@dist.distribution_date)} to #{I18n.l(date)}",
                      "The payment date of all #{payments_words(@facts.payments_count)} changes too, completed ones included."),
               effect("blue", "refresh", "Fees are worked out again", "In the background, for every payment.")]
    effects << effect("purple", "file-off", "Notices already made keep the old date", "They are not made again automatically.") if @facts.notices_count.positive?
    effects << withdrawal_effect if approval_at_risk?
    effects
  end

  # Maker–checker: a changed figure takes the approval back (ApprovalFigureWatch)
  def approval_at_risk? = @dist.approved && @dist.maker_checker_on?

  def withdrawal_effect
    effect("red", "lock", "Its approval can be withdrawn", "Your firm requires a second approver, so a changed figure needs approving again.")
  end

  def warning_effects = @facts.warnings.map { |text| effect("amber", "alert-triangle", text, nil) }

  # ---- Small builders -----------------------------------------------------------------------------------------------------------------

  def effect(tone, icon, title, desc) = Effect.new(tone:, icon:, title:, desc:)

  def available(key, effects, payments: nil, cents: nil)
    Action.new(key:, state: "available", effects: [*count_effect(payments), *effects], payments:, cents:)
  end

  # The number the person said is kept in the proposal, so the popup says it too, not only the card
  def count_effect(payments)
    said = @options["said_count"]
    return [] if said.nil? || payments.nil? || said.to_i == payments

    [effect("amber", "alert-triangle", "The count differs: this is #{payments_words(payments)}, you said #{said}.", nil)]
  end

  def done(key, reason) = Action.new(key:, state: "done", reason:, effects: [])
  def blocked(key, reason) = Action.new(key:, state: "blocked", reason:, effects: [])
  def not_applicable(key, reason) = Action.new(key:, state: "not_applicable", reason:, effects: [])

  def payments_words(count) = "#{count} #{'payment'.pluralize(count)}"
  def money(cents) = ApplicationController.helpers.money_to_currency(Money.new(cents.to_d.round, @facts.currency), {})
end
