# File and folder names each storage system accepts (document-storage-sync ④). CapHive names (a fund, an investor,
# a document) can hold characters a system refuses or names it reserves; each is replaced, trimmed and shortened
# here, so an upload is never refused for its name. Worked examples E7, E8, E9.
#
# - SharePoint / OneDrive: no " * : < > ? / \ |, no leading or trailing space, no trailing dot, not a reserved
#   device name (CON, PRN, AUX, NUL, COM0–9, LPT0–9), not .lock / desktop.ini / _vti_, not starting ~$; a segment
#   ≤ 255 characters and the whole path ≤ 400.
# - Google Drive: almost anything; "/" is allowed but reads as a path in every client, so it is replaced too.
# - Box: no / or \, no non-printable characters, no leading or trailing space, not "." or "..", ≤ 255 characters.
module DocumentStorageNames
  Rules = Data.define(:illegal, :reserved, :max_segment, :max_path, :no_trailing_dot)

  RULES = {
    sharepoint: Rules.new(illegal: %r{["*:<>?/\\|#%]}, reserved: /\A(?:con|prn|aux|nul|com\d|lpt\d|\.lock|desktop\.ini|_vti_.*)(?:\..*)?\z/i,
                          max_segment: 255, max_path: 400, no_trailing_dot: true),
    google_drive: Rules.new(illegal: %r{[/\\]}, reserved: /\A\z/, max_segment: 255, max_path: nil, no_trailing_dot: false),
    box: Rules.new(illegal: %r{[/\\]}, reserved: /\A\.{1,2}\z/, max_segment: 255, max_path: nil, no_trailing_dot: false)
  }.freeze

  # Folder names are kept shorter than files so a deep path stays within SharePoint's 400 characters
  FOLDER_MAX = 80
  FILE_MAX = 150

  module_function

  def rules(vendor) = RULES.fetch(vendor.to_sym)

  # A folder name ("Fund I: Class A" → "Fund I- Class A")
  def folder(vendor, name) = clean(vendor, name, FOLDER_MAX, fallback: "Untitled")

  # A file name with its extension kept whole (the extension is what opens it)
  def file(vendor, base, extension)
    ext = extension.to_s.downcase.gsub(/[^a-z0-9]/, "").first(10)
    stem = clean(vendor, base, FILE_MAX - ext.length - 1, fallback: "Document")
    ext.empty? ? stem : "#{stem}.#{ext}"
  end

  # The same name with " (n)" before its extension, for a name already used by another file (E9)
  def with_suffix(name, suffix)
    ext = File.extname(name)
    stem = name.delete_suffix(ext)
    "#{stem.first(FILE_MAX - ext.length - suffix.to_s.length - 3)} (#{suffix})#{ext}"
  end

  # SharePoint counts the whole path; a path that is too long has its file name shortened, keeping the extension
  def fit_path(vendor, folders, filename, root_path: "")
    limit = rules(vendor).max_path
    return filename unless limit

    used = ([root_path] + folders).join("/").length + 1
    room = limit - used
    return filename if filename.length <= room

    ext = File.extname(filename)
    "#{filename.delete_suffix(ext).first([room - ext.length, 8].max).rstrip}#{ext}"
  end

  def clean(vendor, name, max, fallback:)
    rule = rules(vendor)
    text = name.to_s.unicode_normalize(:nfc).gsub(/[[:cntrl:]]/, " ").gsub(rule.illegal, "-").squish
    text = text.delete_prefix("~$")
    text = text.first(max).strip
    text = text.sub(/\.+\z/, "").strip if rule.no_trailing_dot
    text = "_#{text}" if text.match?(rule.reserved) && text.present?
    text.presence || fallback
  end
end
