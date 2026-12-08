# Drift guard for Cucumber feature tagging — see features/TAGS.md.
#
# Every live feature file (one with an uncommented `Feature:` line) must carry exactly one area
# tag on its Feature-level tag line, chosen from CUCUMBER_AREA_TAGS, and live under the folder
# of that name (features/funds/ ↔ @funds; api/ and security/ excepted). Type tags are optional.
# Scenario-level tags (driver tags like @rack_test, hook tags like @integration_stubs, labels) are
# not checked per file: they mean something to support code, not to this taxonomy.
#
# Area tags carry no prefix, so the lint also refuses any Before/After/Around hook that names an
# area tag: a hook on @kyc would silently run for every KYC scenario. (That is why the old
# @integrations hook tag became @integration_stubs.)
#
#   bin/rails cucumber:tags:lint
namespace :cucumber do
  namespace :tags do
    CUCUMBER_AREA_TAGS = %w[
      @funds @startups @secondaries @ai @integrations @kyc
      @documents @reports @auth @ops @mobile @core
    ].freeze

    # Folders whose features belong to many areas; everywhere else the top folder is the area.
    CUCUMBER_CROSS_CUTTING_FOLDERS = %w[api security].freeze

    desc "Check every feature file has exactly one known area tag (features/TAGS.md)"
    task :lint do
      problems = []

      Dir.glob("features/**/*.feature").sort.each do |path|
        lines = File.readlines(path)

        # Fully commented-out (parked) files have no live Feature: line and are skipped.
        fi = lines.index { |l| l =~ /^\s*Feature:/ }
        next unless fi

        # Feature-level tags = the @-lines directly above Feature: (blank lines and comments in
        # between are allowed by Gherkin, so step over them).
        tags = []
        (fi - 1).downto(0) do |i|
          s = lines[i].strip
          break unless s.empty? || s.start_with?("#", "@")

          tags.concat(s.scan(/@[\w:-]+/)) if s.start_with?("@")
        end

        # Exactly one area tag per file.
        areas = tags & CUCUMBER_AREA_TAGS
        problems << "#{path}: no area tag (one of #{CUCUMBER_AREA_TAGS.join(' ')})" if areas.empty?
        problems << "#{path}: several area tags #{areas.join(' ')}" if areas.size > 1

        # The top folder names the area (features/funds/… is @funds), except the two cross-cutting
        # folders: api/ and security/ hold features of every area.
        top = path.split("/")[1]
        next if areas.size != 1 || CUCUMBER_CROSS_CUTTING_FOLDERS.include?(top)

        problems << "#{path}: tagged #{areas.first} but lives in features/#{top}/" if "@#{top}" != areas.first
      end

      # No hook may be keyed on an area tag: scan every Ruby file Cucumber loads under features/.
      Dir.glob("features/**/*.rb").sort.each do |path|
        File.foreach(path).with_index(1) do |line, n|
          # The tag expression inside Before("…") / After('…') / Around("…").
          expr = line[/\b(?:Before|After|Around)\(\s*["']([^"']+)["']/, 1] or next
          hit = expr.scan(/@[\w-]+/) & CUCUMBER_AREA_TAGS
          problems << "#{path}:#{n}: hook on area tag #{hit.join(' ')} — rename the hook tag" if hit.any?
        end
      end

      if problems.empty?
        puts "cucumber:tags:lint OK"
      else
        puts problems
        abort "cucumber:tags:lint: #{problems.size} problem(s) — see features/TAGS.md"
      end
    end
  end
end
