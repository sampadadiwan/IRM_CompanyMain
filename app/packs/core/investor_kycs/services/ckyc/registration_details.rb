# The extra details a CKYC registration needs beyond the KYC (design ⑦, D6), kept as JSON in
# investor_kycs.ckyc_details and edited on the KYC's "CKYC details" page. Individuals only in this
# release (E30).
#
# Pre-fill order for an empty field: saved value -> KRA's structured answer -> the CKYC download ->
# the KYC's own fields (H16, E29). A pincode alone also fills its state and district when CERSAI's
# master has only one (CkycDistrict).
#
# #problems lists every missing or inconsistent field at once (E25), in words for the fund's team;
# ready? is true when there are none (H17). Phase 6 builds the registration payload from here.
module Ckyc
  class RegistrationDetails
    include ActiveModel::Model
    include ActiveModel::Attributes

    PREFIXES = %w[MR MRS MS DR].freeze
    GENDERS = { "M" => "Male", "F" => "Female", "T" => "Transgender" }.freeze
    RELATION_FLAGS = { "FATHER" => "Father", "SPOUSE" => "Spouse" }.freeze
    # CERSAI's proof of address types for an individual (officially valid documents)
    POA_TYPES = {
      "PASSPORT" => "Passport", "DRIVING_LICENCE" => "Driving licence", "VOTER_ID" => "Voter ID card",
      "AADHAAR" => "Proof of possession of Aadhaar", "NREGA_JOB_CARD" => "NREGA job card",
      "NPR_LETTER" => "National Population Register letter"
    }.freeze
    KYC_MODES = {
      "FACE_TO_FACE_WITH_OFFICIAL" => "In person, with our official", "NON_FACE_TO_FACE_BY_RE_OFFICIAL" => "Remotely, by our official",
      "DIGITAL_KYC" => "Digital KYC", "VIDEO_BASED_WITHOUT_OFFICIAL" => "Video KYC"
    }.freeze
    ADDRESS_PARTS = %w[line1 line2 line3 city state district pincode].freeze

    attribute :prefix, :string
    attribute :first_name, :string
    attribute :middle_name, :string
    attribute :last_name, :string
    attribute :gender, :string
    attribute :relation_flag, :string
    attribute :relation_first_name, :string
    attribute :relation_last_name, :string
    attribute :mother_first_name, :string
    attribute :mother_last_name, :string
    attribute :email, :string
    attribute :mobile, :string
    %w[perm curr].each do |kind|
      ADDRESS_PARTS.each { |part| attribute :"#{kind}_#{part}", :string }
    end
    attribute :perm_current_same, :boolean, default: true
    attribute :poa_type, :string
    attribute :poa_number, :string
    attribute :kyc_mode, :string, default: "FACE_TO_FACE_WITH_OFFICIAL"
    attribute :officer_user_id, :integer
    attribute :declaration_place, :string
    attribute :declaration_date, :date
    attribute :photo_document_id, :integer
    attribute :pan_document_id, :integer
    attribute :poa_document_id, :integer

    # What a fund user may send from the form; everything else (status, CKYC number, ...) is ignored (E31)
    def self.permitted
      attribute_names.map(&:to_sym)
    end

    # Saved alongside the fields: the ones the user emptied on purpose, so pre-fill leaves them empty
    CLEARED_KEY = "_cleared".freeze

    attr_reader :investor_kyc
    attr_writer :registry_data, :pincode_cache, :cleared

    def cleared = @cleared ||= []

    # kra_data / ckyc_data: the person's registry answers when the caller already has them (Ckyc::KycDiff
    # reads them once for all of a person's KYCs); by default they are read from this KYC
    # pincode_cache: { pincode => [[state, district]] } shared by a caller that reads many KYCs
    def self.for(investor_kyc, kra_data: :load, ckyc_data: :load, pincode_cache: nil)
      details = new(investor_kyc:)
      details.registry_data = { kra: kra_data, ckyc: ckyc_data }
      details.pincode_cache = pincode_cache if pincode_cache
      stored = investor_kyc.ckyc_details.to_h
      details.assign_attributes(stored.slice(*attribute_names))
      details.cleared = Array(stored[CLEARED_KEY])
      details.mask_aadhaar
      details.prefill
      details
    end

    def initialize(investor_kyc:, **)
      @investor_kyc = investor_kyc
      super(**)
    end

    # Fills empty fields: KRA structured answer, then the CKYC download, then the KYC. A field the user
    # emptied on purpose (it was showing a value and they saved it blank) is never refilled; any other
    # blank field still fills from registry data that arrives later (E29, E57).
    def prefill
      [kra_values, ckyc_values, kyc_values].each do |values|
        values.each { |name, value| self[name] = value if cleared.exclude?(name.to_s) && self[name].blank? && value.present? }
      end
      fill_from_pincode("perm")
      fill_from_pincode("curr") unless perm_current_same
      self
    end

    def save(attrs)
      shown = attributes.dup
      assign_attributes(attrs.to_h.symbolize_keys.slice(*self.class.permitted))
      emptied = shown.select { |name, value| value.present? && self[name].blank? }.keys
      self.cleared = ((cleared + emptied) - attributes.compact_blank.keys).uniq
      copy_permanent_to_current if perm_current_same
      fill_from_pincode("perm")
      fill_from_pincode("curr")
      mask_aadhaar
      investor_kyc.update_column(:ckyc_details, attributes.as_json.merge(CLEARED_KEY => cleared))
      true
    end

    # Only the last 4 digits of an Aadhaar number are ever kept (or sent): the rest is dropped on save
    def mask_aadhaar
      self.poa_number = poa_number.to_s.gsub(/\s+/, "").last(4) if poa_type == "AADHAAR" && poa_number.present?
    end

    def ready?
      problems.empty?
    end

    # Every problem at once, as sentences (E25)
    def problems
      list = []
      list << "First name is missing" if first_name.blank?
      list << "Last name is missing" if last_name.blank?
      list << "Gender is missing" if gender.blank?
      list << "Date of birth is missing on the KYC" if investor_kyc.birth_date.blank?
      list << "PAN is missing on the KYC" if investor_kyc.PAN.blank?
      list << "#{relation_label}'s name is missing" if relation_flag.blank? || relation_first_name.blank?
      list.concat(address_problems("perm", "Permanent address"))
      list.concat(address_problems("curr", "Current address")) unless perm_current_same
      list << "Proof of address type is missing" if poa_type.blank?
      list << "Proof of address number is missing" if poa_number.blank?
      list << "KYC mode is missing" if kyc_mode.blank?
      list << "Verifying officer is missing" if officer.nil?
      list << "Officer #{officer['name']} has no CKYC number on their user profile" if officer && officer["ckyc_id"].blank?
      list << "Declaration place is missing" if declaration_place.blank?
      list << "Photograph is missing" if document(photo_document_id).nil?
      list << "PAN card image is missing" if document(pan_document_id).nil?
      list << "Proof of address image is missing" if document(poa_document_id).nil?
      list.concat(file_type_problems)
      list
    end

    # The fund's active employees tagged CkycOfficer, as the details a registration carries. A user who is
    # deactivated or untagged drops off, so a KYC that picked them asks for an officer again.
    def officers
      @officers ||= investor_kyc.entity.employees.where(active: true).with_tag(User::CKYC_OFFICER_TAG).order(:first_name, :last_name)
                                .select(&:ckyc_officer?) # with_tag is a substring match
                                .map do |user|
        { "user_id" => user.id, "name" => user.full_name, "designation" => user.ckyc_officer_designation,
          "emp_code" => user.ckyc_officer_emp_code, "ckyc_id" => user.ckyc_officer_ckyc_id }
      end
    end

    def officer
      officers.find { |o| o["user_id"] == officer_user_id } if officer_user_id.present?
    end

    def relation_label
      relation_flag == "SPOUSE" ? "Spouse" : "Father"
    end

    # Documents attached to the KYC that can be picked as the photo / PAN / proof of address images
    def document_choices
      docs = Document.where(owner: investor_kyc)
      # NOT IN drops rows whose tag is NULL, so untagged documents are added back explicitly
      docs.where(owner_tag: nil).or(docs.where.not(owner_tag: [Ckyc::ConsentDocuments::GENERATED_TAG, "Signed"])).order(:name).pluck(:name, :id)
    end

    # The registry takes JPG, PDF and TIFF files only
    def file_type_problems
      picks = { "Photograph" => document(photo_document_id), "PAN card image" => document(pan_document_id),
                "Proof of address image" => document(poa_document_id),
                "Signed declaration" => Ckyc::RegistrationPayload.declaration_for(investor_kyc) }
      picks.filter_map do |label, doc|
        next if doc.nil? || Ckyc::RegistrationPayload.extension(doc)

        "#{label} must be a JPG, PDF or TIFF file (#{doc.file&.original_filename})"
      end
    end

    def document(id)
      Document.find_by(id:, owner: investor_kyc) if id.present?
    end

    def [](name) = public_send(name)

    def []=(name, value)
      public_send(:"#{name}=", value)
    end

    def copy_permanent_to_current
      ADDRESS_PARTS.each { |part| self["curr_#{part}"] = self["perm_#{part}"] }
    end

    private

    def address_problems(kind, label)
      list = ADDRESS_PARTS.excluding("line2", "line3").filter_map do |part|
        "#{label} #{part == 'line1' ? 'first line' : part} is missing" if self["#{kind}_#{part}"].blank?
      end
      return list if list.any?

      pincode = self["#{kind}_pincode"]
      state = self["#{kind}_state"].to_s.upcase
      pairs = pincode_pairs(pincode)
      return ["#{label} pincode #{pincode} is not in CERSAI's pincode list"] if pairs.empty?

      state_name = CkycDistrict.state_name(state) || state
      return ["Pincode #{pincode} is not in a #{state_name} district"] if pairs.none? { |s, _| s == state }
      return ["Pincode #{pincode} is not in district #{district_label(kind)}"] if pairs.exclude?([state, self["#{kind}_district"].to_i])

      []
    end

    def district_label(kind)
      CkycDistrict.district_name(self["#{kind}_state"], self["#{kind}_district"]) || self["#{kind}_district"]
    end

    # One state/district for the pincode: fill both when empty
    def fill_from_pincode(kind)
      pincode = self["#{kind}_pincode"]
      return if pincode.blank?

      pairs = pincode_pairs(pincode)
      return unless pairs.size == 1

      self["#{kind}_state"] = pairs.first[0] if self["#{kind}_state"].blank?
      self["#{kind}_district"] = pairs.first[1].to_s if self["#{kind}_district"].blank?
    end

    # (state, district) pairs of a pincode, read once per pincode
    def pincode_pairs(pincode)
      (@pincode_cache ||= {})[pincode.to_s.strip] ||= CkycDistrict.for_pincode(pincode)
    end

    def registry(kind)
      data = (@registry_data || {}).fetch(kind, :load)
      return data unless data == :load

      kind == :kra ? investor_kyc.kra_data : investor_kyc.ckyc_data
    end

    def kra_values
      data = registry(:kra)
      return {} unless data&.kra_success # E5: validated only

      contact = data.response["contact_information"] || {}
      values = {}
      { "perm" => contact["permanent_address"], "curr" => contact["correspondence_address"] }.each do |kind, address|
        next unless address.is_a?(Hash)

        values.merge!("#{kind}_line1" => address["address_line1"], "#{kind}_line2" => address["address_line2"],
                      "#{kind}_line3" => address["address_line3"], "#{kind}_city" => address["city"],
                      "#{kind}_pincode" => (address["pin_code"] || address["pincode"]).to_s.presence)
        state = address["state"].to_s
        values["#{kind}_state"] = state if state.match?(/\A[A-Z]{2,3}\z/)
      end
      values.merge("email" => contact["email_address"], "mobile" => contact["mobile_number"])
    end

    def ckyc_values
      data = registry(:ckyc)
      return {} unless data&.usable_response?

      record = data.ckyc_record
      details = record.personal_details
      values = { "prefix" => details["prefix"], "first_name" => details["first_name"], "middle_name" => details["middle_name"],
                 "last_name" => details["last_name"], "gender" => details["gender"], "email" => details["email"],
                 "mobile" => details["mobile_no"] }
      relation = details["father_spouse_flag"].to_s.upcase
      relation_key = relation.start_with?("S") ? "spouse" : "father"
      values.merge!("relation_flag" => (relation.start_with?("S") ? "SPOUSE" : "FATHER"),
                    "relation_first_name" => details["#{relation_key}_first_name"] || details["father_first_name"],
                    "relation_last_name" => details["#{relation_key}_last_name"] || details["father_last_name"],
                    "mother_first_name" => details["mother_first_name"], "mother_last_name" => details["mother_last_name"])
      %w[perm curr].each do |kind|
        source = kind == "perm" ? "perm_address" : "corr_address"
        values.merge!("#{kind}_line1" => record["#{source}_line1"], "#{kind}_line2" => record["#{source}_line2"],
                      "#{kind}_line3" => record["#{source}_line3"], "#{kind}_city" => record["#{source}_city"],
                      "#{kind}_state" => record["#{source}_state"], "#{kind}_pincode" => record["#{source}_pincode"])
        raw_district = details["#{kind == 'perm' ? 'perm' : 'curr'}_address_dist"].to_s
        values["#{kind}_district"] = raw_district if record.v2? && raw_district.match?(/\A\d+\z/)
      end
      values
    end

    def kyc_values
      names = investor_kyc.full_name.to_s.squish.split
      { "first_name" => names.first, "last_name" => (names.size > 1 ? names.last : nil),
        "middle_name" => (names.size > 2 ? names[1..-2].join(" ") : nil),
        "declaration_place" => investor_kyc.entity.entity_setting.try(:city).presence,
        "declaration_date" => Time.zone.today }
    end
  end
end
