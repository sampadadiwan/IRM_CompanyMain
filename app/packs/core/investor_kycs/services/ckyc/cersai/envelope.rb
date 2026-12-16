module Ckyc
  module Cersai
    # The envelope of CERSAI's v1.3 API: the PID is encrypted with a one-time AES-256 session key, and the
    # session key with the reader's public key (RSA-OAEP, SHA-256 and MGF1-SHA-256). We seal to CERSAI's
    # certificate and open with the fund's signing key.
    module Envelope
      class Unreadable < StandardError; end

      # CERSAI's documents say "AES" without a mode. This is what Java's Cipher.getInstance("AES") gives;
      # the first testbed call settles it (design D10).
      CIPHER = "aes-256-ecb".freeze
      OAEP = { "rsa_padding_mode" => "oaep", "rsa_oaep_md" => "sha256", "rsa_mgf1_md" => "sha256" }.freeze

      module_function

      # { pid:, session_key: }, both Base64. H20; E30: a new session key every time.
      def seal(pid_xml, certificate)
        session_key = SecureRandom.bytes(32)
        cipher = OpenSSL::Cipher.new(CIPHER).encrypt
        cipher.key = session_key
        {
          pid: Base64.strict_encode64(cipher.update(pid_xml) + cipher.final),
          session_key: Base64.strict_encode64(certificate.public_key.encrypt(session_key, OAEP))
        }
      end

      def open(pid_b64, session_key_b64, private_key)
        cipher = OpenSSL::Cipher.new(CIPHER).decrypt
        cipher.key = private_key.decrypt(Base64.decode64(session_key_b64.to_s), OAEP)
        plain = (cipher.update(Base64.decode64(pid_b64.to_s)) + cipher.final).force_encoding(Encoding::UTF_8)
        raise Unreadable, "not UTF-8" unless plain.valid_encoding?

        plain
      rescue OpenSSL::OpenSSLError, ArgumentError => e
        raise Unreadable, e.class.name
      end
    end
  end
end
