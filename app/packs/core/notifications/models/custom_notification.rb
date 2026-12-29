class CustomNotification < ApplicationRecord
  include Trackable.new
  include WithFolder

  belongs_to :entity
  belongs_to :owner, polymorphic: true, touch: true
  attr_readonly :owner_id, :owner_type # never moves to another owner (funds_api_security_policy_plan.md, B)

  scope :enabled, -> { where(enabled: true) }
  scope :not_enabled, -> { where(enabled: false) }
  scope :latest, -> { where(latest: true) }
  scope :not_latest, -> { where(latest: false) }
  scope :adhoc_notifications, -> { where(email_method: "adhoc_notification") }
  scope :for_type, ->(type) { where(for_type: type) }
  scope :email_method, ->(email_method) { where(email_method: email_method) }
  scope :with_tag, ->(tag) { where(tag: tag) }

  validates :subject, :body, presence: true
  validates :whatsapp, :subject, length: { maximum: 255 }
  validates :for_type, :email_method, length: { maximum: 100 }
  validates :tag, length: { maximum: 30 }, allow_blank: true

  # C5 (OWASP 2026-11): the PDF password field is read as an attribute path (ApplicationMailer
  # #password_protect_attachment), so refuse a path the reader would refuse, when it is saved rather than when
  # the next notice fails. Only on a change, so an existing notification always saves.
  validate :attachment_password_is_attribute_path, if: -> { attachment_password.present? && will_save_change_to_attachment_password? }
  def attachment_password_is_attribute_path
    SafeAttributePath.segments!(attachment_password)
  rescue SafeAttributePath::Refused => e
    errors.add(:attachment_password, "must be a field path such as investor_kyc.PAN (#{e.message})")
  end

  # validates :email_method, uniqueness: { scope: %i[owner_id owner_type], message: ->(object, _data) { "#{object.email_method} already exists for #{object.owner}" } }
  after_create_commit :reset_latest
  def reset_latest
    # Update latest flag for all records with the same email_method, entity_id, owner_id, owner_type except the current record itself to false
    self.class.where(
      email_method: email_method,
      entity_id: entity_id,
      owner_id: owner_id,
      owner_type: owner_type
    ).where.not(id: id).update_all(latest: false)
  end
  # rubocop:enable Rails/SkipsModelValidations

  # We need to ensure that the whatsapp message does not have special characters, otherwise they are escaped by WA and look bad in the actual message
  validate :check_whatsapp
  SPECIAL = "&^#`~".freeze
  WA_REGEXP = /[#{SPECIAL.gsub(/./) { |char| "\\#{char}" }}]/
  def check_whatsapp
    # Check if the whatsapp message has special chars
    errors.add(:whatsapp, "can't have special characters") if WA_REGEXP.match?(whatsapp)
  end

  def to_s
    subject
  end

  FOR_TYPE_LABELS = {
    "CapitalCall" => "Call Notification",
    "CapitalDistribution" => "Distribution Notification",
    "Send Document" => "Document Notification",
    "InvestorKyc" => "KYC Notification",
    "InvestmentOpportunity" => "Investment Opportunity Notification",
    "Evergreen" => "Evergreen Notification"
  }.freeze

  # Drives the form's title - prefers for_type (what this notification is for) over owner_type
  # (who owns it), since a Fund can own a notification meant for its Calls or Distributions.
  def form_title
    label = FOR_TYPE_LABELS[for_type] || FOR_TYPE_LABELS[owner_type] || "Custom Notification"
    "#{label} : #{owner}"
  end

  FUND_FALLBACK_OWNER_TYPES = %w[CapitalCall CapitalDistribution].freeze

  # email_method values whose mailer attaches the owner's own generated/approved documents
  # unconditionally (attach_all_files in CapitalRemittanceMailer / CapitalDistributionPaymentsMailer)
  # - e.g. the call notice itself - regardless of what attachment_names says. Does NOT cover
  # notify_capital_remittance_payment (CapitalRemittancePaymentMailer), which has no attach_all_files
  # and so genuinely sends nothing unless attachment_names matches something.
  AUTO_ATTACHED_EMAIL_METHODS = {
    "CapitalCall" => %w[notify_capital_remittance reminder_capital_remittance],
    "CapitalDistribution" => %w[send_notification]
  }.freeze

  # email_methods (for this owner_type/for_type) where leaving attachment_names blank still sends
  # an attachment, so the "How to fill this in" hint can't claim blank means no attachments.
  def auto_attach_email_methods
    AUTO_ATTACHED_EMAIL_METHODS[owner_type] || AUTO_ATTACHED_EMAIL_METHODS[for_type] || []
  end

  # { email_method => subject } of the fund-level default(s) this owner would otherwise fall back
  # to, so the form can warn that saving here overrides the fund's default for that email.
  def fund_default_notifications
    return {} unless FUND_FALLBACK_OWNER_TYPES.include?(owner_type) && owner.respond_to?(:fund)

    email_methods.each_with_object({}) do |method, hash|
      default = owner.fund.custom_notification(method, for_type: owner_type)
      hash[method] = default.subject if default
    end
  end

  # Where "Save replies to the record" puts a reply, in words, or nil when the option is not offered: the email's
  # record has no Emails tab (E24). for_type first, as form_title: a fund can own a notification for its calls.
  #   openspec/changes/smart-email-filing/business-rules.md#5-save-replies--phase-4
  def replies_saved_on
    case for_type.presence || owner_type
    when "InvestorKyc" then "the investor's KYC"
    when "CapitalCall", "CapitalDistribution" then "the investor's commitment"
    when "Fund" then email_method == "adhoc_kyc_notification" ? "the investor's KYC" : "the investor's commitment or KYC"
    end
  end

  def show_link
    show_details_link
  end

  # Mailer class(es) that can handle this notification's for_type/owner_type. CapitalCall is the only
  # owner_type backed by two mailers (remittance vs payment), so this returns an array everywhere.
  def mailer_classes
    if for_type == "InvestorKyc"
      [InvestorKycMailer]
    elsif for_type == "Send Document"
      [DocumentMailer]
    elsif for_type == "InvestmentOpportunity"
      [InvestmentOpportunityMailer]
    elsif for_type == "Evergreen"
      # Fund-level templates for the evergreen investor emails (open-ended-funds)
      [EvergreenMailer]
    elsif owner_type == "CapitalCall" || for_type == "CapitalCall"
      [CapitalRemittanceMailer, CapitalRemittancePaymentMailer]
    elsif owner_type == "CapitalDistribution" || for_type == "CapitalDistribution"
      [CapitalDistributionPaymentsMailer]
    elsif owner_type == "Fund"
      # FundInvestorKycMailer backs the "adhoc_kyc_notification" email_method (one email
      # per unique InvestorKyc, deduped across commitments that share one); CapitalCommitmentMailer
      # backs "adhoc_fund_notification" (its own explicit method, mirroring adhoc_kyc_notification).
      [CapitalCommitmentMailer, FundInvestorKycMailer]
    elsif owner_type == "Deal"
      [DealMailer]
    elsif owner
      ["#{owner.class.name}Mailer".safe_constantize].compact
    else
      []
    end
  end

  # rubocop:disable Lint/DuplicateBranch -- InvestorKyc/CapitalDistribution bodies coincide today but
  # for_type is checked ahead of owner_type intentionally, in case that ever diverges
  def email_methods
    mailer_methods = if for_type == "InvestorKyc"
                       mailer_classes.first.instance_methods(false).map(&:to_s)
                     elsif for_type == "Send Document"
                       %w[send_document send_portfolio_investment_report]
                     elsif for_type == "InvestmentOpportunity"
                       InvestmentOpportunity::NOTIFICATION_METHODS
                     elsif for_type == "Evergreen"
                       EvergreenMailer::SUBJECTS.keys
                     elsif owner_type == "CapitalCall" || for_type == "CapitalCall"
                       mailer_classes.flat_map { |klass| klass.instance_methods(false).map(&:to_s) }
                     elsif owner_type == "CapitalDistribution" || for_type == "CapitalDistribution"
                       mailer_classes.first.instance_methods(false).map(&:to_s)
                     elsif owner_type == "Fund"
                       # flat_map across both Fund mailers so CapitalCommitmentMailer's own
                       # adhoc_fund_notification and FundInvestorKycMailer's own
                       # adhoc_kyc_notification methods are both discovered automatically
                       # via instance_methods(false).
                       mailer_classes.flat_map { |klass| klass.instance_methods(false).map(&:to_s) }
                     elsif owner_type == "Deal"
                       %w[adhoc_notification deal_activity_move]
                     elsif owner
                       mailer_classes.first&.instance_methods(false)&.map(&:to_s) || []

                     else
                       []
                     end
    # rubocop:enable Lint/DuplicateBranch

    mailer_methods.filter { |method| !method.start_with?("set_") }
  end

  # The mailer that actually owns a given email_method's PLACEHOLDERS. Falls back to the primary
  # (first) candidate for methods like "adhoc_notification" that are inherited from ApplicationMailer
  # rather than redefined on the subclass, so they don't show up in instance_methods(false).
  def mailer_class_for(method_name)
    mailer_classes.find { |klass| klass.instance_methods(false).map(&:to_s).include?(method_name.to_s) } || mailer_classes.first
  end

  # Best-guess "first available record" this notification could actually render against,
  # for the Preview button on custom_notifications#show. Mirrors mailer_classes' branching
  # order/coverage. Returns [record, route_helper_symbol, extra_route_params] — record is
  # nil when for_type/owner_type has no preview route wired up yet (Send Document,
  # InvestmentOpportunity, Deal, SecondarySale) or there's simply nothing to preview against.
  def first_preview_target
    if for_type == "InvestorKyc"
      [owner.try(:investor_kycs)&.first, :preview_investor_kyc_path, {}]
    elsif for_type == "Send Document" || for_type == "InvestmentOpportunity" || for_type == "Evergreen"
      # No preview route wired up yet for these — checked ahead of the owner_type
      # branches below (mirroring mailer_classes' order) so a Fund/Entity-owned
      # notification of one of these for_types doesn't fall through and wrongly
      # resolve a CapitalCommitment/CapitalRemittance target instead.
      [nil, nil, {}]
    elsif owner_type == "CapitalCall" || for_type == "CapitalCall"
      if mailer_class_for(email_method) == CapitalRemittancePaymentMailer
        [owner.capital_remittances.first&.capital_remittance_payments&.first, :preview_capital_remittance_payment_path, {}]
      else
        [owner.capital_remittances.first, :preview_capital_remittance_path, {}]
      end
    elsif owner_type == "CapitalDistribution" || for_type == "CapitalDistribution"
      [owner.capital_distribution_payments.first, :preview_capital_distribution_payment_path, {}]
    elsif owner_type == "Fund" && email_method == "adhoc_kyc_notification"
      [owner.investor_kycs.distinct.first, :preview_investor_kyc_path, { fund_id: owner.id }]
    elsif owner_type == "Fund"
      [owner.capital_commitments.first, :preview_capital_commitment_path, {}]
    elsif owner_type == "Approval"
      [owner.approval_responses.first, :preview_approval_response_path, {}]
    else
      [nil, nil, {}]
    end
  end

  def placeholders_for(method_name)
    klass = mailer_class_for(method_name)
    return [] unless klass

    klass::PLACEHOLDERS.keys.sort
  end

  # { email_method => [placeholder_name, ...] } for every email_method available to this notification.
  # Drives the "Insert placeholder" picker in the body editor - see _form.html.erb
  def placeholders_by_email_method
    email_methods.index_with { |method_name| placeholders_for(method_name) }
  end

  PLACEHOLDER_REGEXP = /\{\{\s*(\w+)\s*\}\}/

  # A whole pasted-image figure, and the attachment JSON Trix stores on it (HTML-escaped). Only image
  # (attachment--preview) figures - a file attachment is just its name.
  IMAGE_FIGURE_REGEXP = %r{<figure\b[^>]*\battachment--preview\b[^>]*>(?:(?!</figure>).)*</figure>}m
  TRIX_ATTACHMENT_REGEXP = /\bdata-trix-attachment="([^"]*)"/
  IMAGE_ALIGNMENTS = %w[left center right].freeze

  # The body as sent and shown: the stored rich-text HTML with each pasted image as email-safe markup
  # (see email_image)
  def body_html
    body.to_s.gsub(IMAGE_FIGURE_REGEXP) { |figure| email_image(figure) }
  end

  # A pasted image as mail clients reliably show it: Trix stores it as a <figure>, which the email
  # layout doesn't style, so each client falls back to its own idea of one - Yahoo shows it inline,
  # with the text that follows it running alongside the image's bottom edge. Instead:
  # - a plain <div>, a block in every client, aligned as set in the editor
  #   (notification_image_controller.js) by both align= and text-align (Outlook's renderer honours the
  #   attribute more reliably than CSS)
  # - the <img> with its width/height (the size set in the editor; Outlook ignores CSS sizes), no
  #   border, and shrinking to fit narrow screens
  # - no caption unless the user typed one: Trix's default is the file name and size
  #   ("logo.png 16.46 KB"), a plain <figcaption class="attachment__caption"> with spans; a typed one
  #   is marked --edited. New pastes get no default caption (application.js); bodies saved before do.
  def email_image(figure)
    fragment = Nokogiri::HTML5.fragment(figure)
    img = fragment.at_css("img")
    return figure unless img

    caption = fragment.at_css("figcaption.attachment__caption--edited")
    align = image_alignment(figure)
    sizes = %w[width height].filter_map { |size| %( #{size}="#{img[size].to_i}") if img[size].to_i.positive? }.join
    image = %(<img src="#{ERB::Util.html_escape(img['src'])}"#{sizes} alt="" style="border: 0; max-width: 100%; height: auto;">)
    caption_html = %(<div style="font-size: 13px; color: #555; margin-top: 4px;">#{caption.inner_html}</div>) if caption
    block_style = "margin: 8px 0;#{" text-align: #{align};" if align}"

    %(<div#{%( align="#{align}") if align} style="#{block_style}">#{image}#{caption_html}</div>)
  end

  # The "align" attribute the editor stores in the figure's attachment JSON, if it is one we support
  def image_alignment(figure)
    attachment = JSON.parse(CGI.unescapeHTML(figure[TRIX_ATTACHMENT_REGEXP, 1].to_s))
    align = attachment["align"] if attachment.is_a?(Hash)
    align if IMAGE_ALIGNMENTS.include?(align)
  rescue JSON::ParserError
    nil
  end

  # An ERB tag in an is_erb body: <%= code %>, <% code %>, <%# comment %>, with optional -%> trim
  ERB_TAG_REGEXP = /<%(?<flag>[=#-]?)(?<code>.*?)-?%>/m

  # C2 — the only two ERB tags stored in production (survey 2026-10-31: 8 bodies, 4 entities), each
  # resolved by reading the mailer's own instance variables. Nothing in a body is evaluated.
  KNOWN_ERB_TAGS = {
    "@document.owner.investor_kyc.full_name" => lambda { |view|
      owner = view.instance_variable_get(:@document)&.owner
      owner.investor_kyc&.full_name if owner.respond_to?(:investor_kyc)
    },
    "@investor_kyc.full_name" => ->(view) { view.instance_variable_get(:@investor_kyc)&.full_name }
  }.freeze

  # Renders an is_erb body without evaluating it (C2: the body used to run as ERB, i.e. as Ruby code,
  # in the mailer's view). The body is unescaped as before (the rich-text editor stores <%= as &lt;%=),
  # then each ERB tag is replaced: one of KNOWN_ERB_TAGS by its value, html-escaped; any other tag is
  # shown as its own escaped text and logged, so whoever owns the notification can see and fix it.
  # @param view [ActionView::Base] the mailer view rendering the body (holds @document / @investor_kyc)
  def render_erb_body(view)
    # Same pre-processing the ERB path did
    content = CGI.unescapeHTML(body_html).gsub("&nbsp;", " ")

    rendered = content.gsub(ERB_TAG_REGEXP) do |tag|
      match = Regexp.last_match
      # Whitespace inside the tag does not matter: <%=@investor_kyc.full_name%> is the same tag
      resolver = KNOWN_ERB_TAGS[match[:code].strip.gsub(/\s+/, "")] if match[:flag] == "="
      if resolver
        ERB::Util.html_escape(resolver.call(view).to_s)
      else
        Rails.logger.warn("[custom_notification] CustomNotification##{id}: ERB tag shown as text, not evaluated: #{tag.truncate(120)}")
        ERB::Util.html_escape(tag)
      end
    end

    # rubocop:disable Rails/OutputSafety -- the body is the client's own rich-text HTML (as on the
    # placeholder path); every substituted value and every unknown tag is html_escape'd above
    rendered.html_safe
    # rubocop:enable Rails/OutputSafety
  end

  # Safe alternative to ERB for clients who can't write ERB: substitutes {{name}}
  # tokens against the rendering mailer's PLACEHOLDERS allowlist. Never evaluates arbitrary code.
  # Unknown placeholders are left as-is so clients notice typos instead of getting silent blanks.
  def render_safe_body(mailer)
    placeholders = mailer.class::PLACEHOLDERS
    # rubocop:disable Rails/OutputSafety -- body is the client's own rich-text HTML (same as the
    # pre-existing non-erb path); only the substituted placeholder values are freshly html_escape'd above
    body_html.gsub(PLACEHOLDER_REGEXP) do |match|
      resolver = placeholders[Regexp.last_match(1)]
      value = resolver&.call(mailer)
      value.present? ? ERB::Util.html_escape(value.to_s) : match
    end.html_safe
    # rubocop:enable Rails/OutputSafety
  end

  def folder_path
    "#{owner.folder_path}/Notifications/#{id_or_random_int}"
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[created_at email_method enabled latest is_erb owner_id owner_type subject whatsapp tag for_type attachment_mandatory].sort
  end

  def self.ransackable_associations(_auth_object = nil)
    []
  end
end
