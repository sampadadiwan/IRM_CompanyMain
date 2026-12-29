# Where a quick-added document may go: the record it is linked to and the folders of that record the
# user may pick (the Quick add popup's Document tab). Shared by the popup, which lists the folders, and
# DocumentsController#create, which re-checks the one picked - it arrives from the browser.
class QuickCaptureDocument
  # Quick add's record types that hold documents of their own (WithFolder). A document always goes on a
  # record, so unlike a task, note or event it has no "Just for me".
  OWNER_TYPES = (QuickCaptureOwner::ATTACHABLE_TYPES -
                 %w[Document SideLetterObligation ComplianceRegisterItem Valuation Entity]).freeze

  # Records whose documents are shared with their own investor as soon as they are uploaded
  # (WithFolder#grant_access_rights_to_investor), or because they may open the record (an interest)
  INVESTOR_SHARED_TYPES = %w[CapitalCommitment CapitalRemittance InvestorKyc ExpressionOfInterest].freeze

  attr_reader :user, :owner

  def self.accepts?(owner)
    owner.present? && OWNER_TYPES.include?(owner.class.polymorphic_name)
  end

  # owner: a record already resolved for this user (QuickCaptureOwner.resolve), or nil
  def initialize(user, owner)
    @user = user
    @owner = owner
  end

  def accepted?
    self.class.accepts?(owner)
  end

  # The record's documents folder, then its subfolders in path order. Only this record's own: a fund's
  # tree also holds its commitments' and calls' folders, which belong to those records.
  # Empty while the record has no folder yet - this never creates one (the save does).
  def folders
    @folders ||= main_folder ? [main_folder, *subfolders] : []
  end

  # The picker is only worth showing when there is something to pick
  def choice?
    folders.size > 1
  end

  # The folder to save into: the one picked if it is on the list, the record's main folder when none was
  # picked, or nil for anything else (another record's folder, another firm's, a private one)
  def folder_for(folder_id)
    return owner.document_folder if folder_id.blank?

    folders.find { |folder| folder.id == folder_id.to_i }
  end

  # Ids of the listed folders that stakeholders have been given access to: their documents are shared too
  # (Document#setup_access_rights copies the folder's rights)
  def shared_folder_ids
    @shared_folder_ids ||= shared_with_stakeholders(folders.map(&:id))
  end

  # Will a document in the record's main folder be shared? A record with no folder yet gets one on the save,
  # which takes the access of the folder above it (Folder#set_parent_permissions): so ask the nearest one there is
  def main_folder_shared?
    return shared_folder_ids.include?(main_folder.id) if main_folder

    nearest = nearest_existing_folder
    nearest.present? && shared_with_stakeholders([nearest.id]).any?
  end

  # The investor who will see whatever is uploaded to this record, or nil
  def shared_with_investor
    owner.investor if INVESTOR_SHARED_TYPES.include?(owner.class.polymorphic_name)
  end

  # Names this record expects its documents to have (KYC and commitment document lists), as suggestions
  def names
    return [] unless owner.respond_to?(:document_list)

    # A few models return the comma-separated setting itself; "Other" is the full form's free-text option
    list = owner.document_list
    list = list.split(",") if list.is_a?(String)
    Array(list).map(&:strip).compact_blank.uniq - ["Other"]
  end

  private

  def shared_with_stakeholders(folder_ids)
    rights = AccessRight.where(owner_type: "Folder", owner_id: folder_ids)
    rights.where.not(access_to_investor_id: nil).or(rights.where.not(access_to_category: [nil, ""]))
          .unscope(:order).distinct.pluck(:owner_id)
  end

  # "/Investors/Acme/KPIs/Q2" → the deepest of "/Investors", "/Investors/Acme", … that exists
  def nearest_existing_folder
    return if owner.folder_path.blank?

    names = owner.folder_path.split("/").compact_blank
    paths = names.each_index.map { |index| "/#{names[0..index].join('/')}" }
    Folder.where(entity_id: owner.entity_id, full_path: paths).reorder(level: :desc, id: :desc).first
  end

  def main_folder
    @main_folder ||= Folder.find_by(id: owner.document_folder_id) if accepted? && owner.document_folder_id
  end

  def subfolders
    scope = main_folder.descendants.where(owner:)
    # A private folder's documents open only for company admins (DocumentPolicy#show?)
    scope = scope.where(private: [false, nil]) unless user.has_cached_role?(:company_admin)
    holding_others = folder_ids_holding_other_records
    scope.reorder(:full_path).reject { |folder| holding_others.include?(folder.id) }
  end

  # "Capital Calls" and "Capital Call 1" under a fund are the fund's in name only: they are there to hold the
  # calls' and remittances' own folders. Every folder above another record's folder, read from its ancestry.
  def folder_ids_holding_other_records
    others = main_folder.descendants.where.not(owner_id: owner.id)
                        .or(main_folder.descendants.where.not(owner_type: owner.class.polymorphic_name))
    others.unscope(:order).distinct.pluck(:ancestry).flat_map { |path| path.to_s.split("/").map(&:to_i) }.to_set
  end
end
