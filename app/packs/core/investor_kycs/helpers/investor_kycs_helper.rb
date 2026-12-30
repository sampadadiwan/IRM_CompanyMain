# The KYC tab on a stakeholder's page: Cards (one card per KYC, 3 per row) or Grid (the RansackTable). Only the
# stakeholder page asks for the switch (it adds kyc_cards=true to the tab's URL); the commitment page's KYC tab
# and the firm-wide KYC list load the same URL without it and stay a grid. Modelled on the Users tab
# (InvestorAccessesHelper), and switched in the page by the same Stimulus controller.
module InvestorKycsHelper
  # Where an interest or deal investor stands with the KYC its opportunity, deal or sale asks for (WaitsForKyc).
  # Nothing where none is asked for
  def kyc_wait_badge(record)
    return unless record.kyc_settings.asks_for_kyc?
    return io_badge("info", "clock", "Waiting for KYC", record.kyc_wait_message) if record.waiting_for_kyc?

    io_badge("success", "check", "KYC verified")
  end

  # "Individual: GIFT, Non Individual: Default" - the KYC forms a fund, opportunity, deal or sale is set to, or nil
  def kyc_form_names(record)
    KycFormSettings::SETTINGS.keys.filter_map do |kyc_class_name|
      form_type = record.kyc_form_type_for(kyc_class_name)
      "#{kyc_class_name.delete_suffix('Kyc').titleize}: #{form_type.tag.presence || 'Default'}" if form_type
    end.join(", ").presence
  end

  # cards = one card per KYC, grid = the table
  INVESTOR_KYCS_VIEWS = %w[cards grid].freeze
  # Set by the view-switch Stimulus controller when the user clicks a view button
  INVESTOR_KYCS_VIEW_COOKIE = "investor_kycs_view".freeze
  # The URL param the stakeholder page's KYC tab adds to ask for the Cards / Grid switch
  KYC_CARDS_PARAM = :kyc_cards

  # Each KYC type (InvestorKyc.kyc_types value) and the name its form types carry
  KYC_FORM_TYPE_NAMES = { "Individual" => "IndividualKyc", "Non Individual" => "NonIndividualKyc" }.freeze

  # Columns a card does not list: those its header already shows (name, type, and the status badge built from
  # completed + verified), and the stakeholder's name, which is the page's own (every card would repeat it)
  INVESTOR_KYC_HEADER_ATTRIBUTES = %w[full_name kyc_type completed_by_investor verified
                                      investor_name investor_link].freeze

  # An icon per known column, so each card line is labelled like the rest of the app; custom fields get a dot
  INVESTOR_KYC_FIELD_ICONS = {
    "aml_status" => "ti-shield-search", "expired" => "ti-calendar-x",
    "onboarding_status" => "ti-robot",
    "entity_name" => "ti-building"
  }.freeze

  # True when this KYC list may offer Cards: the stakeholder page asked for it, it is that stakeholder's
  # list, and the viewer is on the fund side (investors keep their own grid)
  # @return [Boolean]
  def investor_kyc_cards_offered?(investor)
    params[KYC_CARDS_PARAM].to_s == "true" && investor.present? && !current_user.curr_role_investor?
  end

  # The Send KYC to Stakeholder popup's choices, named like the New KYC menu: one per form when a KYC type has
  # several ("Individual (GIFT)"), else just the type. The value is the form type's id - or the KYC type's name
  # when the firm has no form for that type, and the KYC then gets the older shared form (InvestorKyc#setup_form_type)
  # @param form_types [Enumerable<FormType>] the firm's Individual / Non Individual KYC form types
  # @return [Array<Array(String, Object)>] [label, value] pairs
  def kyc_form_options(form_types)
    KYC_FORM_TYPE_NAMES.flat_map do |kyc_type, form_name|
      forms = form_types.select { |form_type| form_type.name == form_name }
      # None or one: nothing to tell apart, so no tag in the label
      next [[kyc_type, forms.first&.id || kyc_type]] if forms.size < 2

      forms.map { |form_type| ["#{kyc_type} (#{form_type.tag.presence || form_type.id})", form_type.id] }
    end
  end

  # The view the KYC tab opens on: the one the user last picked in this browser, else Cards
  # @return [String] one of INVESTOR_KYCS_VIEWS
  def investor_kycs_view
    choice = cookies[INVESTOR_KYCS_VIEW_COOKIE]
    INVESTOR_KYCS_VIEWS.include?(choice) ? choice : "cards"
  end

  # The lines of a KYC's card: the grid's own columns, minus those its header shows, blanks left out
  # @param investor_kyc [InvestorKycDecorator] the KYC, decorated (the AML / Expired badge columns live there)
  # @param columns [Hash{String=>String}] from RansackTable#columns
  # @return [Array<Array(String, String, Object)>] [label, icon class, value to print]
  def investor_kyc_card_fields(investor_kyc, columns)
    grid_card_fields(investor_kyc, columns, skip: INVESTOR_KYC_HEADER_ATTRIBUTES, icons: INVESTOR_KYC_FIELD_ICONS)
  end

  # Up to two initials for the avatar circle, from the investing entity's name
  # @param investor_kyc [InvestorKyc] the plain record (the decorator's full_name is a link)
  # @return [String] e.g. "SF" for "Sekhsaria family office", "?" while no name is entered
  def investor_kyc_initials(investor_kyc)
    initials = investor_kyc.full_name.to_s.split(/[\s.,_-]+/).compact_blank.first(2).map(&:first).join.upcase
    initials.presence || "?"
  end

  # The status badge in a card's header, from the two grid columns it replaces:
  # Verified (fund verified it) · Completed (investor finished it, awaiting verification) · Pending (neither)
  # @param investor_kyc [InvestorKyc] the plain record: the decorator turns verified / completed_by_investor
  #   into Yes/No HTML, which is always truthy
  def investor_kyc_status_badge(investor_kyc)
    label, icon, colour = if investor_kyc.verified
                            %w[Verified ti-shield-check success]
                          elsif investor_kyc.completed_by_investor
                            %w[Completed ti-circle-check info]
                          else
                            %w[Pending ti-clock secondary]
                          end
    tag.span(class: "badge bg-#{colour}-subtle text-#{colour} text-nowrap") do
      safe_join([tag.i(class: "ti #{icon}"), " ", label])
    end
  end

  # What each submission status means, in the reader's terms: [for the investor, for the fund]
  KYC_STATUS_HELP = {
    "not_sent" => ["The fund has not asked you to fill in this KYC yet.", "The KYC form has not been emailed to the investor yet."],
    "link_sent" => ["The fund has emailed you a link to this KYC. It is waiting for you to fill it in and submit it.",
                    "The KYC form was emailed to the investor. It is waiting for them to fill it in and submit it."],
    "draft_saved" => ["Your details are saved but not sent to the fund yet. Finish the form and submit it.",
                      "The KYC has been started but not submitted yet."],
    "completed" => ["You have submitted this KYC. The fund is now reviewing it, and you don't need to do anything.",
                    "The KYC has been submitted and is waiting for your team to verify it."],
    "verified" => ["The fund has checked and approved this KYC. It is locked. To change something, click Updates Required.",
                   "Your team has verified this KYC. To let the investor change it, click Re-open KYC."]
  }.freeze

  # The other labels of the KYC page that need explaining: [for the investor, for the fund]
  KYC_FIELD_HELP = {
    completed_by_investor: ["Yes once you have filled in this KYC and submitted it to the fund.",
                            "Yes once the KYC is submitted, by the investor or by your team for them."],
    verified: ["Yes once the fund has checked your details and documents and approved them. This happens after you submit.",
               "Yes once a KYC approver in your team has verified this KYC."],
    expiry_date: ["The date this KYC needs to be renewed by. Valid means it has not passed.",
                  "The date this KYC needs to be renewed by. Valid means it has not passed."],
    tax_id_verified: ["Whether your tax ID has been checked. Pending Verification means the check has not finished.",
                      "Whether the investor's tax ID has been checked. Click the badge for the result of the check."],
    bank_verified: ["Whether your bank account has been checked. Pending Verification means the check has not finished.",
                    "Whether the investor's bank account has been checked. Click the badge for the result of the check."]
  }.freeze

  # The status to show for a KYC. The two flags first: submission_status was added later without filling in existing
  # KYCs, so thousands of verified ones still read "not_sent" there (as AdvisorKycStatusReport#kyc_status_for)
  # @return [String] a key of InvestorKyc.submission_statuses
  def kyc_shown_status(investor_kyc)
    return "verified" if investor_kyc.verified
    return "completed" if investor_kyc.completed_by_investor

    investor_kyc.submission_status
  end

  # The (i) icon beside a label on the KYC page. Needs data-controller="tooltip" around it.
  # @param field [Symbol] :status or a key of KYC_FIELD_HELP
  # @param investor_facing [Boolean] the reader is the investor (logged in, or on the emailed link)
  def kyc_help_icon(investor_kyc, field, investor_facing:)
    texts = field == :status ? KYC_STATUS_HELP.fetch(kyc_shown_status(investor_kyc)) : KYC_FIELD_HELP.fetch(field)
    text = investor_facing ? texts.first : texts.last
    # tabindex: the text can be reached by keyboard and by a tap on a phone
    tag.i(class: "ti ti-info-circle text-muted ms-1", tabindex: 0, role: "img", title: text, aria: { label: text },
          data: { bs_toggle: "tooltip", bs_container: "body", kyc_help: field })
  end

  # The "UnVerify" confirm popup: what stops, and that the investor still can't edit (Re-open KYC does that)
  # @return [Hash] data attributes for the button (click->confirm#popup)
  def unverify_confirm_data
    cards = [
      [:amber, "ti-user-x", "Verification is removed", "The status goes back to Completed until someone verifies it again."],
      [:red, "ti-player-pause", "Some work pauses until then", "Payouts to this investor, and documents that need a verified KYC."],
      [:grey, "ti-lock", "The investor still can't edit it", "Nobody is emailed. To let the investor make changes, use Re-open KYC instead."]
    ]
    { action: "click->confirm#popup", title: "UnVerify KYC", msg: action_summary(cards).to_str, method: "put" }
  end

  # The "Generate AML Report" confirm popup: the shared Immediate Actions cards (ReportBuilderHelper#action_summary)
  # saying who gets screened, where the PDF lands, what happens to the AML status and how long it takes.
  # Mirrors InvestorKyc#generate_aml_report → GenerateAmlReportJob → AmlReportAsyncDownloadJob.
  # @param investor_kyc [InvestorKyc]
  # @return [Hash] data attributes for the button (click->confirm#popup)
  def aml_report_confirm_data(investor_kyc)
    # Who is screened: the KYC holder, plus anyone listed in the "additional_aml_report_attributes" custom field
    extra = investor_kyc.custom_fields["additional_aml_report_attributes"].to_s.split(",").count(&:present?)
    sent = ["name", ("PAN" if investor_kyc.PAN.present?), ("date of birth" if investor_kyc.birth_date.present?)].compact.to_sentence
    screen_desc = "Sends the #{sent} to the AML screening service."
    screen_desc += " Also screens #{pluralize(extra, 'more person', plural: 'more people')} from Additional AML report attributes." if extra.positive?
    screen_card = if investor_kyc.full_name.present?
                    [:blue, "ti-shield-search", "Screens #{investor_kyc.full_name}", screen_desc]
                  else
                    # generate_aml_report does nothing without a full name — say so rather than promise a report
                    [:red, "ti-alert-triangle", "Nothing will be screened", "This KYC has no full name. Add one first."]
                  end

    # What happens to the KYC's AML status (AmlReportAsyncDownloadJob#process_completed_report)
    status_card = if investor_kyc.aml_manual_override?
                    [:grey, "ti-lock", "AML status stays as you set it",
                     "Your manual override (#{investor_kyc.aml_status.to_s.titleize.presence || 'none'}) is kept; the report shows its own result."]
                  else
                    [:amber, "ti-shield-check", "May update the AML status",
                     "A potential match always sets it; otherwise only if empty (now: #{investor_kyc.aml_status.to_s.titleize.presence || 'not set'})."]
                  end

    cards = [
      screen_card,
      [:green, "ti-file-certificate", "Saves the report as a PDF", "Listed under the AML Reports tab of this KYC."],
      status_card,
      [:grey, "ti-clock", "Takes a few minutes", "You can leave the page — you'll get an alert when it's ready."]
    ]
    { action: "click->confirm#popup", title: "Generate AML Report", msg: action_summary(cards).to_str, method: "put" }
  end
end
