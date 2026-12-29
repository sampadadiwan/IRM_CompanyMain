# frozen_string_literal: true

module Dr
  # Can the recovered app hand a user a real document? Takes the newest files named in the restored
  # database and downloads one in full: this proves the database and the file store belong together,
  # which a check that the bucket answers does not. Reads only.
  module DocumentDownload
    # Recent files to try: the newest may have been deleted on the live site since the backup
    TRIES = 5
    # Skip very large files, to keep the check quick
    MAX_BYTES = 25 * 1024 * 1024

    module_function

    # rows: [id, Shrine file_data JSON], newest first. The block returns a file's bytes, or raises.
    # Never shows a file name: the result goes into a report that is kept.
    def grade(rows)
      grade = BackupSchedule::Grade
      files = rows.filter_map do |id, json|
        data = JSON.parse(json)
        size = data.dig("metadata", "size").to_i
        [id, data, size] if data["storage"] == "store" && size.between?(1, MAX_BYTES)
      end.first(TRIES)
      return grade.new(:warn, "the restored database has no document to try") if files.empty?

      problems = files.each_with_object([]) do |(id, data, size), seen|
        got = yield(data).bytesize
        missed = " (#{seen.size} newer could not be read: #{seen.join('; ')})" if seen.any?
        return grade.new(:ok, "document #{id} downloaded in full, #{size} bytes#{missed}") if got == size

        seen << "document #{id}: #{got} of #{size} bytes"
      rescue StandardError => e
        seen << "document #{id}: #{e.class.name.demodulize}"
      end
      grade.new(:fail, "none of the #{files.size} newest documents could be downloaded: #{problems.join('; ')}")
    end
  end
end
