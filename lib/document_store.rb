# frozen_string_literal: true

require_relative "app_region"

# Which S3 buckets this server keeps documents in: those of the AWS region it runs in (AppRegion).
# Database backups are NOT chosen here: they keep using AWS_S3_BUCKET.
module DocumentStore
  Bucket = Data.define(:name, :region)
  # server_region is nil off AWS. local: whether documents are kept in the server's own region
  Choice = Data.define(:documents, :uploads, :server_region) do
    def local? = server_region.nil? || documents.region == server_region
  end
  Grade = Data.define(:status, :detail)

  module_function

  # Decided once per process
  def current
    @current ||= choose
  end

  def choose(site: AppRegion.site, env: ENV)
    if site.nil?
      bucket = Bucket.new(name: env["AWS_S3_BUCKET"].to_s, region: env["AWS_S3_REGION"].to_s)
      return Choice.new(documents: bucket, uploads: bucket, server_region: nil)
    end

    region = site.pick(site.entry["ready"])
    entry = site.regions.fetch(region)
    Choice.new(documents: Bucket.new(name: entry.fetch("documents"), region: region),
               uploads: Bucket.new(name: entry.fetch("uploads"), region: region), server_region: site.server)
  end

  # dr:verify: are documents kept in the region this server runs in?
  def grade(choice = current)
    where = "#{choice.documents.name} (#{choice.documents.region})"
    return Grade.new(status: :ok, detail: "#{where}, this server's own region") if choice.local?

    Grade.new(status: :warn, detail: "this server is in #{choice.server_region} but uses #{where}: documents stop opening if that " \
                                     "region is lost. Set up this region's buckets, then set ready: true in config/regions.yml")
  end
end
