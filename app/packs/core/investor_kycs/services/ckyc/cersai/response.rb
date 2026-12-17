module Ckyc
  module Cersai
    # Reads one v1.3 answer and decides whether to trust it (design D8, card ⑦):
    #   signed        → the signature must verify against CERSAI's certificate, or nothing is used
    #   unsigned      → only an error text is accepted, and only to choose a message (E15)
    #   anything else → KycVerify::RegistryUnavailable, with a reason
    module Response
      Result = Data.define(:pid_doc, :error_text, :signed)

      # Elements that only ever hold investor data or the means to read it
      DATA_PATH = "//*[local-name()='PID' or local-name()='SESSION_KEY' or local-name()='PID_DATA' or " \
                  "local-name()='SearchResponsePID' or local-name()='PERSONAL_DETAILS' or local-name()='IMAGE_DETAILS']".freeze

      module_function

      def read(body, cersai_cert:, private_key:)
        document = parse(body)
        signed = signed?(document, cersai_cert)

        inquiry = document.root.at_xpath("./CKYC_INQ")
        unavailable!(:unexpected) unless inquiry

        pid = inquiry.at_xpath("./PID")
        if pid&.text.present?
          Result.new(pid_doc: open_pid(inquiry, private_key), error_text: nil, signed:)
        else
          text = inquiry.at_xpath("./ERROR")&.text.to_s.squish
          unavailable!(:unexpected) if text.empty?

          Result.new(pid_doc: nil, error_text: text, signed:)
        end
      end

      def parse(body)
        XmlSignature.parse(body)
      rescue Nokogiri::XML::SyntaxError
        unavailable!(:not_xml)
      end

      # X27: a signature that doesn't verify. X29: investor data with no signature at all.
      def signed?(document, certificate)
        if document.xpath("//*[local-name()='Signature']").any?
          unavailable!(:unverified) unless XmlSignature.verify(document, certificate)
          true
        else
          unavailable!(:unsigned) if document.xpath(DATA_PATH).any? { |node| node.text.present? || node.element_children.any? }
          false
        end
      end

      # H21; X30: a PID that isn't encrypted to this fund's key
      def open_pid(inquiry, private_key)
        plain = Envelope.open(inquiry.at_xpath("./PID").text, inquiry.at_xpath("./SESSION_KEY")&.text, private_key)
        XmlSignature.parse(plain)
      rescue Envelope::Unreadable, Nokogiri::XML::SyntaxError
        unavailable!(:undecryptable)
      end

      def unavailable!(reason)
        raise KycVerify::RegistryUnavailable.new("CERSAI answer not usable: #{reason}", reason:)
      end
    end
  end
end
