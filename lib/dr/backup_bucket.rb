# frozen_string_literal: true

module Dr
  # Which bucket a site's NEW database backups go to, by the region its database runs in:
  # the region's `backups` in config/regions.yml, else "<AWS_S3_BUCKET>-backup-xtra".
  #
  # A recovery region lists its own, because the lost region's bucket may be unreachable, and the
  # locked copy beside it still receives the old site's files: two histories must not mix.
  # Where a RESTORE reads from is a different question: Dr::BackupSource.
  module BackupBucket
    Place = Data.define(:bucket, :region)

    module_function

    # site_name: "production.in"
    def for_region(region, site_name:, env: ENV, config: YAML.safe_load_file(AppRegion::CONFIG))
      own = config.dig(site_name, "regions", region, "backups")
      return Place.new(bucket: own, region: region) if own

      Place.new(bucket: "#{env.fetch('AWS_S3_BUCKET')}-backup-xtra", region: env.fetch("AWS_S3_REGION"))
    end

    # On a server: its own region's. Anywhere else (a laptop): the live region's, from .env
    def here(env: ENV, region: AppRegion.server_region, site_name: "#{Rails.env}.#{env['CURRENT_SITE'].to_s.downcase}")
      for_region(region || env.fetch("AWS_S3_REGION"), site_name: site_name, env: env)
    end

    # The live region's, wherever this runs
    def live(env: ENV, site_name: "#{Rails.env}.#{env['CURRENT_SITE'].to_s.downcase}")
      for_region(env.fetch("AWS_S3_REGION"), site_name: site_name, env: env)
    end
  end
end
