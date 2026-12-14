# Template setting "Generate only when KYC is verified" (openspec/changes/archive/2026-11-28-template-kyc-verification-toggle, D1).
# Default true keeps every existing template KYC-gated, so no backfill is needed (E1).
class AddRequireKycVerifiedToDocuments < ActiveRecord::Migration[8.1]
  def change
    add_column :documents, :require_kyc_verified, :boolean, null: false, default: true
  end
end
