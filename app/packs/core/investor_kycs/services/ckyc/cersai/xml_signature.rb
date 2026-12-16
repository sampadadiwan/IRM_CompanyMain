module Ckyc
  module Cersai
    # CERSAI's v1.3 XML signature, and only that profile: enveloped, over the whole document (URI=""),
    # inclusive C14N 1.0, RSA-SHA256 with a SHA-256 digest, no KeyInfo (design D4). We sign requests with the
    # fund's key and check answers with CERSAI's certificate.
    #
    # H18: the golden vector from xmlsec1 pins the bytes this produces.
    module XmlSignature
      DSIG = "http://www.w3.org/2000/09/xmldsig#".freeze
      C14N = "http://www.w3.org/TR/2001/REC-xml-c14n-20010315".freeze
      RSA_SHA256 = "http://www.w3.org/2001/04/xmldsig-more#rsa-sha256".freeze
      SHA256 = "http://www.w3.org/2001/04/xmlenc#sha256".freeze
      ENVELOPED = "http://www.w3.org/2000/09/xmldsig#enveloped-signature".freeze
      NS = { "ds" => DSIG }.freeze

      module_function

      # A document from untrusted bytes: strict, no network, no DTD (so no entity expansion).
      # Raises Nokogiri::XML::SyntaxError.
      def parse(xml)
        document = Nokogiri::XML(xml.to_s) { |config| config.strict.nonet }
        raise Nokogiri::XML::SyntaxError, "a DTD is not accepted" if document.internal_subset || document.external_subset
        raise Nokogiri::XML::SyntaxError, "no root element" unless document.root

        document
      end

      # Appends the Signature as the root's last child and returns the document. Nothing may change it
      # afterwards: H19 verifies these bytes, E33 is one byte changed.
      def sign(document, private_key)
        digest = digest_of(document)
        signature = document.root.add_child(Nokogiri::XML(template(digest)).root)
        value = private_key.sign("SHA256", canonical(signature.at_xpath("ds:SignedInfo", NS)))
        signature.at_xpath("ds:SignatureValue", NS).content = Base64.strict_encode64(value)
        document
      end

      # True only for exactly one Signature, as the root's child, in our profile, whose digest and value both check
      def verify(document, certificate)
        signatures = document.xpath("//ds:Signature", NS)
        return false unless signatures.size == 1 && signatures.first.parent == document.root

        signed_info = signatures.first.at_xpath("ds:SignedInfo", NS)
        return false unless signed_info && expected_profile?(signed_info)

        value = Base64.decode64(signatures.first.at_xpath("ds:SignatureValue", NS)&.text.to_s)
        return false unless certificate.public_key.verify("SHA256", value, canonical(signed_info))

        unsigned = document.dup
        unsigned.at_xpath("//ds:Signature", NS).remove
        stated = signed_info.at_xpath("ds:Reference/ds:DigestValue", NS)&.text.to_s.gsub(/\s/, "")
        ActiveSupport::SecurityUtils.secure_compare(stated, digest_of(unsigned))
      rescue OpenSSL::OpenSSLError, Nokogiri::XML::SyntaxError, ArgumentError
        false
      end

      def expected_profile?(signed_info)
        references = signed_info.xpath("ds:Reference", NS)
        return false unless references.size == 1 && references.first["URI"] == ""

        algorithm = ->(path) { signed_info.xpath(path, NS).map { |node| node.attr("Algorithm") } }
        algorithm.call("ds:CanonicalizationMethod") == [C14N] &&
          algorithm.call("ds:SignatureMethod") == [RSA_SHA256] &&
          algorithm.call("ds:Reference/ds:Transforms/ds:Transform") == [ENVELOPED] &&
          algorithm.call("ds:Reference/ds:DigestMethod") == [SHA256]
      end

      def digest_of(document)
        Base64.strict_encode64(OpenSSL::Digest::SHA256.digest(document.canonicalize(Nokogiri::XML::XML_C14N_1_0)))
      end

      def canonical(node)
        node.canonicalize(Nokogiri::XML::XML_C14N_1_0)
      end

      def template(digest)
        "<Signature xmlns=\"#{DSIG}\"><SignedInfo><CanonicalizationMethod Algorithm=\"#{C14N}\"/><SignatureMethod Algorithm=\"#{RSA_SHA256}\"/><Reference URI=\"\"><Transforms><Transform Algorithm=\"#{ENVELOPED}\"/></Transforms><DigestMethod Algorithm=\"#{SHA256}\"/><DigestValue>#{digest}</DigestValue></Reference></SignedInfo><SignatureValue></SignatureValue></Signature>"
      end
    end
  end
end
