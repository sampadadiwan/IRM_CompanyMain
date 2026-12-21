# frozen_string_literal: true

# doorkeeper.rb has force_pkce, but these columns (from `rails generate doorkeeper:pkce`) were never added: there was nowhere to
# keep a client's code_challenge, so Doorkeeper up to 5.9.9 accepted any code_verifier from a public client. From 5.9.10 it refuses
# the authorization instead, so deploy this with, or before, that version.
class AddPkceToOauthAccessGrants < ActiveRecord::Migration[8.1]
  def change
    change_table :oauth_access_grants, bulk: true do |t|
      t.string :code_challenge
      t.string :code_challenge_method
    end
  end
end
