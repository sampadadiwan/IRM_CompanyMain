# Read only used to mean "investors don't see it, the fund's team can still edit it". It now locks the field for
# everyone and shows it to investors, so the fields set that way become Internal, which keeps what people see and do.
class MakeReadOnlyCustomFieldsInternal < ActiveRecord::Migration[8.1]
  # Filled only by CKYC / KRA lookups (InvestorKyc::REGISTRY_STATUS_FIELDS): they stay locked
  LOOKUP_FIELDS = %w[ckyc_status ckyc_number kra_status kra_app_no].freeze

  def up
    # Regulatory fields were unlocked by the migration before this one
    regular = "read_only = TRUE AND (reg_env IS NULL OR reg_env = '')"
    lookups = LOOKUP_FIELDS.map { |name| connection.quote(name) }.join(", ")

    # Internal did nothing before this: a field that is also Required is one investors see and fill in today, so keep it so
    execute "UPDATE form_custom_fields SET internal = FALSE WHERE internal = TRUE AND required = TRUE AND read_only = FALSE"

    execute "UPDATE form_custom_fields SET internal = TRUE WHERE #{regular}"
    execute "UPDATE form_custom_fields SET read_only = FALSE WHERE #{regular} AND name NOT IN (#{lookups})"
  end

  # Nothing records which fields were Read only before
  def down; end
end
