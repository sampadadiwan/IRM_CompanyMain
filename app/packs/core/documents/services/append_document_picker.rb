# Picks the documents a template's "append" list names, for the pages added after a generated document.
#
# Used by both lists on a template:
#   - Append KYC documents        (template_docs_to_append)            - docs on the investor KYC
#   - Append commitment documents (template_commitment_docs_to_append) - docs on the commitment, with :Tag
#
# The list is comma-separated. Each entry is a document name, matched case-insensitively, in which
# `*` stands for any run of characters (none included). Example, with the commitment holding
# "Side Letter - Fund I", "Side Letter - Fund II" and "NDA":
#
#   "Side Letter*"      -> Side Letter - Fund I, Side Letter - Fund II   (several matches: by name)
#   "*Fund II, NDA"     -> Side Letter - Fund II, NDA                     (entries keep their list order)
#   "NDA"               -> NDA                                            (no * = the exact name, as before)
#
# Why `*` and not regex: the list is split on "," and the commitment list uses ":" for the tag, so a
# regex could contain neither, and ops users would have to escape "." "(" etc. in ordinary names.
#
# With tags: true an entry may end in ":Tag" (the document's owner_tag), because a generated document
# and its e-signed copy share a name and differ only in tag: "Side Letter*:Signed" takes only the signed
# copies. No tag accepts any copy.
#
# A document matched by two entries is appended once, at its first entry. An entry matching nothing is
# skipped without an error.
class AppendDocumentPicker
  WILDCARD = "*".freeze
  # LIKE escape character. Not backslash: MySQL treats '\' inside a string literal as an escape itself,
  # and SQLite has no default LIKE escape, so one explicit, harmless character works on both.
  LIKE_ESCAPE = "!".freeze

  Entry = Struct.new(:pattern, :tag) do
    # Ruby twin of the SQL LIKE below, to order and tag-filter the rows the query returned
    def regexp
      @regexp ||= /\A#{pattern.split(WILDCARD, -1).map { |part| Regexp.escape(part) }.join('.*')}\z/i
    end

    def matches?(doc)
      regexp.match?(doc.name.to_s) && (tag.nil? || doc.owner_tag.to_s.casecmp?(tag))
    end

    def like
      pattern.downcase.gsub(/[#{LIKE_ESCAPE}%_]/) { |c| "#{LIKE_ESCAPE}#{c}" }.tr(WILDCARD, "%")
    end
  end

  def self.pick(documents, list, tags: false)
    new(list, tags:).pick(documents)
  end

  def initialize(list, tags: false)
    @entries = parse(list.to_s, tags)
  end

  # documents: the owner's documents relation (investor_kyc.documents / capital_commitment.documents)
  def pick(documents)
    return [] if @entries.empty?

    # One query for every entry; LOWER() so the match is case-insensitive on SQLite as on MySQL
    condition = (["LOWER(documents.name) LIKE ? ESCAPE '#{LIKE_ESCAPE}'"] * @entries.size).join(" OR ")
    candidates = documents.where(condition, *@entries.map(&:like)).to_a.sort_by { |doc| [doc.name.to_s.downcase, doc.id] }

    @entries.flat_map { |entry| candidates.select { |doc| entry.matches?(doc) } }.uniq
  end

  private

  def parse(list, tags)
    list.split(",").map(&:strip).compact_blank.filter_map do |raw|
      name = raw
      tag = nil
      if tags
        # rpartition: a name may itself contain ":"; the last one starts the tag. No ":" leaves it all in `tail`.
        head, _, tail = raw.rpartition(":")
        name, tag = head.blank? ? [tail, nil] : [head, tail.strip.presence]
      end
      name = name.strip
      # A lone "*" would append every document the owner has - almost certainly a typo, so it is ignored
      Entry.new(name, tag) unless name.delete(WILDCARD).empty?
    end
  end
end
