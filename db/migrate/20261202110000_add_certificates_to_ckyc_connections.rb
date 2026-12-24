# The fund's three PUBLIC certificates (encryption, signing, mTLS) as PEM text, for CapHive admins to
# download and send to the fund. Private keys never come here (D2). Expiry dates are parsed from these.
# openspec/changes/archive/2026-12-24-ckyc-2-0-digio/specs/kyc/ckyc-connection/spec.md - Certificates and expiry
class AddCertificatesToCkycConnections < ActiveRecord::Migration[8.1]
  def change
    change_table :ckyc_connections, bulk: true do |t|
      t.text :encryption_cert_pem
      t.text :signing_cert_pem
      t.text :mtls_cert_pem
    end
  end
end
