# Test keys and golden vector for CKYC direct-to-CERSAI

Test-only keys. None of them belongs to a fund or to CERSAI.

| Pair | Plays |
|---|---|
| `acme-test` | A fund's signing key; certificate valid until 7 Dec 2028 |
| `fund-test` | A fund's signing key with a long-lived certificate, for features that only need a usable connection |
| `stray-test` | A key that matches neither of the above |
| `cersai-test` | CERSAI: the fake signs its answers with it and decrypts requests with it |

## Golden vector (H18)

`search_request.signed.xml` was signed by `xmlsec1` 1.2.39, not by our code. The feature signs
`search_request.xml` with `Ckyc::Cersai::XmlSignature` and compares the `SignatureValue`. To remake it,
from this folder:

```sh
xmlsec1 --sign --privkey-pem acme-test.key.pem --output search_request.signed.xml search_request.template.xml
xmlsec1 --verify --pubkey-cert-pem acme-test.cert.pem search_request.signed.xml
```

`search_request.template.xml` is `search_request.xml` with an empty `Signature` element as the root's last child.
Remaking the keys changes the signature, so remake the vector too.

## Making the keys

Save this outside `features/support` (Cucumber loads every `.rb` there) and run it from this folder:

```ruby
require "openssl"

dir = Dir.pwd
{
  "acme-test" => Time.utc(2028, 12, 7, 6, 30),
  "fund-test" => Time.utc(2099, 1, 1),
  "stray-test" => Time.utc(2099, 1, 1),
  "cersai-test" => Time.utc(2099, 1, 1)
}.each do |name, not_after|
  key = OpenSSL::PKey::RSA.new(2048)
  cert = OpenSSL::X509::Certificate.new
  cert.version = 2
  cert.serial = 1
  cert.subject = cert.issuer = OpenSSL::X509::Name.parse("/C=IN/O=CapHive test keys/CN=#{name}")
  cert.public_key = key.public_key
  cert.not_before = Time.utc(2025, 1, 1)
  cert.not_after = not_after
  cert.sign(key, OpenSSL::Digest.new("SHA256"))
  File.write(File.join(dir, "#{name}.key.pem"), key.private_to_pem)
  File.write(File.join(dir, "#{name}.cert.pem"), cert.to_pem)
end
```
