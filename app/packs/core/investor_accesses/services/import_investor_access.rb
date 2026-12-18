class ImportInvestorAccess < ImportUtil
  # LP CRM: InvestorAccess supports custom fields (designation, POC role, intro, ...),
  # so this import keeps the base create_custom_fields step — any non-standard column
  # in the sheet becomes/updates a FormCustomField on the entity's "InvestorAccess"
  # form type, same as every other custom-field-aware import. (The step used to be
  # deleted here with `step nil, delete: :create_custom_fields` before InvestorAccess
  # had custom-field support.)

  STANDARD_HEADERS = ["Stakeholder", "First Name", "Last Name", "Email", "Email Enabled", "Cc", "Country Code", "Phone", "WhatsApp Enabled", "Approved", "Notification Topics"].freeze

  def standard_headers
    STANDARD_HEADERS
  end

  # Notification Topics came later than the other columns: optional, so a sheet made before it still imports
  # (a missing standard column otherwise fails the whole upload - ImportUtil#validate_headers)
  def optional_standard_headers
    ["Notification Topics"]
  end

  # Incoming sheet headers are titleized by ImportUtil#get_headers, which turns
  # "WhatsApp Enabled" into "Whatsapp Enabled" — no longer matching the standard
  # header above, so it would be mistaken for a custom-field column and create a
  # spurious whatsapp_enabled FormCustomField. save_row already reads the
  # titleized key ("Whatsapp Enabled"), so the value itself is unaffected.
  def ignore_headers
    ["Whatsapp Enabled"]
  end

  def initialize(**)
    super
    @investor_accesses = []
  end

  def save_row(user_data, import_upload, custom_field_headers, _ctx)
    if user_data['Stakeholder'].present?
      investor = import_upload.entity.investors.find_by(investor_name: user_data['Stakeholder'])
      raise "Stakeholder not found: #{user_data['Stakeholder']}" unless investor
    else
      raise "Stakeholder name is missing"
    end

    Rails.logger.debug user_data
    approved = user_data["Approved"] ? user_data["Approved"] == "Yes" : false
    whatsapp_enabled = user_data["Whatsapp Enabled"] ? user_data["Whatsapp Enabled"] == "Yes" : false
    email_enabled = user_data["Email Enabled"] ? user_data["Email Enabled"] == "Yes" : true

    # Which emails this user gets (InvestorAccess#tag_list), e.g. "Commitment". Blank = every topic; an
    # unknown topic fails the row (InvestorAccess.parse_notification_topics says why).
    tag_list = InvestorAccess.parse_notification_topics(user_data["Notification Topics"])

    call_code = user_data["Country Code"].present? ? extract_call_code(user_data["Country Code"].to_s) : "91"

    ia = InvestorAccess.new(first_name: user_data["First Name"], last_name: user_data["Last Name"], call_code:,
                            email: user_data["Email"], email_enabled:, phone: user_data["Phone"].to_s,
                            approved:, whatsapp_enabled:, cc: user_data["Cc"], tag_list:,
                            entity_id: import_upload.entity_id, investor_id: investor.id,
                            granted_by: import_upload.user_id, import_upload_id: import_upload.id)

    # LP CRM: map non-standard columns (Designation, POC Role, Intro, ...) into
    # json_fields — ImportUtil#setup_custom_fields resolves each header to its
    # custom-field key with the same normalizer the seed task uses.
    setup_custom_fields(user_data, ia, custom_field_headers)

    Rails.logger.debug { "Saving InvestorAccess with email '#{ia.email}'" }
    ia.save!
  end

  # accepts inputs - IN, in, in(+91), UaE(971), Us 1, etc
  def extract_call_code(input)
    # Convert the input to lowercase for consistent processing
    normalized_input = input.to_s.downcase
    # Regular expression pattern to match numeric call codes
    call_code_pattern = /\d+/

    # Search for numeric call code using the pattern
    match = normalized_input.match(call_code_pattern)

    # Check if a match was found and return the call code
    if match
      match[0]
    else
      # Try to extract from within round brackets
      bracket_pattern = /\((\d+)\)/
      bracket_match = normalized_input.match(bracket_pattern)
      if bracket_match
        bracket_match[0]
      else
        # Return the call code if country is found in the hash
        call_code = User::CALL_CODES[normalized_input]
        call_code.presence || raise(StandardError, "Invalid Country Code #{input}")
      end
    end
  end
end
