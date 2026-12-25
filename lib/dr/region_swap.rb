# frozen_string_literal: true

module Dr
  # After a real recovery the recovery region IS the live one. This rewrites the settings that say which
  # is which, so deploys, checks, images and the next recovery all look the right way round.
  # The recovered servers do not wait for it: each finds its own region's services by itself (AppRegion).
  #
  # Pure: text in, text out. Comments and everything unrelated are kept as they are.
  module RegionSwap
    ENV_PAIRS = [%w[AWS_REGION AWS_BACKUP_REGION], %w[AWS_S3_REGION AWS_S3_REPLICA_REGION], %w[AWS_S3_BUCKET AWS_S3_BUCKET_REPLICA]].freeze
    # The second copy of the new site's backups: the old live bucket
    BACKUP_COPY = "AWS_S3_BUCKET_REPLICA_XTRA"

    module_function

    # .env.<site>
    def env_text(text, old_live_backups:)
      values = ENV_PAIRS.flatten.to_h { |key| [key, text[/^#{key}=(.*)$/, 1]] }
      missing = values.select { |_key, value| value.to_s.empty? }.keys
      raise ArgumentError, "these settings are missing: #{missing.join(', ')}" if missing.any?

      swapped = ENV_PAIRS.reduce(text) do |result, (one, other)|
        set(set(result, one, values[other]), other, values[one])
      end
      return set(swapped, BACKUP_COPY, old_live_backups) if swapped.match?(/^#{BACKUP_COPY}=/)

      swapped.sub(/^AWS_S3_BUCKET_REPLICA=.*$/) { |line| "#{line}\n#{BACKUP_COPY}=#{old_live_backups}" }
    end

    # config/regions.yml: the site's new home, and a backup bucket for the old one, now the recovery region
    def regions_text(text, site_name:, new_home:, old_home_backups:)
      site = YAML.safe_load(text).fetch(site_name)
      old_home = site.fetch("home")
      raise ArgumentError, "#{site_name} already lives in #{new_home}" if old_home == new_home
      raise ArgumentError, "#{new_home} is not listed for #{site_name}" unless site["regions"].key?(new_home)

      section = text[/^#{Regexp.escape(site_name)}:\n(?:[ \t].*\n|\n)*/]
      changed = section.sub("  home: #{old_home}\n", "  home: #{new_home}\n")
      unless site["regions"][old_home]["backups"]
        changed = changed.sub(/^    #{old_home}:\n(?:      .*\n)*?      ready: .*\n/) { |entry| "#{entry}      backups: #{old_home_backups}\n" }
      end
      text.sub(section) { changed }
    end

    def set(text, key, value)
      text.sub(/^#{key}=.*$/) { "#{key}=#{value}" }
    end
  end
end
