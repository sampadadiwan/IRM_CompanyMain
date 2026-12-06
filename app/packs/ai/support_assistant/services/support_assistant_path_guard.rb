# frozen_string_literal: true

# Confines every code read to one copy (<base>/<rev>/). A path the model sends is checked in this
# order, and only a path that passes every step is read:
#
#   1. not empty, not absolute, no "~", no NUL, no backslash, no ".." segment   → else :blocked (alert)
#   2. the real path (symlinks resolved) exists                                 → else :missing
#   3. the real path is inside the copy                                         → else :blocked (alert)
#   4. a regular file, not a link                                               → else :missing
#   5. an allowed extension, and not the symbol index                           → else :missing
#
# :missing reads "not found" to the model whether the file is excluded or absent, so it cannot tell
# which security files exist (X22). :blocked is a path trick and is flagged (X18–X20).
#
# @see openspec/changes/add-support-assistant/design.md (card ⑤ Code tools)
class SupportAssistantPathGuard
  EXTENSIONS = %w[.rb .erb .yml .yaml .md .js .rake .json].freeze

  attr_reader :root

  # @param root [Pathname, String] the pinned copy
  def initialize(root)
    @root = File.realpath(root.to_s)
  end

  # @param path [String] as the model sent it
  # @return [Array(Symbol, String|nil)] [:ok, absolute path], [:blocked, nil] or [:missing, nil]
  def resolve(path)
    # Step 1 — X18, X19, X20: path tricks
    return [:blocked, nil] if trick?(path)

    # Step 2 — the real path; a missing file is "not found"
    real = real_path(path)
    return [:missing, nil] unless real

    # Step 3 — X21: outside the copy after resolving links
    return [:blocked, nil] unless real == root || real.start_with?("#{root}/")
    # Step 4, 5 — X23, X24: only plain files with an allowed extension; the index is not readable
    return [:missing, nil] unless readable_file?(real)

    [:ok, real]
  end

  # For directories (list_code_dir, path_prefix): the same tricks are blocked; must stay inside.
  #
  # @return [Array(Symbol, String|nil)]
  def resolve_dir(path)
    return [:ok, root] if path.to_s.strip.empty? || path.to_s.strip == "."
    return [:blocked, nil] if trick?(path)

    real = real_path(path)
    return [:missing, nil] unless real
    return [:blocked, nil] unless real == root || real.start_with?("#{root}/")
    return [:missing, nil] unless File.directory?(real)

    [:ok, real]
  end

  # @param absolute [String]
  # @return [String] the path as the model sees it
  def relative(absolute)
    absolute.delete_prefix("#{root}/")
  end

  # @return [Boolean] true for a file the tools may show
  def readable_file?(real)
    File.file?(real) && !File.symlink?(real) && EXTENSIONS.include?(File.extname(real)) &&
      real != File.join(root, SupportAssistantSymbolIndex::FILE_NAME)
  end

  private

  # @return [String, nil] the path with links resolved, or nil when it does not exist
  def real_path(path)
    File.realpath(File.join(root, path.to_s))
  rescue Errno::ENOENT, Errno::ENOTDIR, Errno::ELOOP
    nil
  end

  def trick?(path)
    text = path.to_s
    text.strip.empty? || text.start_with?("/", "~") || text.include?("\0") || text.include?("\\") ||
      text.split("/").include?("..")
  end
end
