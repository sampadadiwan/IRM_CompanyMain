module WithDataRoom
  extend ActiveSupport::Concern

  included do
    belongs_to :data_room_folder, class_name: "Folder", dependent: :destroy, optional: true
    after_create :create_data_room
  end

  def create_data_room
    unless destroyed?
      self.data_room_folder ||= document_folder.children.where(entity_id:, name: data_room_name, folder_type: :regular, owner: self).first_or_create
      save
    end
  end

  def data_room_name
    "Data Room"
  end

  # When an access right is created/updated/deleted on the fund or investment opportunity, we need to reflect that on the data room folder
  def access_rights_changed(access_right)
    ar = AccessRight.where(id: access_right.id).first
    # An Onboard-only grant is not access to the fund's documents
    return if ar&.onboard_only?

    if ar && ar.entity_id == entity_id
      # Add this ar to the data room
      data_room_ar = ar.dup
      data_room_ar.owner = data_room_folder
      data_room_ar.cascade = true
      data_room_ar.save
    elsif data_room_folder
      # Remove this ar from the data room
      data_room_folder.access_rights.where(access_to_investor_id: access_right.access_to_investor_id, access_to_category: access_right.access_to_category, user_id: access_right.user_id).find_each(&:destroy)
    end
  end
end
