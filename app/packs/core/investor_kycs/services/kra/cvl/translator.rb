module Kra
  module Cvl
    # Turns what CVL answered into the hash Digio's KRA answer had, which is what CkycKraService and KycData read.
    module Translator
      HOLDERS = { "0" => "CVLKRA", "1" => "NDML", "3" => "CAMS", "4" => "KARVY", "6" => "KFIN" }.freeze
      # KYC_DATA's own two-digit APP_STATUS
      STATES = { "01" => "Under Process", "02" => "Registered", "03" => "On Hold", "04" => "Rejected",
                 "05" => "Not Available", "06" => "Deactivated", "07" => "Validated" }.freeze
      VALIDATED = "07".freeze
      ADDRESS_KEYS = { "ADD1" => "address_line1", "ADD2" => "address_line2", "ADD3" => "address_line3", "CITY" => "city",
                       "STATE" => "state", "CTRY" => "country", "PINCD" => "pin_code" }.freeze
      CODE_LISTS = { "STATE" => "states", "CTRY" => "countries" }.freeze
      ADDRESSES = { "PER" => "permanent_address", "COR" => "correspondence_address" }.freeze
      MAPPED = (%w[APP_PAN_NO APP_NAME APP_DOB_DT APP_MOB_NO APP_EMAIL APP_STATUS] +
                ADDRESSES.keys.product(ADDRESS_KEYS.keys).map { |kind, field| "APP_#{kind}_#{field}" }).freeze

      module_function

      # status: the holder's digit from the inquiry followed by the two-digit state of the fetched record, e.g. "107".
      # data: the fetch's KYC_DATA. H2, H3, E10
      def record(status:, data:)
        {
          "personal_information" => { "pan_number" => value(data, "APP_PAN_NO"), "name" => value(data, "APP_NAME"),
                                      "dob" => value(data, "APP_DOB_DT") }.compact,
          "contact_information" => contact(data),
          "kyc_information" => kyc_information(status),
          "other_details" => data.except(*MAPPED).compact_blank
        }
      end

      # A Validated record is 007 whichever KRA holds it: that is the code KycData.kra_verified? looks for
      # X5. In Digio's failure shape, so CkycKraService explains it, and explains it again from the stored answer
      def failure(code:, message:)
        { "error_details" => { "error_description" => [code, message.presence].compact.join(" ") } }
      end

      def no_record
        {}
      end

      def kyc_information(status)
        holder = HOLDERS.fetch(status[0])
        state = status[1, 2]
        name = STATES.fetch(state)
        name = "#{name} (held by #{holder})" unless holder == "CVLKRA"
        { "status" => name, "status_code" => state == VALIDATED ? KycData::KRA_VALIDATED_CODE : status, "cvl_status_code" => status }
      end

      def contact(data)
        addresses = ADDRESSES.to_h { |kind, key| [key, address(data, kind)] }
        { "mobile_number" => value(data, "APP_MOB_NO"), "email_address" => value(data, "APP_EMAIL") }.compact.merge(addresses)
      end

      def address(data, kind)
        ADDRESS_KEYS.filter_map do |field, key|
          text = value(data, "APP_#{kind}_#{field}")
          next unless text

          [key, CODE_LISTS.key?(field) ? codes.fetch(CODE_LISTS[field]).fetch(text, text) : text]
        end.to_h
      end

      def value(data, key)
        data[key].to_s.strip.presence
      end

      def codes
        @codes ||= YAML.load_file(Rails.root.join("config/kra/cvl_codes.yml")).freeze
      end
    end
  end
end
