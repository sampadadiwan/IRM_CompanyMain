# Bulk Nudge on the deal grid: one email per investor, through the existing Nudge record and its mailer.
#
#   nudge = DealInvestorNudge.new(deal:, deal_investors:, user:)
#   nudge.rows                                # the preview: who is emailed, who is skipped and why
#   nudge.deliver(subject: "...", message: "...") # => number of emails sent
class DealInvestorNudge
  # emails / ccs: arrays; skip_reason: why nothing is sent to this investor (nil when it is)
  Row = Struct.new(:deal_investor, :emails, :ccs, :last_nudged_at, :skip_reason, keyword_init: true) do
    def skipped?
      skip_reason.present?
    end
  end

  # Replaced by each investor's own name
  NAME_PLACEHOLDER = "{{investor_name}}".freeze

  def initialize(deal:, deal_investors:, user:)
    @deal = deal
    @deal_investors = deal_investors
    @user = user
  end

  def rows
    @rows ||= begin
      # One query for every investor's last nudge
      last_nudges = Nudge.where(item_type: "DealInvestor", item_id: @deal_investors.map(&:id))
                         .group(:item_id).maximum(:created_at)
      @deal_investors.map { |deal_investor| build_row(deal_investor, last_nudges[deal_investor.id]) }
    end
  end

  def recipients
    rows.reject(&:skipped?)
  end

  def default_subject
    "#{@deal.name}: following up"
  end

  def default_message
    "Dear #{NAME_PLACEHOLDER},\n\nWe wanted to follow up on #{@deal.name}. " \
      "Please let us know if you have any questions."
  end

  # @return [Integer] how many investors were emailed
  def deliver(subject:, message:)
    recipients.each do |row|
      # Saving a Nudge sends it (Nudge#send_nudge). One per investor, so they never see each other
      Nudge.create!(user: @user, entity_id: @deal.entity_id, item: row.deal_investor,
                    to: row.emails.join(","), cc: row.ccs.join(","),
                    subject: personalise(subject, row).squish, msg_body: html(personalise(message, row)))
    end.size
  end

  private

  def build_row(deal_investor, last_nudged_at)
    row = Row.new(deal_investor:, emails: [], ccs: [], last_nudged_at:)
    if deal_investor.declined?
      row.skip_reason = "Declined."
      return row
    end

    accesses = nudgeable_accesses(deal_investor)
    row.emails = accesses.filter_map { |access| access.email.presence }.uniq
    # The CC addresses kept on each contact, as every other email to them uses
    row.ccs = accesses.flat_map { |access| access.cc.to_s.split(",").map(&:strip) }.compact_blank.uniq - row.emails
    row.skip_reason = "No approved user who can see this deal and has deal emails on." if row.emails.empty?
    row
  end

  # Approved contacts who may see the deal and follow the Deal topic (Investor#notification_users, the rule the
  # deal's stage emails use), and whose emails are switched on
  def nudgeable_accesses(deal_investor)
    user_ids = deal_investor.investor.notification_users(@deal, with_tag: "Deal").map(&:id)
    deal_investor.investor.approved_investor_accesses.where(user_id: user_ids, email_enabled: true)
  end

  def personalise(text, row)
    text.to_s.gsub(NAME_PLACEHOLDER) { row.deal_investor.investor_name.to_s }
  end

  # The message is typed as plain text: escape it, then keep its paragraphs and line breaks
  def html(text)
    helpers = ActionController::Base.helpers
    helpers.simple_format(ERB::Util.html_escape(text))
  end
end
