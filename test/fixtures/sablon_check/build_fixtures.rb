# Writes every named Template Check fixture as a .docx for manual QA (qa-checklist.md):
#   ruby test/fixtures/sablon_check/build_fixtures.rb [output_dir]   (default tmp/sablon_check_fixtures)
# The Cucumber steps build the same files per scenario (features/step_definitions/template_check_steps.rb).
require "fileutils"
require "zip"
require "nokogiri"
require "cgi"
require_relative "sablon_check_fixtures"

dir = ARGV[0] || File.expand_path("../../../tmp/sablon_check_fixtures", __dir__)
FileUtils.mkdir_p(dir)
SablonCheckFixtures::TEMPLATES.each_key { |name| puts SablonCheckFixtures.write(name, dir) }
