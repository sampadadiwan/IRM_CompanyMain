# Creates logins for a firm's own employees from a sheet: the bulk form of Users › New User.
# There is no Employee model: the rows become Users of the upload's entity. Users are not stamped with the
# upload, so its screen lists no records and Delete Imported Data never removes a login.
class ImportEmployee < ImportUtil
  # Users' custom fields are set on the user form, never created from a sheet's columns
  step nil, delete: :create_custom_fields

  STANDARD_HEADERS = ["First Name", "Last Name", "Email", "Country Code", "Phone", "Department", "Roles", "Tags", "WhatsApp Enabled"].freeze
  REQUIRED_HEADERS = ["First Name", "Last Name", "Email"].freeze

  def standard_headers
    STANDARD_HEADERS
  end

  def optional_standard_headers
    STANDARD_HEADERS - REQUIRED_HEADERS
  end

  # Headers arrive titleized, so "WhatsApp Enabled" is read as "Whatsapp Enabled" (as in ImportInvestorAccess)
  def ignore_headers
    ["Whatsapp Enabled"]
  end

  def save_row(user_data, import_upload, custom_field_headers, _ctx)
    ensure_uploader_may_create_users(import_upload)

    # Every cell is read before anything is saved, so a bad one fails the row cleanly
    REQUIRED_HEADERS.each { |header| cell(user_data, header, required: true) }
    email = user_data["Email"].downcase
    roles = parse_roles(user_data["Roles"])
    tag_list = parse_tags(user_data["Tags"])
    ensure_new_email(email)

    user = build_user(user_data, import_upload, email:, tag_list:)

    # The login and its roles together: a failed role must not leave a half set up user behind
    User.transaction do
      user.save!
      # User#setup_defaults has already given the firm's usual role (employee)
      roles.each { |role| user.add_role(role) }
    end

    warn_row("Columns ignored: #{custom_field_headers.join(', ')}") if custom_field_headers.any?
    true
  end

  private

  # Checked again here, not only in ImportUploadPolicy: the job runs later, and the uploader may have lost the
  # company admin role or moved to another firm by then
  def ensure_uploader_may_create_users(import_upload)
    # Once per upload: the answer is the same for every row
    @may_create_users = UserPolicy.new(import_upload.user, User.new(entity: import_upload.entity)).create? if @may_create_users.nil?
    raise "Only a company admin of #{import_upload.entity.name} can import employees" unless @may_create_users
  end

  # Existing users are never changed by an import. Deleted ones count too: they still hold the unique email
  def ensure_new_email(email)
    raise "A user with the email #{email} already exists" if User.with_deleted.exists?(email:)
  end

  def build_user(user_data, import_upload, email:, tag_list:)
    user = User.new(first_name: user_data["First Name"], last_name: user_data["Last Name"], email:,
                    phone: user_data["Phone"], dept: user_data["Department"], tag_list:,
                    whatsapp_enabled: flag?(user_data["Whatsapp Enabled"]),
                    entity: import_upload.entity,
                    # Never shown to anyone: employees sign in with the emailed login link, or reset it.
                    # system_created offers them "set your password" on their first sign in
                    password: SecureRandom.alphanumeric(32), system_created: true,
                    # The uploader's own modules. Left blank, User#setup_defaults would switch on every module
                    permissions: import_upload.user.get_permissions)

    call_code = parse_call_code(user_data["Country Code"])
    # Blank keeps the site's default code (User.geo_default_call_code)
    user.call_code = call_code if call_code
    user
  end

  # "approver, Company Admin" => ["approver", "company_admin"]. Only the roles the user form offers
  def parse_roles(value)
    roles = value.to_s.split(",").map { |role| role.strip.downcase.tr(" ", "_") }.compact_blank.uniq
    unknown = roles - User::UPDATABLE_ROLES
    raise "Unknown role '#{unknown.join(', ')}'. Use #{User::UPDATABLE_ROLES.join(', ')}" if unknown.any?

    roles
  end

  # A CKYC officer also needs a designation, employee code and CKYC number, which only the user form takes
  def parse_tags(value)
    tags = value.to_s.split(",").map(&:strip).compact_blank
    raise "The #{User::CKYC_OFFICER_TAG} tag can only be set on the user's own page" if tags.include?(User::CKYC_OFFICER_TAG)

    tags.join(",")
  end

  # Accepts 91, +91, IN(91) and IN
  def parse_call_code(value)
    return nil if value.blank?

    value[/\d+/] || User::CALL_CODES[value.downcase] || raise("Invalid Country Code '#{value}'. Use the dialing code, e.g. 91")
  end
end
