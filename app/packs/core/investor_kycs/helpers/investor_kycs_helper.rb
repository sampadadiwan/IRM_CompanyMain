# The KYC tab on a stakeholder's page: Cards (one card per KYC, 3 per row) or Grid (the RansackTable). Only the
# stakeholder page asks for the switch (it adds kyc_cards=true to the tab's URL); the commitment page's KYC tab
# and the firm-wide KYC list load the same URL without it and stay a grid. Modelled on the Users tab
# (InvestorAccessesHelper), and switched in the page by the same Stimulus controller.
module InvestorKycsHelper
  # cards = one card per KYC, grid = the table
  INVESTOR_KYCS_VIEWS = %w[cards grid].freeze
  # Set by the view-switch Stimulus controller when the user clicks a view button
  INVESTOR_KYCS_VIEW_COOKIE = "investor_kycs_view".freeze
  # The URL param the stakeholder page's KYC tab adds to ask for the Cards / Grid switch
  KYC_CARDS_PARAM = :kyc_cards

  # Columns a card does not list: those its header already shows (name, type, and the status badge built from
  # completed + verified), and the stakeholder's name, which is the page's own (every card would repeat it)
  INVESTOR_KYC_HEADER_ATTRIBUTES = %w[full_name kyc_type completed_by_investor verified
                                      investor_name investor_link].freeze

  # An icon per known column, so each card line is labelled like the rest of the app; custom fields get a dot
  INVESTOR_KYC_FIELD_ICONS = {
    "aml_status" => "ti-shield-search", "expired" => "ti-calendar-x",
    "ckyc_status_label" => "ti-id-badge-2", "onboarding_status" => "ti-robot",
    "entity_name" => "ti-building"
  }.freeze

  # True when this KYC list may offer Cards: the stakeholder page asked for it, it is that stakeholder's
  # list, and the viewer is on the fund side (investors keep their own grid)
  # @return [Boolean]
  def investor_kyc_cards_offered?(investor)
    params[KYC_CARDS_PARAM].to_s == "true" && investor.present? && !current_user.curr_role_investor?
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
end
