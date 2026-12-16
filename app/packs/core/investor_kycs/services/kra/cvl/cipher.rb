module Kra
  module Cvl
    # CVL's payload encryption: AES-CBC with PKCS5 padding and a random IV, written as "<iv>:<ciphertext>" in
    # base64. The key CVL gives a fund is base64 too, and its length picks AES-128, 192 or 256.
    module Cipher
      KEY_SIZES = [16, 24, 32].freeze
      IV_SIZE = 16

      module_function

      # The key's bytes, or nil when the text isn't a base64 AES key
      def key_bytes(text)
        bytes = decode64(text)
        bytes if bytes && KEY_SIZES.include?(bytes.bytesize)
      end

      def seal(payload, key)
        cipher = cipher_for(key).encrypt
        cipher.key = key_bytes(key)
        iv = cipher.random_iv
        sealed = cipher.update(payload.to_json) + cipher.final
        "#{Base64.urlsafe_encode64(iv)}:#{Base64.urlsafe_encode64(sealed)}"
      end

      # X8: anything that doesn't open into a JSON object is "no readable answer"
      def unseal(text, key)
        iv, data = text.to_s.strip.split(":", 2).map { |part| decode64(part) }
        unreadable! unless iv&.bytesize == IV_SIZE && data.present?

        cipher = cipher_for(key).decrypt
        cipher.key = key_bytes(key)
        cipher.iv = iv
        answer = JSON.parse((cipher.update(data) + cipher.final).force_encoding(Encoding::UTF_8))
        answer.is_a?(Hash) ? answer : unreadable!
      rescue OpenSSL::Cipher::CipherError, JSON::ParserError, EncodingError
        unreadable!
      end

      def cipher_for(key)
        bytes = key_bytes(key) or raise ArgumentError, "The AES key must be base64 for 16, 24 or 32 bytes"
        OpenSSL::Cipher.new("aes-#{bytes.bytesize * 8}-cbc")
      end

      # CVL's samples write URL-safe base64 in some languages and standard in others, with or without padding
      def decode64(text)
        plain = text.to_s.strip.tr("-_", "+/").delete("=")
        return if plain.empty? || !plain.match?(%r{\A[A-Za-z0-9+/]+\z})

        Base64.decode64(plain + ("=" * (-plain.length % 4)))
      end

      def unreadable!
        raise KycVerify::RegistryUnavailable.new("CVL's answer could not be decrypted", reason: :undecryptable)
      end
    end
  end
end
