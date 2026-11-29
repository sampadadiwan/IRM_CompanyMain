# phone_change_requests.code_digest must be nullable: PhoneChangeStart opens the request with
# no code, and SendPhoneChangeCodeJob generates the code and stores its digest afterwards.
#
# 20261021120000_create_phone_change_requests already creates the column nullable, so on
# production (built from that migration) this is a no-op. Development databases that hold an
# earlier draft of the table have it NOT NULL; every schema dump from such a database put
# `null: false` back into db/schema.rb and db/schema_test.rb, and every phone change then
# failed with a NOT NULL violation in Cucumber. This migration brings those databases in line.
class MakePhoneChangeRequestsCodeDigestNullable < ActiveRecord::Migration[8.1]
  def change
    # Allow NULL until the code job writes the digest.
    change_column_null :phone_change_requests, :code_digest, true
  end
end
