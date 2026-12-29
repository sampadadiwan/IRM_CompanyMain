# frozen_string_literal: true

module Dr
  # What a real recovery (aws:dr_recover) has already done, on disk, so running it again continues.
  # A finished step never runs twice: the restore begins by deleting the database.
  class RecoveryJournal
    # An unfinished recovery older than this is not continued without being told to: its restored data
    # and branch are from another day
    STALE_AFTER = 24 * 3600

    attr_reader :data

    def initialize(path, now: Time.now)
      @path = path
      @now = now
      @data = File.exist?(path) ? JSON.parse(File.read(path)) : { "started" => now.to_i, "done" => {}, "notes" => {} }
    end

    def started? = data["done"].any?
    def done?(step) = data["done"].key?(step)
    def stale? = started? && @now.to_i - data["started"] > STALE_AFTER

    # Runs the block once. Its answer (text) is kept and returned on later runs
    def step(name)
      return data["notes"][name] if done?(name)

      note = yield
      data["done"][name] = Time.now.to_i
      data["notes"][name] = note.to_s
      save
      note.to_s
    end

    def []=(key, value)
      data[key] = value
      save
    end

    def [](key) = data[key]

    # Finished: kept for the record, out of the way of the next recovery
    def finish
      File.rename(@path, @path.sub(/\.json\z/, "-#{data['started']}-finished.json"))
    end

    private

    # Written whole to a second file first: a crash in the middle must not lose what was done
    def save
      FileUtils.mkdir_p(File.dirname(@path))
      File.write("#{@path}.new", JSON.pretty_generate(data))
      File.rename("#{@path}.new", @path)
    end
  end
end
