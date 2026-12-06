# frozen_string_literal: true

# E21 (whatsapp-assistant-trust) — the document links in an LP Assistant answer.
#
# On the web an answer links a document as [name](url), with a presigned S3 URL that DocumentUrlTool made: about
# 800 characters, valid for 15 minutes. WhatsApp cannot hide a URL behind link text, so the investor saw the
# whole URL, and it stopped working 15 minutes later. On WhatsApp the dispatcher sends the file itself instead;
# this finds which links are documents.
#
# A link counts as a document only when its path is a document file's key (FileUploader stores each file
# under ".../Documents/<id>/<name>") and that document's own key matches it exactly. The caller still
# decides whether the investor may have the document (the block); this only reads the URL.
#
# Example: "[SOA 2025](https://s3…/Demo%20Fund/…/Documents/11440/original-dee5….pdf?X-Amz-…)" → document 11440,
# when 11440's file key is "Demo Fund/…/Documents/11440/original-dee5….pdf".
module WhatsappDocumentLinks
  # [name](https://…) — a URL ends at a space or ")"; presigned URLs encode both
  MARKDOWN_LINK = %r{\[([^\]\n]+)\]\((https?://[^\s)]+)\)}
  # The end of a document file's key: Documents/<id>/<file>
  DOCUMENT_PATH = %r{/Documents/(\d+)/[^/]+\z}

  # markdown: the link as written in the answer; document: nil when the caller refused it
  Link = Struct.new(:markdown, :name, :url, :document, keyword_init: true)

  module_function

  # @param text [String] an assistant answer
  # @yieldparam document_id [Integer] a document the answer links — return it if the investor may have it, else nil
  # @return [Array<Link>] each document link, in order (document nil where the block refused it)
  def find(text)
    text.to_s.scan(MARKDOWN_LINK).filter_map do |name, url|
      document_id = document_id_in(url)
      next unless document_id

      document = yield(document_id)
      document = nil unless document && same_file?(url, document)
      Link.new(markdown: "[#{name}](#{url})", name: name.strip, url:, document:)
    end
  end

  # @return [Integer, nil] the document id in a document file URL's path
  def document_id_in(url)
    path_of(url)&.match(DOCUMENT_PATH)&.[](1)&.to_i
  end

  # X6 — the URL is this document's file, not another file under a "Documents/<id>/" path
  def same_file?(url, document)
    key = document.file&.id
    path = path_of(url)
    key.present? && path.present? && path.end_with?("/#{key}")
  end

  # "/bucket/Demo%20Fund/…" → "/bucket/Demo Fund/…"
  def path_of(url)
    path = URI.parse(url).path
    path && URI.decode_uri_component(path)
  rescue URI::InvalidURIError
    nil
  end
end
