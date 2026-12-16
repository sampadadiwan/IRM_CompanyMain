module Ckyc
  module Cersai
    # Turns a read CERSAI answer (Response::Result) into the hashes CkycKraService, KycData and Ckyc::Record
    # already read: the shapes of Digio's v1.3 answers, so lookups, screens and review don't change (design D2).
    # CERSAI's own text is kept in error_message / message, where the existing message matching looks for it.
    module Translator
      NOT_FOUND = /no\s+records?\s+found/i
      OTP_SENT = /otp has been sent/i
      FATHER_SPOUSE = { "01" => "Father", "02" => "Spouse" }.freeze
      # CERSAI's document master codes that the app knows by name; any other image keeps its code
      IMAGE_TYPES = { "02" => "PHOTO", "03" => "PAN" }.freeze

      # personal_details key => the tag(s) it comes from, first one present wins (legal entities number some)
      PERSON_TAGS = {
        "ckyc_number" => %w[CKYC_NO], "ckyc_reference_id" => %w[CKYC_REFERENCE_ID], "account_type" => %w[ACC_TYPE],
        "prefix" => %w[PREFIX], "first_name" => %w[FNAME], "middle_name" => %w[MNAME], "last_name" => %w[LNAME], "full_name" => %w[FULLNAME],
        "father_prefix" => %w[FATHER_PREFIX], "father_first_name" => %w[FATHER_FNAME], "father_middle_name" => %w[FATHER_MNAME],
        "father_last_name" => %w[FATHER_LNAME], "father_full_name" => %w[FATHER_FULLNAME],
        "mother_prefix" => %w[MOTHER_PREFIX], "mother_first_name" => %w[MOTHER_FNAME], "mother_middle_name" => %w[MOTHER_MNAME],
        "mother_last_name" => %w[MOTHER_LNAME], "mother_full_name" => %w[MOTHER_FULLNAME],
        "gender" => %w[GENDER], "dob" => %w[DOB], "pan" => %w[PAN], "perm_current_same" => %w[PERM_CORRES_SAMEFLAG],
        "mobile_isd_code" => %w[MOB_CODE MOB_CODE1], "mobile_no" => %w[MOB_NUM MOB_NUM1], "email" => %w[EMAIL],
        "remarks" => %w[REMARKS], "kyc_ver_date" => %w[KYC_DATE], "place_of_incorporation" => %w[PLACE_INC],
        "commence_date" => %w[DATE_COMM_BUS], "country_incorp" => %w[COUN_INC],
        "tin_gst_reg_no" => %w[TIN_GST], "tin_issuing_country" => %w[TIN_COUN]
      }.freeze
      ADDRESS_TAGS = { "line1" => "LINE1", "line2" => "LINE2", "line3" => "LINE3", "city" => "CITY", "dist" => "DIST", "pincode" => "PIN" }.freeze
      ADDRESSES = { "perm" => "PERM", "curr" => "CORRES" }.freeze
      # The tags personal_details is built from. CONSTI_TYPE is not one: personal_details keeps only individual or not.
      MAPPED_TAGS = (PERSON_TAGS.values.flatten + %w[FATHERSPOUSE_FLAG] +
                     ADDRESSES.values.product(ADDRESS_TAGS.values + %w[STATE COUNTRY]).map { |parts| parts.join("_") }).freeze

      module_function

      def search(result)
        unless result.pid_doc
          text = refusal_text(result)
          return { "success" => false, "error_message" => text, "search_response" => nil, "search_results" => nil } if text.match?(NOT_FOUND)

          # Not "no record" and not the fund's set-up: don't tell the user CKYC has nothing for their PAN
          raise KycVerify::RegistryUnavailable.new("CERSAI answered the search with an error", reply: { "message" => text }, reason: :error_answer)
        end

        records = search_records(result.pid_doc)
        Response.unavailable!(:unexpected) if records.empty?

        { "success" => true, "error_message" => nil, "search_response" => records.first, "search_results" => (records if records.size > 1) }
      end

      # The answer to a download that asks for an OTP. CERSAI says "OTP has been sent …" in its ERROR element.
      def otp(result, number)
        Response.unavailable!(:unexpected) if result.pid_doc

        text = refusal_text(result)
        return { "success" => true, "message" => text, "request_id" => number } if text.match?(OTP_SENT)

        { "success" => false, "error_message" => text }
      end

      # A validated OTP or a company's download: the record, or CERSAI's refusal. A resend is answered with text too.
      def download(result)
        return { "success" => false, "error_message" => refusal_text(result) } unless result.pid_doc

        root = result.pid_doc.root
        person = root.at_xpath(".//PERSONAL_DETAILS")
        Response.unavailable!(:unexpected) unless person

        details = personal_details(person)
        { "success" => true, "error_message" => nil,
          "download_response" => { "ckyc_no" => details["ckyc_number"], "personal_details" => details,
                                   "id_details" => id_details(root), "image_details" => image_details(root),
                                   "related_person_details" => related_person_details(root).presence,
                                   "other_details" => other_details(person).presence }.compact }
      end

      # An answer as the call log keeps it: without the photos and documents, which are stored once, on the record
      def without_files(answer)
        record = answer.is_a?(Hash) && answer["download_response"]
        return answer unless record.is_a?(Hash)

        kept = record.merge("image_details" => Array(record["image_details"]).map { |image| image.except("data") })
        kept["related_person_details"] = record["related_person_details"].map { |person| without_person_files(person) } if record["related_person_details"]
        answer.merge("download_response" => kept)
      end

      # A related person's photo and proof documents come in their *_DATA tags
      def without_person_files(person)
        person.reject { |key, _| key.end_with?("_data") }
      end

      # CERSAI's text, unless it is a refusal of the fund's set-up, which is raised (H13, X25)
      def refusal_text(result)
        text = result.error_text.to_s
        kind = Refusal.kind(text)
        raise KycVerify::CkycSetupRefused.new(text, kind:) if kind

        text
      end

      def search_records(document)
        nodes = document.root.xpath(".//SearchResponsePID")
        nodes = [document.root] if nodes.empty?
        nodes.filter_map do |node|
          reference_id = text(node, "CKYC_REFERENCE_ID")
          next if reference_id.blank?

          { "ckyc_reference_id" => reference_id, "ckyc_number" => text(node, "CKYC_NO"), "masked_ckyc_no" => text(node, "CKYC_NO"),
            "name" => text(node, "NAME"), "fathers_name" => text(node, "FATHERS_NAME"), "age" => text(node, "AGE"),
            "image_type" => text(node, "IMAGE_TYPE").to_s.downcase, "photo" => text(node, "PHOTO").to_s.gsub(/\s/, ""),
            "kyc_date" => text(node, "KYC_DATE"), "updated_date" => text(node, "UPDATED_DATE"), "remarks" => text(node, "REMARKS") }
        end
      end

      def personal_details(person)
        details = PERSON_TAGS.transform_values { |tags| tags.filter_map { |tag| text(person, tag).presence }.first }
        constitution = text(person, "CONSTI_TYPE")
        details["identification_type"] = constitution == "01" ? "INDIVIDUAL" : "LEGAL_ENTITY"
        flag = text(person, "FATHERSPOUSE_FLAG")
        details["father_spouse_flag"] = FATHER_SPOUSE.fetch(flag, flag)

        states = state_names(ADDRESSES.values.filter_map { |prefix| text(person, "#{prefix}_STATE").presence })
        ADDRESSES.each do |key, prefix|
          ADDRESS_TAGS.each { |field, tag| details["#{key}_address_#{field}"] = text(person, "#{prefix}_#{tag}") }
          details["#{key}_address_state"] = states[text(person, "#{prefix}_STATE")]
          details["#{key}_address_country"] = country_name(text(person, "#{prefix}_COUNTRY"))
        end
        details.compact_blank
      end

      # Whatever else CERSAI sent about the person or entity (constitution type, residential status, who verified
      # the KYC, ...), under its tag in lower case. The NUM_* tags only count the other sections.
      def other_details(person)
        person.element_children
              .reject { |field| MAPPED_TAGS.include?(field.name) || field.name.start_with?("NUM_") }
              .to_h { |field| [field.name.downcase, field.text.strip] }.compact_blank
      end

      def id_details(root)
        root.xpath(".//IDENTITY_DETAILS/IDENTITY").map do |identity|
          { "type" => text(identity, "IDENT_TYPE"), "id_no" => text(identity, "IDENT_NUM"), "ver_status" => text(identity, "IDVER_STATUS") }.compact_blank
        end
      end

      # A company's or other entity's directors, partners and the like: everything CERSAI sent for each, under its
      # tag in lower case
      def related_person_details(root)
        root.xpath(".//RELATED_PERSON_DETAILS/RELATED_PERSON").map do |person|
          person.element_children.to_h { |field| [field.name.downcase, field.text.strip] }.compact_blank
        end
      end

      def image_details(root)
        root.xpath(".//IMAGE_DETAILS/IMAGE").filter_map do |image|
          data = text(image, "IMAGE_DATA").to_s.gsub(/\s/, "")
          next if data.empty?

          code = text(image, "IMAGE_CODE")
          { "type" => IMAGE_TYPES.fetch(code, code), "data" => data, "extension" => text(image, "IMAGE_TYPE").to_s.downcase }
        end
      end

      # CERSAI sends the state master's two-letter code. The names come from the district master; where that
      # table hasn't been loaded, from the file it is loaded from. An unknown code is kept as it is (E19).
      def state_names(codes)
        return {} if codes.empty?

        known = CkycDistrict.where(state_code: codes.map(&:upcase)).distinct.pluck(:state_code, :state_name).to_h
        codes.index_with { |code| known[code.upcase] || state_names_on_file[code.upcase] || code }
      end

      def state_names_on_file
        @state_names_on_file ||= CSV.read(CkycDistrict::DATA_DIR.join("districts.csv"), headers: true)
                                    .to_h { |row| [row["state_code"], row["state_name"]] }.freeze
      end

      def country_name(code)
        code.to_s.upcase == "IN" ? "India" : code
      end

      def text(node, tag)
        node.at_xpath("./#{tag}")&.text&.strip
      end
    end
  end
end
