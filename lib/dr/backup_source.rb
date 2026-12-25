# frozen_string_literal: true

module Dr
  # Chooses WHICH backup a recovery restores, and from which region, before any database is deleted.
  #
  # The newest COMPLETE backup wins; on a tie the primary region is used. Both database servers are
  # then given that backup by name, so they can never restore different ones.
  #
  # Modes (SOURCE=... overrides the default):
  #   auto     - compare both regions (a real production recovery), and the backups the recovered
  #              site has made itself: a restore after users moved must not bring back older data
  #   recovery - only the recovery region's copy, never contacting the primary (production drills:
  #              the primary is healthy during a drill, so the fallback would otherwise go untested)
  #   primary  - only the primary region (staging: its copy is in the same region)
  module BackupSource
    MODES = %w[auto primary recovery].freeze
    # One object per backup (staging) or one per piece (production, written by xbcloud)
    SINGLE_OBJECT = "backup.xbstream"
    PIECE = /\A(?<file>.+)\.(?<number>\d{20})\z/
    # Every file's last piece is an xbstream end marker: 14 bytes plus the file's name
    END_PIECE_BYTES = 14
    # Written at the end of every backup. Without them xtrabackup cannot prepare the data.
    NEEDED_FILES = %w[xtrabackup_checkpoints xtrabackup_info xtrabackup_logfile].freeze
    # How many nightly fulls to go back through before giving up on a region
    FULLS_TO_TRY = 3

    # role: "primary" / "recovery" / "new site"
    Site = Data.define(:role, :bucket, :region)
    # incr is nil when only the full is usable. notes: what was passed over, and why
    Choice = Data.define(:site, :full, :incr, :notes) do
      # "2026-12-24_043001", so names compare as times
      def taken_at = (incr || full)[/\A[\d-]+_\d+/]

      def summary
        "#{incr || full}#{" on #{full}" if incr} from the #{site.role} region (#{site.region}, #{site.bucket})"
      end
    end

    class NothingUsable < StandardError; end

    module_function

    def mode(stack:, drill:, env: ENV)
      asked = env["SOURCE"].to_s.strip
      raise ArgumentError, "SOURCE must be one of #{MODES.join(', ')}, not '#{asked}'" unless asked.empty? || MODES.include?(asked)
      return asked unless asked.empty?
      return "primary" if stack == "staging"

      drill ? "recovery" : "auto"
    end

    # The regions this mode may read, primary first
    def sites(mode, env: ENV)
      primary = Site.new(role: "primary", **BackupBucket.live(env: env).to_h)
      here = BackupBucket.here(env: env)
      new_site = Site.new(role: "new site", **here.to_h) unless here.bucket == primary.bucket
      copy = env["AWS_S3_BUCKET_REPLICA_XTRA"].presence || (env["AWS_S3_BUCKET_REPLICA"].present? && "#{env['AWS_S3_BUCKET_REPLICA']}-backup-xtra")
      # Staging names its own bucket as its copy. Buckets are compared, not regions: once a recovery
      # points the documents at the recovery region, both settings name that region.
      separate = copy && env["AWS_S3_REPLICA_REGION"].present? && copy != primary.bucket
      recovery = Site.new(role: "recovery", bucket: copy, region: env["AWS_S3_REPLICA_REGION"]) if separate
      raise ArgumentError, "SOURCE=recovery, but this environment has no backup copy in another region" if mode == "recovery" && recovery.nil?

      { "primary" => [primary], "recovery" => [recovery] }.fetch(mode) { [primary, recovery, new_site].compact }
    end

    # reader: folders(site) => backup names; objects(site, name) => { object name => bytes };
    # checkpoint(site, name) => the text of xtrabackup_checkpoints, "" when it cannot be read alone.
    # Raises NothingUsable when no region has a complete backup, so the caller deletes nothing.
    def choose(sites, reader)
      notes = []
      unreadable = []
      choices = sites.filter_map do |site|
        # The copy is also compared with the primary, when that is one of the regions being read
        # and it answered: a dead region is waited for once, not again for every backup
        original = (sites - unreadable).find { |other| other.role == "primary" } if site.role == "recovery"
        newest_complete(site, reader, notes, original)
      rescue StandardError => e
        unreadable << site
        notes << "#{site.role} region (#{site.region}) could not be read: #{e.class.name.demodulize}: #{e.message.to_s.lines.first.to_s.strip}"
        nil
      end
      raise NothingUsable, "No complete backup can be read, so nothing was deleted. #{notes.join('; ')}" if choices.empty?

      # max_by keeps the first of equals, and the primary is listed first
      choices.max_by(&:taken_at).with(notes: notes)
    end

    # The newest complete full, plus the newest complete incremental that belongs to it
    def newest_complete(site, reader, notes, original)
      names = reader.folders(site).grep(/\A\d{4}-\d{2}-\d{2}_\d{6}-(full|incr)\z/).sort
      fulls = names.grep(/-full\z/)
      usable = lambda do |name|
        problem = problem_with(name, site, reader, original)
        notes << "#{name} passed over in the #{site.role} region: #{problem}" if problem
        problem.nil?
      end

      full = fulls.last(FULLS_TO_TRY).reverse.find(&usable)
      if full.nil?
        notes << "#{site.role} region (#{site.region}) has no complete full backup"
        return nil
      end

      incrs = names.grep(/-incr\z/).select { |name| name > full }
      incr = incrs.rfind { |name| belongs?(name, full, fulls, site, reader, notes) && usable.call(name) }
      Choice.new(site: site, full: full, incr: incr, notes: [])
    end

    # Was this incremental taken against this full? They are taken against the last full that RAN,
    # so after a full that failed to upload or was not copied, they do not fit the one before it,
    # and the restore would fail only once the database is gone.
    def belongs?(incr, full, fulls, site, reader, notes)
      starts = reader.checkpoint(site, incr)[/from_lsn = (\d+)/, 1]
      ends = reader.checkpoint(site, full)[/to_lsn = (\d+)/, 1]
      fits = if starts && ends then starts == ends
             else
               # Not readable without a download (single-object backups): never go past a newer full
               fulls.none? { |name| name > full && name < incr }
             end
      notes << "#{incr} passed over in the #{site.role} region: it belongs to a different full than #{full}" unless fits
      fits
    end

    # nil when the backup is whole, else what is wrong with it
    def problem_with(name, site, reader, original)
      objects = reader.objects(site, name)
      return incomplete_reason(objects) if incomplete_reason(objects) || original.nil?

      # A file missing altogether from the copy shows up only against the original. The primary
      # being unreadable is no reason to distrust the copy: that is when the copy is needed.
      expected = begin
        reader.objects(original, name)
      rescue StandardError
        {}
      end
      missing = expected.count { |key, bytes| objects[key] != bytes }
      "#{missing} of #{expected.size} objects not copied yet" if missing.positive?
    end

    # Judges one backup from its listing alone; nothing is downloaded
    def incomplete_reason(objects)
      # S3 shows a single object only once it is whole
      return (objects[SINGLE_OBJECT].to_i.positive? ? nil : "its file is empty") if objects.key?(SINGLE_OBJECT)

      files = objects.filter_map { |key, bytes| (m = key.match(PIECE)) && [m[:file], m[:number].to_i, bytes] }.group_by(&:first)
      # Compressed files carry .zst (or .lz4 / .qp on older versions)
      needed = NEEDED_FILES.reject { |file| files.keys.any? { |name| name == file || name.start_with?("#{file}.") } }
      return "still uploading or copying (no #{needed.join(', ')})" if needed.any?

      unfinished = files.count { |file, pieces| !whole_file?(file, pieces.sort_by { |piece| piece[1] }) }
      "still uploading or copying (#{unfinished} of #{files.size} files unfinished)" if unfinished.positive?
    end

    # Pieces 0, 1, 2 ... with no gap, the last one being the end marker
    def whole_file?(file, pieces)
      pieces.pluck(1) == (0...pieces.size).to_a && pieces.last[2] == END_PIECE_BYTES + file.bytesize
    end

    # Reads real buckets: listings, and one file of about 100 bytes per backup looked at.
    class S3Reader
      # credentials: { access_key_id:, secret_access_key: }, or empty for the SDK's own lookup
      def initialize(credentials = {})
        require "aws-sdk-s3"
        @credentials = credentials
        @clients = {}
        @objects = {}
      end

      def folders(site)
        client(site).list_objects_v2(bucket: site.bucket, delimiter: "/").flat_map { |page| page.common_prefixes.map { |p| p.prefix.chomp("/") } }
      end

      # Remembered: a tie asks for the primary's listing twice
      def objects(site, name)
        @objects[[site, name]] ||= client(site).list_objects_v2(bucket: site.bucket, prefix: "#{name}/").flat_map(&:contents)
                                               .to_h { |object| [object.key.delete_prefix("#{name}/"), object.size] }
      end

      # Plain text inside its piece, so no xbstream tool is needed
      def checkpoint(site, name)
        key = "xtrabackup_checkpoints.#{'0' * 20}"
        return "" unless objects(site, name).key?(key)

        @checkpoints ||= {}
        @checkpoints[[site, name]] ||= client(site).get_object(bucket: site.bucket, key: "#{name}/#{key}").body.read.b
      end

      private

      # A region that is down must cost seconds, not minutes: two tries of about 4 seconds each
      def client(site)
        @clients[site.region] ||= Aws::S3::Client.new(region: site.region, http_open_timeout: 4, http_read_timeout: 4,
                                                      retry_mode: "standard", max_attempts: 2, **@credentials)
      end
    end
  end
end
