# The Stakeholder Users list's columns: the firm's own choice (Configure Grids / the columns icon), else
# InvestorAccess::LIST_COLUMNS. One place builds the header so the full table and the single rows that
# create/update turbo streams render agree on the columns.
module InvestorAccessesHelper
  # The topics offered in the Stakeholder User form's Notification Topics list => what each one covers.
  # These are the with_tag: values the notification senders pass to Investor#notification_users, matched
  # against InvestorAccess#tag_list (InvestorAccess.subscribed_to). A sender with a new topic adds it here.
  NOTIFICATION_TOPICS = {
    "CapitalCall" => "Capital call notices and remittance confirmations",
    "Distribution" => "Distribution payment notices",
    "KYC" => "KYC requests and reminders",
    "Approval" => "Approval requests",
    "Deal" => "Deal stage updates",
    "InvestmentOpportunity" => "New investment opportunity alerts",
    "SecondarySale" => "Secondary sale interest and SPA notices",
    "Kpi" => "KPI reporting requests and reminders"
  }.freeze

  # @param records [Enumerable<InvestorAccess>] the rows shown, used to find the firm when no entity is given
  # @param entity [Entity, nil] the firm whose saved columns apply
  # @param on_investor_page [Boolean] true on an investor's own page, where the stakeholder column is dropped
  # @return [RansackTableHeader]
  def investor_access_table_header(records: [], entity: nil, on_investor_page: false)
    RansackTableHeader.new(InvestorAccess, q: nil, turbo_frame: "_top", records:, entity:, current_user:,
                                           default_columns_map: InvestorAccess::LIST_COLUMNS,
                                           # Sorting stays client-side (jQuery DataTables), as before
                                           sortable: false,
                                           excluded_columns: (InvestorAccess::INVESTOR_PAGE_EXCLUDED_COLUMNS if on_investor_page))
  end

  # ── The Users tab's three views (stakeholder and portfolio company pages) ──────────────────────────────
  # cards = one card per user (3 per row), rows = one full-width row per user, grid = the table above.
  INVESTOR_USERS_VIEWS = %w[cards rows grid].freeze
  # Set by the investor-users-view Stimulus controller when the user clicks a view button
  INVESTOR_USERS_VIEW_COOKIE = "investor_users_view".freeze

  # Columns the card / full-width row already shows in its header (name, type, approval badge)
  INVESTOR_USER_HEADER_ATTRIBUTES = %w[user_link access_type approved].freeze
  # Columns the full-width row shows in its fixed Contact and Notifications zones
  INVESTOR_USER_WIDE_ROW_ATTRIBUTES = %w[email_with_cc phone_with_code email_enabled_with_topics
                                         user_whatsapp_enabled].freeze

  # An icon per known column, so each card line is labelled like the rest of the app; custom fields get a dot
  INVESTOR_USER_FIELD_ICONS = {
    "email_with_cc" => "ti-mail", "email" => "ti-mail",
    "email_enabled_with_topics" => "ti-bell", "email_enabled" => "ti-bell",
    "phone_with_code" => "ti-phone",
    "user_whatsapp_enabled" => "ti-brand-whatsapp", "whatsapp_enabled" => "ti-brand-whatsapp",
    "granter_name" => "ti-user-shield", "investor_link" => "ti-building", "investor_name" => "ti-building"
  }.freeze

  # The view the Users tab opens on: the one the user last picked in this browser, else Cards
  # @return [String] one of INVESTOR_USERS_VIEWS
  def investor_users_view
    choice = cookies[INVESTOR_USERS_VIEW_COOKIE]
    INVESTOR_USERS_VIEWS.include?(choice) ? choice : "cards"
  end

  # The lines of a user's card: the grid's own columns (Configure Grids), minus those shown elsewhere on the
  # card, with blank values left out. Values are worked out the way RansackTableRow fills a grid cell, so a
  # card never disagrees with the grid.
  # @param investor_access [InvestorAccessDecorator] the user, decorated (the link/badge columns live there)
  # @param columns [Hash{String=>String}] label => "attribute[;css]" from investor_access_table_header
  # @param skip [Array<String>] attributes not to list
  # @return [Array<Array(String, String, Object)>] [label, icon class, value to print]
  def investor_user_fields(investor_access, columns, skip: INVESTOR_USER_HEADER_ATTRIBUTES)
    # Shared with the KYC tab's cards (GridCardHelper), with this tab's icons
    grid_card_fields(investor_access, columns, skip:, icons: INVESTOR_USER_FIELD_ICONS)
  end

  # Up to two initials for the avatar circle, from the user's name (or their email when the name is blank)
  # @return [String] e.g. "AA" for "AK Advisors"
  def investor_user_initials(investor_access)
    name = investor_access.user&.name.presence || investor_access.email.to_s
    name.split(/[\s@._-]+/).compact_blank.first(2).map(&:first).join.upcase
  end

  # The Approved / Not approved badge in a card's or full-width row's header
  def investor_user_approval_badge(investor_access)
    # Approved: platform access + notifications on; not approved: a contact only
    label, icon, colour = if investor_access.approved
                            %w[Approved ti-user-check success]
                          else
                            ["Not approved", "ti-user-pause", "secondary"]
                          end
    tag.span(class: "badge bg-#{colour}-subtle text-#{colour} text-nowrap") do
      safe_join([tag.i(class: "ti #{icon}"), " ", label])
    end
  end

  # The full-width row's Notifications zone: one badge for email (with its topics), one for WhatsApp
  def investor_user_notification_badges(investor_access)
    # Email: on with the subscribed topics (none listed = every topic), or off
    topics = investor_access.tag_list.to_s.split(",").map(&:strip).compact_blank
    email = if investor_access.email_enabled
              notification_badge("success", "ti-mail", "Email · #{topics.any? ? topics.join(', ') : 'all topics'}")
            else
              notification_badge("secondary", "ti-mail-off", "Email off")
            end
    # WhatsApp: the user's own switch, as the grid's "WhatsApp Enabled (User)" column shows
    whatsapp = if investor_access.user&.whatsapp_enabled
                 notification_badge("success", "ti-brand-whatsapp", "WhatsApp on")
               else
                 notification_badge("secondary", "ti-brand-whatsapp", "WhatsApp off")
               end
    safe_join([email, whatsapp])
  end

  private

  # A small theme-coloured badge with a leading icon
  def notification_badge(colour, icon, text)
    tag.span(class: "badge bg-#{colour}-subtle text-#{colour}") { safe_join([tag.i(class: "ti #{icon}"), " ", text]) }
  end
end
