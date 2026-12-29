# frozen_string_literal: true

# Who can see a deal: each investor (and whether Bulk Nudge would reach them, and if not why), the firm's own staff, and the files in the deal's two
# folders (list_deal_pipeline, view access). Read only; names only, never an email address.
#
# DealInvestorNudge#rows gives the same answer with several queries for each investor. Here the contacts are read once, and the access rule itself
# (Investor#notifiable_user?) is asked only of contacts who could pass it: those somebody gave access to. At most MAX_CHECKS are asked; an investor
# past that is said to be "not checked".
class DealAccessCheck
  MAX_INVESTORS = 200
  MAX_CHECKS = 40
  MAX_STAFF = 100
  MAX_FILES = 50
  TOPIC = "Deal"
  NOT_CHECKED = "not checked"
  NUDGE_NOTE = "Bulk Nudge is on the deal page. It writes only to users who can see the deal. This lookup sends nothing."
  # WithDataRoom#access_rights_changed copies a deal's access to the data room folder, and to no other folder
  DATA_ROOM_NOTE = "Access given to the deal is copied to this folder: investors who can see the deal see these files."
  DOCUMENTS_NOTE = "A separate folder with its own access. Access given to the deal does not open it to investors."
  SOME_HIDDEN = "Some files here are not open to you and are left out."

  def initialize(user:, deal:, rows:)
    @user = user
    @deal = deal
    @rows = rows
    @checks_left = MAX_CHECKS
  end

  # @return [Hash]
  def call
    listed = @rows.includes(:investor).order(:investor_name, :id).limit(MAX_INVESTORS + 1).to_a
    { deal: @deal.name, rows: listed.first(MAX_INVESTORS).map { |row| investor_row(row) }, limited: listed.size > MAX_INVESTORS, **staff, **files, note: NUDGE_NOTE }
  end

  private

  # ---- Who was given access --------------------------------------------------------------------------------------------------------------

  # [user id, investor id] of every right given on the deal
  def grants = @grants ||= AccessRight.where(owner_type: "Deal", owner_id: @deal.id).pluck(:user_id, :access_to_investor_id)
  def user_grants = @user_grants ||= grants.filter_map(&:first).to_set
  def investor_grants = @investor_grants ||= grants.filter_map(&:last).to_set

  # ---- Investors -------------------------------------------------------------------------------------------------------------------------

  # investor id => approved contacts who have a login, the ones a nudge could go to first
  def contacts
    @contacts ||= InvestorAccess.approved.where(investor_id: @rows.unscope(:order).select(:investor_id)).includes(user: %i[roles entity]).select(&:user)
                                .group_by(&:investor_id).transform_values { |list| list.sort_by { |access| nudge_ready?(access) ? 0 : 1 } }
  end

  # As InvestorAccess.subscribed_to and DealInvestorNudge#nudgeable_accesses: follows deals (or everything), and emails are on
  def nudge_ready?(access)
    topics = access.tag_list.to_s
    access.email_enabled && access.email.present? && (topics.blank? || topics.downcase.include?(TOPIC.downcase))
  end

  # The contacts the access rule could say yes to: named on the deal themselves, contact of an investor who is, or staff of the deal's own firm.
  # Everybody else has nothing that opens the deal, so nothing more is asked about them
  def possible_users
    @possible_users ||= begin
      users = contacts.values.flatten.map(&:user).uniq
      through = investor_grants.any? ? InvestorAccess.approved.where(user_id: users.map(&:id), investor_id: investor_grants.to_a).distinct.pluck(:user_id) : []
      user_grants + through + users.select { |user| user.entity_id == @deal.entity_id || user.support? }.map(&:id)
    end
  end

  # The first contact who can see the deal; :not_checked once the checks are used up
  def first_who_can_see(row)
    contacts.fetch(row.investor_id, []).each do |access|
      next unless possible_users.include?(access.user_id)
      return :not_checked if @checks_left.zero?

      @checks_left -= 1
      return access if row.investor.notifiable_user?(access.user, @deal)
    end
    nil
  end

  def investor_row(row)
    access = first_who_can_see(row)
    unknown = access == :not_checked
    # Contacts a nudge could go to come first, so the first who can see the deal settles both questions
    reached = !unknown && !row.declined? && access.present? && nudge_ready?(access)
    { id: row.id, investor_name: row.investor_name, status: row.status, can_see_deal: unknown ? NOT_CHECKED : access.present?,
      nudge_would_reach: unknown && !row.declined? ? NOT_CHECKED : reached, why_not: (why_not(row, access) unless reached), view_link: "/deal_investors/#{row.id}" }
  end

  def why_not(row, access)
    return "Declined: a nudge leaves them out" if row.declined?
    return "More investors than can be checked at once: open Bulk Nudge on the deal page" if access == :not_checked
    return "The users who can see the deal have emails switched off or do not follow deal emails" if access
    return "No approved user with a login" if contacts.fetch(row.investor_id, []).empty?
    return "Access was given, but none of its users can open the deal: Deals may be switched off for them" if investor_grants.include?(row.investor_id)

    "None of its users has been given access to this deal"
  end

  # ---- Our own staff ---------------------------------------------------------------------------------------------------------------------

  def staff
    # Fund Advisors who work in the firm are its staff too, wherever they are switched to now
    people = team.users.where(active: [true, nil]).includes(:roles, :entity).order(:first_name, :last_name, :id).limit(MAX_STAFF + 1).to_a
    can, cannot = people.first(MAX_STAFF).reject(&:support?).partition { |person| can_open?(person) }
    { staff_who_can_open: can.map { |person| { name: person.full_name, why: team.role?(person, :company_admin) ? "company admin" : "given access to the deal" } },
      staff_who_cannot_open: cannot.map(&:full_name), staff_list_cut: people.size > MAX_STAFF }
  end

  # DealPolicy#show?. It asks for a right in the person's own name, so it is not asked of somebody who has none
  def can_open?(person)
    return false unless team.role?(person, :company_admin) || user_grants.include?(person.id)

    # As they act inside this firm: an advisor switched to another client would be refused as a stranger
    DealPolicy.new(team.as_staff(person), @deal).show?
  end

  def team = @team ||= EntityStaff.for(@deal.entity)

  # ---- Files -----------------------------------------------------------------------------------------------------------------------------

  def files
    # Read as they are: Deal#deal_documents_folder would create the folder when it is missing
    data_room = Folder.find_by(id: @deal.data_room_folder_id)
    documents = Folder.children_of(@deal.document_folder_id).find_by(name: "Deal Documents", owner: @deal) if @deal.document_folder_id
    { data_room: folder_files(data_room, DATA_ROOM_NOTE), deal_documents: folder_files(documents, DOCUMENTS_NOTE) }
  end

  def folder_files(folder, note)
    return { files: [], note: "This folder has not been made yet" } unless folder

    list = Document.where(folder_id: folder.subtree_ids).unscope(:order).order(:name, :id).limit(MAX_FILES + 1).includes(:folder, :owner).to_a
    visible = list.first(MAX_FILES).select { |document| openable?(document) }
    { folder: folder.name, files: visible.map(&:name), list_cut: list.size > MAX_FILES, note: [note, (SOME_HIDDEN if visible.size < [list.size, MAX_FILES].min)].compact.join(" ") }
  end

  # DocumentPolicy#show?, asking once for each owner whether the user may see it
  def openable?(document)
    @owner_visibility ||= {}
    policy = Pundit.policy(@user, document)
    policy.owner_visibility = @owner_visibility
    policy.show?
  end
end
