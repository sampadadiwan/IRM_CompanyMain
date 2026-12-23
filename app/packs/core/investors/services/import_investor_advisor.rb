class ImportInvestorAdvisor < ImportUtil
  STANDARD_HEADERS = ["Email", "Add To", "Name", "Stakeholder", "Allowed Roles", "Notification Topics"].freeze

  def standard_headers
    STANDARD_HEADERS
  end

  # Notification Topics came later than the other columns: optional, so a sheet made before it still imports
  # (a missing standard column otherwise fails the whole upload - ImportUtil#validate_headers)
  def optional_standard_headers
    ["Notification Topics"]
  end

  def save_row(user_data, import_upload, _custom_field_headers, _ctx)
    # puts "processing #{user_data}"
    saved = true
    email = user_data['Email']
    investor_name = user_data['Stakeholder']
    allowed_roles = user_data['Allowed Roles'].present? ? user_data['Allowed Roles'].downcase.split(',').map(&:strip) : %w[employee investor]
    # Finding 2: Validate roles in the import spreadsheet against the whitelist.
    invalid_roles = allowed_roles - InvestorAdvisor::ALLOWED_ADVISOR_ROLES
    raise "Invalid roles in 'Allowed Roles' column: #{invalid_roles.join(', ')}" if invalid_roles.any?

    # Read before anything is saved, so a bad topic fails the row cleanly. Saved on the advisor's access to
    # the stakeholder, which only Add To creates - so topics without it would be silently dropped.
    notification_topics = InvestorAccess.parse_notification_topics(user_data['Notification Topics'])
    raise "Notification Topics need 'Add To' and 'Name': they are set on the advisor's access to the stakeholder, which is given only then" if notification_topics && (user_data['Add To'].blank? || user_data['Name'].blank?)

    # Finding 2: Ensure 'company_admin' can only be granted by a company admin during import.
    # R1b: the importer must be a company admin OF THIS IMPORT'S ENTITY. Roles are global in rolify,
    # so has_cached_role? alone was true for an admin of any tenant.
    # Worked example R1b — openspec/changes/fix-tenant-isolation-batch1/report.md#verification
    if allowed_roles.include?('company_admin')
      importer = User.find(import_upload.user_id)
      admin_here = (importer.has_cached_role?(:company_admin) &&
                    (importer.entity_id == import_upload.entity_id ||
                     (importer.entity_type == "Group Company" && importer.entity.child_ids.include?(import_upload.entity_id)))) ||
                   # The job runs later: a Fund Advisor who uploaded as company_admin may have switched
                   # away by then, so their company_admin grant on this entity counts too.
                   InvestorAdvisor.where(user_id: importer.id, entity_id: import_upload.entity_id)
                                  .any? { |grant| Array(grant.allowed_roles).map(&:to_s).include?("company_admin") }
      raise "Role 'company_admin' can only be granted by a company admin of #{import_upload.entity&.name}" unless admin_here
    end

    entity = import_upload.entity
    # Guard the lookup - every line below dereferences the investor, so a name
    # that does not match would otherwise fail with a bare NoMethodError on nil
    raise "Stakeholder must be specified" if investor_name.to_s.strip.blank?

    investor = entity.investors.where(investor_name:).first
    raise "Stakeholder not found: #{investor_name}" unless investor

    pre_process_investor_account(user_data, entity)

    investor_advisor = InvestorAdvisor.where(email:, entity_id: investor.investor_entity_id).first

    if investor_advisor.present?
      Rails.logger.debug { "investor_advisor with email already exists for entity #{investor.investor_entity_id}" }
    else
      Rails.logger.debug user_data
      investor_advisor = InvestorAdvisor.new(email:, entity_id: investor.investor_entity_id, created_by_id:
                            import_upload.user_id, import_upload_id: import_upload.id, allowed_roles:, permissions: investor.investor_entity.permissions, extended_permissions: %i[investor_kyc_read investor_read], owner_name: user_data['Name'])

      saved = investor_advisor.save!
    end

    add_to_owner(user_data, import_upload, investor_advisor, investor, notification_topics:)
    saved
  end

  # The advisor's firm: matched by name among the firms this company already works with, then among all
  # advisory firms on the platform, else new (CreateInvestorAdvisorEntity)
  def pre_process_investor_account(user_data, company)
    user = User.find_by(email: user_data["Email"])
    return if user.present?

    entity_result = CreateInvestorAdvisorEntity.call(name: user_data["Advisor Entity"], primary_email: user_data["Email"],
                                                     known_firms: InvestorAdvisor.advisor_firms_for(company))
    raise "Error creating entity: #{entity_result[:errors]}" unless entity_result.success?

    entity = entity_result[:entity]

    user_result = FetchOrCreateUser.call(email: user_data["Email"],
                                         first_name: user_data["First Name"],
                                         last_name: user_data["Last Name"],
                                         entity_id: entity.id,
                                         role: :investor_advisor)
    raise "Error creating user: #{user_result[:errors]}" unless user_result.success?
  end

  # notification_topics: the canonical tag_list for the advisor's access to the stakeholder, or nil to leave it
  def add_to_owner(user_data, import_upload, investor_advisor, investor, notification_topics: nil)
    Rails.logger.debug { "######## add_to_owner #{user_data['Name']} #{import_upload.owner}" }

    if user_data["Add To"].present? && user_data["Name"].present?
      if user_data["Add To"] == "Fund"
        # If fund name is present, add this investor_advisor to the fund
        Rails.logger.debug { "######## Fund present in import row #{user_data['Name']}" }
        owner = Fund.where(entity_id: import_upload.entity_id, name: user_data["Name"]).first
      elsif user_data["Add To"] == "Secondary Sale"
        # If secondary sale name is present, add this investor_advisor to the secondary sale
        Rails.logger.debug { "######## Secondary Sale present in import row #{user_data['Name']}" }
        owner = SecondarySale.where(entity_id: import_upload.entity_id, name: user_data["Name"]).first
      else
        # If Add To is not recognized, raise an error
        Rails.logger.debug { "######## Add To not recognized in import row #{user_data['Name']}" }
        raise "Add To '#{user_data['Add To']}' not recognized. Use 'Fund' or 'Secondary Sale'"
      end

      if owner
        # Give the investor_advisor access rights as an investor_advisor to the Fund or SecondarySale
        ar_result = CreateAccessRightForInvestorAdvisor.call(entity_id: investor_advisor.entity_id,
                                                             owner: owner,
                                                             user_id: investor_advisor.user_id,
                                                             access_type: owner.class.name,
                                                             metadata: "investor_advisor")
        raise "Error creating AccessRight: #{ar_result[:errors]}" unless ar_result.success?

        # Give this user investor access in the investor
        user = investor_advisor.user
        inv_access_result = CreateInvestorAccessForInvestorAdvisor.call(investor: investor,
                                                                        user: user,
                                                                        entity_id: import_upload.entity_id,
                                                                        granted_by_user_id: import_upload.user_id)
        raise "Error creating Investor Access: #{inv_access_result[:errors]}" unless inv_access_result.success?

        # Only when the sheet gives topics: a blank cell keeps an existing access's topics as they are
        inv_access_result[:investor_access].update!(tag_list: notification_topics) if notification_topics

      else
        Rails.logger.debug { "Specified #{user_data['Add To']} #{user_data['Name']} not found" }
        raise "#{user_data['Add To']} #{user_data['Name']} not found"
      end
    end
  end
end
