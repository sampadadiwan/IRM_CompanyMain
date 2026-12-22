module IncomingEmailHelper
  # Pages whose record has an address of its own => where that page keeps the record
  RECORD_PAGES = {
    "investors" => :@investor,
    "investor_kycs" => :@investor_kyc,
    "capital_commitments" => :@capital_commitment,
    "folios" => :@folio,
    "funds" => :@fund
  }.freeze

  def format_email_body(body)
    formatted_body = body
                     .gsub(/(?:\r\n|\r|\n)/, '<br>')  # Convert line breaks to <br>
                     .gsub(/(\d+\.)\s+/, '<br>\1 ')   # Handle ordered lists
                     .gsub(/\*(.*?)\*/, '<b>\1</b>')  # Handle bold text
                     .gsub(/_(.*?)_/, '<i>\1</i>') # Handle italic text

    simple_format(formatted_body, {}, sanitize: false)
  end

  # What an email's own HTML may contain when shown. No images: a sender's image would tell them it was opened. No
  # classes: they would pick up the app's own styles.
  EMAIL_TAGS = %w[p br b strong i em u a ul ol li div span blockquote pre hr h1 h2 h3 h4 h5 h6
                  table thead tbody tr th td].freeze
  EMAIL_ATTRIBUTES = %w[href style colspan rowspan].freeze
  # A tag name ends in a space, / or >. Not \b: <p.shah@fund.com> in a plain-text email is an address, not a <p>
  HTML_BODY = %r{</?(?:html|body|div|p|br|table|span|ul|ol|b|a)(?=[\s/>])[^>]*>}i

  # E28 — Edge case: a plain-text email keeps its line breaks and its <addresses>; an HTML one its layout
  #   openspec/changes/smart-email-filing/business-rules.md#2-needs-filing-and-moving--phase-1
  def readable_email_body(body)
    return simple_format(ERB::Util.html_escape(body), {}, sanitize: false) unless body.to_s.match?(HTML_BODY)

    # The text of <style> and <script> would otherwise be left behind as words
    fragment = Nokogiri::HTML5(body.to_s)
    fragment.css("style, script, head, title").remove
    sanitize(fragment.at_css("body").inner_html, tags: EMAIL_TAGS, attributes: EMAIL_ATTRIBUTES)
  end

  # "KYC: Meera Shah", as the lists, the popup and the confirmation name a record
  def email_record_label(record)
    case record
    when Investor then "Stakeholder: #{record.investor_name}"
    when InvestorKyc then "KYC: #{record}"
    when CapitalCommitment then "Commitment: #{record.fund.name}, folio #{record.folio_id}"
    when Fund then "Fund: #{record.name}"
    else record.to_s
    end
  end

  # { email id => number of files }, one query for the page
  def incoming_email_file_counts(emails)
    Document.where(owner_type: "IncomingEmail", owner_id: emails.map(&:id)).group(:owner_id).count
  end

  # { email id => [records] } the viewer may file on. Loaded per type, checked once per record; a suggestion
  # the viewer can't see is left out, so its name is never shown (E6).
  def visible_suggestions(emails, user: current_user)
    pairs = emails.flat_map { |email| suggestion_keys(email) }
    records = EmailFiling.load_records(pairs).select { |_key, record| IncomingEmailPolicy.staff_may_file?(user, record) }
    emails.to_h { |email| [email.id, records.values_at(*suggestion_keys(email)).compact] }
  end

  # Why a waiting email waits, in words. Names a stakeholder only when the viewer was given one (E6)
  def waiting_reason(email, suggested)
    stakeholder = suggested.first.try(:investor_name)
    case email.filing_reason
    when "outside_sender" then "Sent by someone outside your team"
    when "not_verified" then "We could not confirm who sent it"
    when "no_match" then "No stakeholder found in the email"
    when "many_stakeholders" then "More than one stakeholder is on the email"
    when "no_kyc" then "It mentions a KYC, but #{stakeholder || 'the stakeholder'} has none"
    when "many_kycs" then "#{stakeholder || 'The stakeholder'} has #{suggested.many? ? suggested.size : 'more than one'} KYCs"
    when "no_access" then "The sender does not have access to the stakeholder on it"
    when "old_address" then "Sent to an address that is no longer used"
    when "record_gone" then "The record it was sent to has been deleted"
    when "filing_off" then "Automatic filing is switched off"
    else "No matching record was found"
    end
  end

  # How a filed email got to its record
  def filed_how(email)
    case email.filing_reason
    when "contact" then "Automatically: a contact of this stakeholder is on the email"
    when "contact_kyc" then "Automatically: a contact of this stakeholder is on the email, and there is one KYC"
    when "record_address" then "Sent to this record's address"
    when "by_hand" then ["By hand", email.filed_by_user&.full_name].compact.join(": ")
    else email.filed_by_user ? "Filed by #{email.filed_by_user.full_name}" : "—"
    end
  end

  # The stakeholder to start the popup on: where it is now, else the first suggestion
  def likely_investor_id(email)
    record = email.owner || visible_suggestions([email])[email.id].first
    record.is_a?(Investor) ? record.id : record.try(:investor_id)
  end

  # [label, "Type:id"] for the stakeholder and each of their KYCs and commitments the user can see
  def email_move_targets(investor)
    kycs = Pundit.policy_scope!(current_user, InvestorKyc).where(investor_id: investor.id).order(:id)
    commitments = Pundit.policy_scope!(current_user, CapitalCommitment).where(investor_id: investor.id).includes(:fund).order(:id)
    [investor, *kycs, *commitments].map { |record| [email_record_label(record), email_target_value(record)] }
  end

  def email_target_value(record)
    "#{EmailFiling.type_of(record)}:#{record.id}"
  end

  # The page's record when it can have an email address ("Email to this record" in the "+" menu), or nil: other
  # pages, and anyone but the firm's staff who can see it (H9, E22).
  # Uses the record the page already loaded, so the menu runs no query to find it.
  def record_with_email_address
    return nil unless action_name == "show"

    # An evergreen folio's page shows a commitment under its own name
    ivar = RECORD_PAGES[controller_name]
    record = instance_variable_get(ivar) if ivar
    record if record&.persisted? && IncomingEmailPolicy.staff_may_file?(current_user, record)
  end

  private

  def suggestion_keys(email)
    Array(email.filing_suggestions).map { |suggestion| suggestion.values_at("type", "id") }
  end
end
