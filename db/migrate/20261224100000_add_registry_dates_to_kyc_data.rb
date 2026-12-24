# When the investor's record was last changed, and first created, at the registry (CKYC or KRA), as the registry
# said in the fetch that brought the record in. Columns, so the KYC list's Excel can show them for hundreds of KYCs
# without reading the stored answers (a CKYC answer averages 177 KB). Set by KycData when a fetch saves a successful
# record and cleared with the answer (openspec kyc-registry-last-updated, D1, D2). No backfill here: older rows are
# filled by docs/operations/kyc_registry_dates_backfill.md, run by hand.
class AddRegistryDatesToKycData < ActiveRecord::Migration[8.1]
  def change
    change_table :kyc_data, bulk: true do |t|
      t.date :registry_updated_on
      t.date :registry_created_on
    end
  end
end
