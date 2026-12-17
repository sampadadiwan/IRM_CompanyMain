module Ckyc
  module Cersai
    # Builds one signed v1.3 request: a clear HEADER, the PID sealed to CERSAI and the fund's signature over
    # the whole document. The tags are the ones in lld.md › External Integrations › Changed during the build.
    module Request
      ROOTS = {
        search: "REQ_ROOT",
        request_otp: "CKYC_DOWNLOAD_REQUEST",
        download_business: "CKYC_DOWNLOAD_REQUEST",
        validate_otp: "CKYC_DOWNLOAD_REQUEST",
        resend_otp: "CKYC_DOWNLOAD_REQUEST"
      }.freeze
      VERSION = "1.3".freeze
      SAVE_OPTIONS = Nokogiri::XML::Node::SaveOptions::AS_XML

      module_function

      # The exact bytes to post. pid: the operation's fields (see #pid_fields).
      def build(operation:, fi_code:, number:, pid:, signing_key:, cersai_cert:, at: Time.current)
        root = ROOTS.fetch(operation) { raise ArgumentError, "Unknown CERSAI operation: #{operation}" }
        sealed = Envelope.seal(pid_xml(operation, pid, at), cersai_cert)

        document = Nokogiri::XML::Builder.new(encoding: "UTF-8") do |xml|
          xml.send(root) do
            xml.HEADER do
              xml.FI_CODE fi_code
              xml.REQUEST_ID number
              xml.VERSION VERSION
            end
            xml.CKYC_INQ do
              if operation == :search
                xml.PID sealed[:pid]
                xml.SESSION_KEY sealed[:session_key]
              else
                xml.SESSION_KEY sealed[:session_key]
                xml.PID sealed[:pid]
              end
            end
          end
        end.doc

        XmlSignature.sign(document, signing_key).to_xml(save_with: SAVE_OPTIONS)
      end

      # E31: CERSAI compares DATE_TIME with its own clock, in India time. E32: the builder escapes every value.
      def pid_xml(operation, pid, at)
        Nokogiri::XML::Builder.new(encoding: "UTF-8") do |xml|
          xml.PID_DATA do
            xml.DATE_TIME at.in_time_zone("Asia/Kolkata").strftime("%d-%m-%Y %H:%M:%S")
            pid_fields(operation, pid).each { |tag, value| xml.send(tag, value.to_s) }
          end
        end.doc.to_xml(save_with: SAVE_OPTIONS | Nokogiri::XML::Node::SaveOptions::NO_EMPTY_TAGS)
      end

      def pid_fields(operation, pid)
        case operation
        when :search
          { ID_TYPE: "C", ID_NO: pid.fetch(:pan) }
        when :request_otp
          { CKYC_NO: reference(pid), AUTH_FACTOR_TYPE: "03", AUTH_FACTOR: pid.fetch(:mobile).to_s.gsub(/\D/, "").last(10) }
        when :download_business
          { CKYC_NO: reference(pid), AUTH_FACTOR_TYPE: "01", AUTH_FACTOR: pid.fetch(:incorporated_on)&.strftime("%d-%m-%Y") }
        when :validate_otp
          { OTP: pid.fetch(:otp), VALIDATE: "Y" }
        when :resend_otp
          { OTP: "", VALIDATE: "Y" }
        end
      end

      # CERSAI wants the 14-character number or reference id, without its account-type prefix
      def reference(pid)
        pid.fetch(:reference_id).to_s.sub(/\A[SLOM](?=[A-Z0-9]{14}\z)/, "")
      end
    end
  end
end
