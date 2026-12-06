# frozen_string_literal: true

# Looks for secrets in a built code copy before it is published (X25). A finding stops the copy: the
# previous one stays current and CapHive super users are alerted with the file names.
#
# The shapes are deliberately specific (provider key prefixes, private-key headers, long values
# assigned to a key/secret/token/password name) so ordinary code does not trip it.
#
# @see openspec/changes/add-support-assistant/design.md (card ⑥ Code copy)
module SupportAssistantSecretScan
  SHAPES = {
    "AWS access key" => /\b(?:AKIA|ASIA)[0-9A-Z]{16}\b/,
    "OpenAI key" => /\bsk-(?:proj-|svcacct-|admin-)?[A-Za-z0-9_-]{20,}\b/,
    "Anthropic key" => /\bsk-ant-[A-Za-z0-9_-]{20,}\b/,
    "Google API key" => /\bAIza[0-9A-Za-z_-]{35}\b/,
    "Slack token" => /\bxox[abprs]-[0-9A-Za-z-]{10,}\b/,
    "GitHub token" => /\bgh[pousr]_[A-Za-z0-9]{30,}\b/,
    "Private key" => /-----BEGIN (?:RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----/,
    # A long base64/hex literal assigned to a name that says key / secret / token / password
    "Assigned secret" => %r{(?:key|secret|token|password)["']?\s*(?:=|:|=>)\s*["'][A-Za-z0-9+/=_-]{32,}["']}i
  }.freeze

  # Text files only; a copy is ~6k files, read once.
  TEXT_FILES = "**/*.{rb,erb,yml,yaml,md,js,rake,json,txt,html}"

  # Values that look like keys but are documented examples
  ALLOWED = [/EXAMPLEKEY/i, /x{16,}/i, /\.\.\./].freeze

  # A real key body line under a private-key header (a doc's "..." placeholder is not one)
  KEY_BODY = %r{\A\s*[A-Za-z0-9+/=]{40,}\s*\z}

  module_function

  # @param root [Pathname, String]
  # @return [Array<Hash>] { "path", "line", "kind" } — never the matched value itself
  def scan(root)
    root = File.expand_path(root.to_s)
    Dir.glob(File.join(root, TEXT_FILES)).flat_map do |path|
      next [] unless File.file?(path)

      findings_in(path).map { |line, kind| { "path" => path.delete_prefix("#{root}/"), "line" => line, "kind" => kind } }
    end
  end

  # @return [Array<Array(Integer, String)>] line number and kind per finding
  def findings_in(path)
    text = File.read(path)
    return [] unless text.valid_encoding?

    lines = text.lines
    lines.each_with_index.flat_map do |line, index|
      SHAPES.filter_map do |kind, shape|
        match = line[shape]
        next unless match && ALLOWED.none? { |ok| match.match?(ok) }
        next if kind == "Assigned secret" && identifier?(match)
        next if kind == "Private key" && !lines[index + 1].to_s.match?(KEY_BODY)

        [index + 1, kind]
      end
    end
  end

  # foreign_key: 'aggregate_portfolio_investment_id', key: "opportunity_won_to_draft" — a name, not a
  # secret: a secret mixes letters and digits; a name is letters and underscores.
  def identifier?(match)
    value = match[/["']([^"']+)["']\z/, 1].to_s
    value.match?(/\A[a-z_]+\z/i) || !value.match?(/\d/)
  end
end
