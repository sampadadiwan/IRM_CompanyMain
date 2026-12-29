# frozen_string_literal: true

# QUERY_AUDIT=1 — which queries does each request and job run, and which repeat?
#
# Opt-in only: with QUERY_AUDIT unset this file defines nothing and hooks nothing.
#
# Why not read the debug log: Capybara's server answers a page and its turbo-frames on parallel
# threads, so their SQL lines interleave in one log and cannot be tied back to a request. SQL
# notifications fire on the thread that ran the query, so a per-thread stack attributes them exactly.
#
# Writes one JSON line per controller action / job to tmp/query_audit/<TEST_ENV_NUMBER>.jsonl:
#   total / cached   all SELECTs etc., and how many of them the query cache answered
#   repeats          statements seen 2+ times: count, distinct bind values (1 = the same query asked
#                    again; many = one per row, an N+1), rows, and the app frames that ran them
#   big              statements that returned BIG_ROWS+ rows
return if ENV["QUERY_AUDIT"].blank?

require "json"
require "fileutils"

module QueryAudit
  OUT_DIR = Rails.root.join("tmp/query_audit")
  IGNORED_NAMES = %w[SCHEMA TRANSACTION].freeze
  BIG_ROWS = 200
  MAX_FRAMES = 8
  # Trailing slash: frames are matched on, and shown relative to, "<root>/"
  # (Rails/FilePath would drop that slash, which leaves every call site empty)
  ROOT = File.join(Rails.root.to_s, "").freeze # rubocop:disable Rails/FilePath

  # One controller action or job, while it runs
  Context = Struct.new(:kind, :name, :path, :format, :statements, :total, :cached, :big)

  class << self
    def stack
      # Thread variable, not Thread.current[]: a fiber inside the request must see the same stack
      Thread.current.thread_variable_get(:query_audit) ||
        [].tap { |s| Thread.current.thread_variable_set(:query_audit, s) }
    end

    def track(kind, name, path: nil, format: nil)
      stack.push(Context.new(kind, name, path, format, {}, 0, 0, []))
      yield
    ensure
      write(stack.pop)
    end

    # Jobs run inline inside the request that enqueued them; their queries count for the job only
    def record(payload)
      context = stack.last
      return if context.nil? || IGNORED_NAMES.include?(payload[:name])

      sql = fingerprint(payload[:sql])
      context.total += 1
      context.cached += 1 if payload[:cached]
      entry = (context.statements[sql] ||= { n: 0, cached: 0, rows: 0, binds: {}, sites: Hash.new(0) })
      entry[:n] += 1
      entry[:cached] += 1 if payload[:cached]
      entry[:rows] += payload[:row_count].to_i
      # The raw SQL is part of the key: values written into the SQL (IN lists, ancestry) are not binds
      entry[:binds][[payload[:sql], binds(payload)].hash] = true
      entry[:sites][site] += 1
      context.big << [sql, payload[:row_count]] if payload[:row_count].to_i >= BIG_ROWS
    end

    private

    # Same statement shape regardless of values: numbers, strings and IN-list length are folded
    def fingerprint(sql)
      sql.gsub(/'(?:[^']|'')*'/, "?").gsub(/\b\d+\b/, "?").gsub(/\((?:\?,\s*)+\?\)/, "(?)")
    end

    def binds(payload)
      values = payload[:type_casted_binds]
      values.respond_to?(:call) ? values.call : values
    end

    # Nearest app frames, innermost first, relative to the repo
    def site
      frames = []
      Thread.each_caller_location do |location|
        path = location.path
        next unless path&.start_with?("#{ROOT}app/", "#{ROOT}lib/", "#{ROOT}config/")

        frames << "#{path.delete_prefix(ROOT)}:#{location.lineno}"
        break if frames.size >= MAX_FRAMES
      end
      frames.join(" < ")
    end

    def write(context)
      return if context.total.zero?

      repeats = context.statements.select { |_, e| e[:n] > 1 }.map do |sql, e|
        { sql:, n: e[:n], cached: e[:cached], rows: e[:rows], distinct: e[:binds].size,
          sites: e[:sites].sort_by { |_, n| -n }.first(3) }
      end
      line = { kind: context.kind, name: context.name, path: context.path, format: context.format,
               total: context.total, cached: context.cached, repeats:, big: context.big.first(10) }
      File.open(OUT_DIR.join("#{ENV.fetch('TEST_ENV_NUMBER', '0')}.jsonl"), "a") { |f| f.puts(line.to_json) }
    end
  end
end

FileUtils.mkdir_p(QueryAudit::OUT_DIR)

ActiveSupport::Notifications.subscribe("sql.active_record") { |event| QueryAudit.record(event.payload) }

# prepend: outermost, so authentication and other callbacks' queries are counted too.
# API controllers (mobile, webhooks) do not inherit from Base, so both roots are covered.
module QueryAuditRequests
  def process_action(*)
    QueryAudit.track("request", "#{self.class.name}##{action_name}",
                     path: request.fullpath, format: request.format&.symbol) { super }
  end
end
# The hook fires once for Base and once for API
ActiveSupport.on_load(:action_controller) { prepend QueryAuditRequests }

module QueryAuditJobs
  def perform_now(*)
    QueryAudit.track("job", self.class.name) { super }
  end
end
ActiveSupport.on_load(:active_job) { prepend QueryAuditJobs }
