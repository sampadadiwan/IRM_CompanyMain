# frozen_string_literal: true

# Prints the real personal-fields list, resolved against the app's schema, for the node tests — the same
# JSON SupportConsoleCodeArchive ships, without booting Rails.
require "json"

module Rails
  def self.root = Pathname.new(File.expand_path("../../../..", __dir__))
end

require Rails.root.join("app/packs/ai/support_console/services/support_console_personal_fields")
puts SupportConsolePersonalFields.current.resolve(Rails.root.join("db/schema.rb")).to_json
