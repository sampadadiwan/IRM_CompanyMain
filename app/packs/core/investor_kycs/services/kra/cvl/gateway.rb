module Kra
  module Cvl
    # One KRA lookup at CVL: ask which KRA holds the PAN, then fetch the record from it with the date of birth. Only
    # the fetch checks the date of birth, so nothing from the inquiry but the holder goes into the answer (D5).
    class Gateway
      INQUIRY = "GetPanStatus".freeze
      FETCH = "SolicitPANDetailsFetchALLKRA".freeze
      # CVL's field description says dd/mm/yyyy (its sample request shows dashes)
      DATE_FORMAT = "%d/%m/%Y".freeze
      TOKEN_REFUSED = %w[WEBERR-019 WEBERR-020].freeze
      # Refusals about the investor's details
      INVESTOR_REFUSED = %w[WEBERR-012 WEBERR-027].freeze
      # Refusals about the fund's login, keys, IP or privileges. A token refused again after a new login is one.
      ACCOUNT_REFUSED = (%w[WEBERR-001 WEBERR-013 WEBERR-015 WEBERR-023 WEBERR-026 WEBERR-029] + TOKEN_REFUSED).freeze
      # CVL: "If no value present (blank), treat as not available"
      NOT_AVAILABLE = /\A(?:|000|[01346]05)\z/
      NOT_AVAILABLE_STATE = "05".freeze
      INVALID_PAN = "999".freeze
      # Inquiry statuses that name a record at a KRA: the holder's digit, then the state. 022 exists for CVL only.
      HELD = /\A(?:[01346](?:0[0123467]|1[1-4])|022)\z/

      # What was asked and answered, in order, for the KYC's call log: [{ request:, response: }]. Filled in as the
      # calls are made, so it is there when a call raises. The login is not in it.
      attr_reader :exchanges

      def initialize(connection)
        @connection = connection
        @session = Session.new(connection)
        @exchanges = []
      end

      # The answer in Digio's shape. date: the date of birth, or of incorporation for a company (E9).
      def lookup(pan:, date:)
        catch(:answer) do
          pan = normalize(pan)
          holder = holder_digit(pan)
          data = fetch(pan, date, holder)
          Translator.record(status: "#{holder}#{record_state(data)}", data:)
        end
      end

      private

      def holder_digit(pan)
        answer = call(INQUIRY, { "pan" => pan, "poscode" => @connection.pos_code })
        inquiry = details(answer)["APP_PAN_INQ"]
        unavailable!(:unreadable, "no APP_PAN_INQ") unless inquiry.is_a?(Hash)

        status = inquiry["APP_STATUS"].to_s.strip
        throw :answer, Translator.no_record if status.match?(NOT_AVAILABLE)
        throw :answer, Translator.failure(code: "WEBERR-999", message: "Invalid PAN NO Format") if status == INVALID_PAN

        unavailable!(:unexpected_status, "inquiry status #{status.inspect}") unless status.match?(HELD)

        status[0]
      end

      # H2, H3, E9
      def fetch(pan, date, holder)
        request = { "APP_PAN_NO" => pan, "APP_DOB_INCORP" => date.strftime(DATE_FORMAT), "APP_POS_CODE" => @connection.pos_code,
                    "APP_RTA_CODE" => @connection.pos_code, "APP_KRA_CODE" => Translator::HOLDERS.fetch(holder), "FETCH_TYPE" => "E" }
        answer = call(FETCH, { "APP_REQ_ROOT" => { "APP_PAN_INQ" => request } })
        data = details(answer)["KYC_DATA"]
        unavailable!(:unreadable, "no KYC_DATA") unless data.is_a?(Hash)

        reject_other_pan!(pan, data)
        data
      end

      # X6: somebody else's record is not used, and not kept in the call log either
      def reject_other_pan!(pan, data)
        return if normalize(data["APP_PAN_NO"]) == pan

        @exchanges.last[:response] = { "error" => "CVL answered with the record of another PAN. The answer was not kept." }
        unavailable!(:wrong_pan, "record for another PAN")
      end

      def record_state(data)
        state = data["APP_STATUS"].to_s.strip
        throw :answer, Translator.no_record if state == NOT_AVAILABLE_STATE

        unavailable!(:unexpected_status, "record status #{state.inspect}") unless Translator::STATES.key?(state)

        state
      end

      # One call, made once more with a new token if CVL no longer takes the saved one (E7)
      def call(path, payload)
        answer = exchange(path, payload, @session.token)
        if TOKEN_REFUSED.include?(error_code(answer))
          Rails.logger.info("kra_direct.token_renewed connection_id=#{@connection.id} step=#{path}")
          answer = exchange(path, payload, @session.renew!)
        end
        code = error_code(answer)
        refused!(code, answer) if code

        answer
      end

      def exchange(path, payload, token)
        entry = { request: { "call" => path, "request" => payload } }
        @exchanges << entry
        answer = Transport.post(@connection, path, payload, token:)
        entry[:response] = readable(answer)
        answer
      rescue KycVerify::RegistryUnavailable => e
        entry[:response] = { "error" => e.message }
        raise
      end

      def refused!(code, answer)
        message = answer["error_message"].to_s.strip
        throw :answer, Translator.failure(code:, message:) if INVESTOR_REFUSED.include?(code)
        raise KycVerify::KraSetupRefused.new(code, message) if ACCOUNT_REFUSED.include?(code)

        unavailable!(:error_code, code)
      end

      def error_code(answer)
        answer["error_code"].to_s[/WEBERR-\d+/i]&.upcase
      end

      # resdtls is JSON inside a string
      def details(answer)
        parsed = parse(answer["resdtls"])
        unavailable!(:unreadable, "no resdtls") unless parsed.is_a?(Hash)

        parsed
      end

      def readable(answer)
        parsed = parse(answer["resdtls"])
        parsed ? answer.merge("resdtls" => parsed) : answer
      end

      def parse(value)
        value.is_a?(String) ? JSON.parse(value) : value
      rescue JSON::ParserError
        nil
      end

      def normalize(pan)
        pan.to_s.gsub(/\s+/, "").upcase
      end

      def unavailable!(reason, detail)
        raise KycVerify::RegistryUnavailable.new("CVL gave no usable answer: #{reason} (#{detail})", reason:)
      end
    end
  end
end
