# Builds the SOQL the connector sends: object and field names are constants in the connector; values
# are quoted here (backslash and quote escaped), never interpolated raw (design security item 5).
module SalesforceSoql
  module_function

  def quote(value)
    "'#{value.to_s.gsub('\\') { '\\\\' }.gsub("'") { "\\'" }}'"
  end

  def like(value)
    escaped = value.to_s.gsub('\\') { '\\\\' }.gsub("'") { "\\'" }.gsub("%") { '\\%' }.gsub("_") { '\\_' }
    "'%#{escaped}%'"
  end

  def datetime(time) = time.utc.strftime("%Y-%m-%dT%H:%M:%SZ")
end
