module AccessRightsHelper
  # The Grant Access / Edit forms open as a popup when loaded into a list's
  # "new_access_right" frame (access_rights/_form_shell). A save that fails
  # validation comes back from the popup's body frame and must stay a popup too.
  # Anything else (the standalone /new or /edit page) keeps the page card.
  def access_right_form_in_popup?
    turbo_frame_request_id.in?(%w[new_access_right new_access_right_body])
  end

  # Edit (permissions only) is offered on a grant to a specific user — an
  # employee or fund advisor. ApplicationPolicy reads the permissions only from
  # such a grant; on a stakeholder / category / tag grant they do nothing, so
  # editing them there would change nothing.
  # The policy check is AccessRightPolicy#edit? (-> update? -> the owner's
  # update?). A list's rows mostly share one owner, so the answer is memoised
  # per owner rather than re-run for every row.
  def access_right_editable?(access_right)
    return false if access_right.user_id.blank? || access_right.deleted_at.present?

    @access_right_editable ||= {}
    key = [access_right.entity_id, access_right.owner_type, access_right.owner_id]
    return @access_right_editable[key] if @access_right_editable.key?(key)

    @access_right_editable[key] = policy(access_right).edit?
  end

  def initialize_from_params(access_right_params)
    access_rights = []
    # owner = nil

    if access_right_params[:access_to_category].present?
      # We get multiple categories to be given access at the same time
      return create_from_category(access_right_params)
    elsif access_right_params[:tag_list].present?
      # We get multiple categories to be given access at the same time
      return create_from_tag_list(access_right_params)
    elsif access_right_params[:access_to_investor_id].present?
      # We get multiple investors to be given access at the same time
      return create_from_investor(access_right_params)
    elsif access_right_params[:user_id].present?
      # We get multiple investors to be given access at the same time
      return create_from_user(access_right_params)
    else
      Rails.logger.debug { "AccessRightsHelper:  default called with #{access_right_params}" }
      # This is not for access_to_category or access_to_investor_id
      access_right = AccessRight.new(access_right_params)
      access_right.entity_id = access_right.owner&.entity_id || current_user.entity_id
      authorize access_right
      access_rights << access_right
      # owner = access_right.owner
    end

    access_rights
  end

  private

  def create_from_investor(access_right_params)
    Rails.logger.debug { "AccessRightsHelper:  create_from_investor called with #{access_right_params}" }
    access_rights = []
    # owner = nil

    if access_right_params[:access_to_investor_id].present?
      # We get multiple investors to be given access at the same time
      # owner = AccessRight.new(access_right_params).owner
      access_right_params[:access_to_investor_id].each do |investor_id|
        # next if investor_id.blank? # Sometimes we get a blank

        access_right = AccessRight.new(access_right_params)
        access_right.access_to_investor_id = investor_id
        access_right.entity_id = access_right.owner&.entity_id || current_user.entity_id
        authorize access_right
        # owner.access_rights << access_right
        access_rights << access_right
      end
    end

    access_rights
  end

  def create_from_user(access_right_params)
    Rails.logger.debug { "AccessRightsHelper:  create_from_user called with #{access_right_params}" }
    access_rights = []
    # owner = nil

    if access_right_params[:user_id].present?
      # We get multiple investors to be given access at the same time
      # owner = AccessRight.new(access_right_params).owner
      access_right_params[:user_id].each do |user_id|
        # next if investor_id.blank? # Sometimes we get a blank

        access_right = AccessRight.new(access_right_params)
        access_right.user_id = user_id
        access_right.entity_id = access_right.owner&.entity_id || current_user.entity_id
        authorize access_right
        # owner.access_rights << access_right
        access_rights << access_right
      end
    end

    access_rights
  end

  def create_from_category(access_right_params)
    Rails.logger.debug { "AccessRightsHelper:  create_from_category called with #{access_right_params}" }
    access_rights = []
    # owner = nil

    if access_right_params[:access_to_category].present?
      # We get multiple categories to be given access at the same time
      access_right_params[:access_to_category].each do |category|
        # Get the investors with this category for the entity
        current_user.entity.investors.where(category: category.strip).find_each do |investor|
          # For each investor, create an access right
          access_right = AccessRight.new(access_right_params)
          # We will remove the category and add the investor_id
          access_right.access_to_category = nil
          access_right.access_to_investor_id = investor.id
          access_right.entity_id = access_right.owner&.entity_id || current_user.entity_id
          authorize access_right
          # owner.access_rights << access_right
          access_rights << access_right
        end
      end
    end

    access_rights
  end

  def create_from_tag_list(access_right_params)
    Rails.logger.debug { "AccessRightsHelper:  create_from_tag_list called with #{access_right_params}" }
    access_rights = []
    # owner = nil

    if access_right_params[:tag_list].present?
      # We get multiple categories to be given access at the same time
      # Blank pieces dropped: an empty tag became LIKE '%%' and granted every investor of the firm
      access_right_params[:tag_list].split(",").map(&:strip).compact_blank.uniq(&:downcase).each do |tag|
        wanted = tag.downcase
        # Get the investors with this tag for the entity. The LIKE is only a prefilter ("Fund I" is inside
        # "Fund II"): keep investors carrying exactly this tag, read the way tags are read everywhere
        # (comma-split, stripped), ignoring case like the column's collation.
        # Worked example CORE-COV-1 — features/security/tag_grant_exact_match.feature
        current_user.entity.investors.where("tag_list like :tag", { tag: "%#{tag}%" }).find_each do |investor|
          next unless investor.tag_list.to_s.split(",").any? { |t| t.strip.downcase == wanted }

          # For each investor, create an access right
          access_right = AccessRight.new(access_right_params)
          # We will remove the category and add the investor_id
          access_right.access_to_category = nil
          access_right.access_to_investor_id = investor.id
          access_right.entity_id = access_right.owner&.entity_id || current_user.entity_id
          authorize access_right
          # owner.access_rights << access_right
          access_rights << access_right
        end
      end
    end

    access_rights
  end
end
