require "erb"
require "yaml"
require "digest"
require "json"
require "nokogiri"
require_relative "../middleware/website_redirects"

# Build the static company website from website_src/ into public/website/.
#
# website_src/ is the SOURCE. public/website/ is GENERATED OUTPUT and is still
# committed, so a deploy never has to run the build — but never hand-edit a page
# there, it will be overwritten on the next build.
#
#   website_src/_layout.html.erb   the one skeleton every page renders through
#   website_src/_partials/         nav, mobile menu, footer, script tags
#   website_src/pages/<name>.html  YAML front matter + that page's body only
#   website_src/redirects.yml      old-site URL -> page 301s (checked, not rendered)
#
# The build also writes public/website/sitemap.xml from the page list, and
# aborts if a redirect in redirects.yml points at a page that does not exist.
#
# Assets (assets/css, assets/js, assets/img) are NOT templated and stay in
# public/website — the build only writes *.html and sitemap.xml. It stamps
# asset URLs with a content hash, which is why the old restamp-assets.sh is
# no longer needed.
module WebsiteBuild
  ROOT = File.expand_path("../..", __dir__).freeze
  SRC  = File.join(ROOT, "website_src").freeze
  OUT  = File.join(ROOT, "public", "website").freeze
  BASE = "https://caphive.com/".freeze

  # The binding every template is rendered against. Everything a page or partial
  # may reference is a method here — nothing else is in scope, so a typo in a
  # template fails the build instead of silently rendering an empty string.
  class Context
    attr_reader :title, :description, :og_title, :og_description, :content

    def initialize(name:, front_matter:, content:, builder:)
      @name    = name
      @fm      = front_matter
      @content = content
      @builder = builder

      @title          = @fm.fetch("title")
      @description    = @fm.fetch("description")
      # og_* fall back to the page title/description rather than being repeated
      @og_title       = @fm["og_title"] || @title
      @og_description = @fm["og_description"] || @description
    end

    # Canonical and og:url are always the file's own URL, so pages never carry
    # them — index.html is the site root rather than /index.html.
    def canonical
      BASE + (@name == "index.html" ? "" : @name)
    end

    def body_attrs
      @fm["data_page"] ? %( data-page="#{@fm['data_page']}") : ""
    end

    # Optional; only 404.html sets it today.
    def robots
      @fm["robots"] ? %(<meta name="robots" content="#{@fm['robots']}">\n) : ""
    end

    # The long-form pieces under /resources are og:type article; everything else
    # is a plain page.
    def og_type = @fm["og_type"] || "website"

    # Maintainer notes that sit above the nav on a handful of pages ("DRAFT FOR
    # REVIEW", 404's server-config note). Kept verbatim so nothing is lost.
    def body_top = @fm["body_top"].to_s

    def head_extra
      @fm["head_extra"] ? partial(@fm["head_extra"]) : ""
    end

    # Pages default to the shared bundle; index.html overrides with its own.
    def scripts = partial(@fm["scripts"] || "scripts")

    # Structured data (BlogPosting JSON-LD) on the long-form pieces, emitted
    # after the script tag exactly where it sits today.
    def body_extra = @fm["body_extra"].to_s

    def partial(name) = @builder.partial(name, self)
    def asset(path)   = @builder.asset(path)
    def binding_for   = binding
  end

  # Completes a rendered page's schema.org JSON-LD — the structured data Google
  # reads for rich results and AI assistants read to tell what a page is
  # about. Three jobs, all derived from what the page already says so nothing
  # is hand-kept twice:
  #
  #   1. BlogPosting blocks (hand-written in each article's body_extra) get the
  #      fields they kept omitting: description, image, dateModified, and a
  #      publisher/author that points at the one Organization node
  #      (_partials/organization_jsonld) instead of a nameless copy of it.
  #   2. BreadcrumbList, from the page's visible <nav class="crumbs">.
  #   3. FAQPage, from the page's visible .faq <details> blocks. Generated, not
  #      hand-written, because the hand-written copy drifted from the page
  #      (semantic-layer listed 7 of its 11 questions). A page that still
  #      carries its own FAQPage fails the build rather than ship two.
  class StructuredData
    ORG_ID   = "#{BASE}#organization".freeze
    LD_BLOCK = %r{<script type="application/ld\+json">\s*(.*?)\s*</script>}m

    def initialize(html, name:, front_matter:, modified:)
      @html = html
      @name = name
      @fm = front_matter
      @modified = modified
      @url = BASE + (name == "index.html" ? "" : name)
    end

    def apply
      types = existing_types
      if types.include?("FAQPage")
        raise "website: #{@name} has a hand-written FAQPage JSON-LD block — delete it; " \
              "the build generates one from the page's .faq section"
      end

      html = complete_blog_postings(@html)
      # Parse once for the two blocks generated from visible markup.
      doc = Nokogiri::HTML5(html)
      extra = [breadcrumb_list(doc), faq_page(doc)].compact
      return html if extra.empty?

      # Same place the hand-written blocks sit: just before </body>.
      html.sub(%r{</body>}) { "#{extra.map { |h| ld_script(h) }.join}</body>" }
    end

    private

    def existing_types
      @html.scan(LD_BLOCK).map { |(json)| JSON.parse(json)["@type"] }
    end

    # Rewrite each BlogPosting block in place with the missing fields filled.
    # Fields a page sets itself always win (||=) — this only fills gaps.
    def complete_blog_postings(html)
      html.gsub(LD_BLOCK) do
        # Capture the match before parsing — keep it independent of anything
        # JSON.parse might do to the last-match state.
        whole = Regexp.last_match(0)
        data = JSON.parse(Regexp.last_match(1))
        next whole unless data["@type"] == "BlogPosting"

        data["description"] ||= @fm["description"].to_s.gsub(/\s+/, " ").gsub("&amp;", "&").strip
        # Google wants an image on articles; every page shares og.png today.
        data["image"] ||= "#{BASE}og.png"
        # Never earlier than publication: a post dated ahead of its last commit
        # (scheduled, or back-filled) would otherwise read as edited before it existed.
        data["dateModified"] ||= [@modified, data["datePublished"]].compact.max
        # Point at the site-wide Organization node so publisher/author carry its
        # logo and address instead of a bare name.
        %w[publisher author].each do |key|
          data[key] = org_ref if data[key].is_a?(Hash) && data[key]["name"] == "CapHive"
        end
        ld_script(data).chomp
      end
    end

    def org_ref = { "@type" => "Organization", "@id" => ORG_ID, "name" => "CapHive" }

    # Home / Insights / <this page>. Links become their absolute URLs; the
    # trailing unlinked text is this page.
    def breadcrumb_list(doc)
      nav = doc.at_css("nav.crumbs")
      return unless nav

      items = nav.css("a").map { |a| [a.text.strip, absolute(a["href"])] }
      current = nav.children.select(&:text?).map(&:text).join.strip
      items << [current, @url] unless current.empty?
      return if items.size < 2

      {
        "@context" => "https://schema.org", "@type" => "BreadcrumbList",
        "itemListElement" => items.each_with_index.map do |(label, url), i|
          { "@type" => "ListItem", "position" => i + 1, "name" => label, "item" => url }
        end
      }
    end

    # Every <details> inside a .faq block: the <summary> is the question, the
    # rest is the answer, flattened to text (the format schema.org expects).
    def faq_page(doc)
      pairs = doc.css(".faq details").filter_map do |d|
        q = d.at_css("summary")&.text.to_s.gsub(/\s+/, " ").strip
        answer = d.dup.tap { |copy| copy.at_css("summary")&.remove }
        # Innermost blocks only: an <li> wrapping a <p> would otherwise be read twice.
        a = answer.css("p, li").reject { |n| n.at_css("p, li") }
                  .map { |n| n.text.gsub(/\s+/, " ").strip }.reject(&:empty?)
        # Fall back to the whole body for answers that aren't in <p>/<li>.
        a = [answer.text.gsub(/\s+/, " ").strip] if a.empty?
        [q, a.join(" ")] unless q.empty? || a.join.empty?
      end
      return if pairs.empty?

      {
        "@context" => "https://schema.org", "@type" => "FAQPage",
        "mainEntity" => pairs.map do |q, a|
          { "@type" => "Question", "name" => q, "acceptedAnswer" => { "@type" => "Answer", "text" => a } }
        end
      }
    end

    def absolute(href)
      href == "index.html" ? BASE : BASE + href.to_s.delete_prefix("/")
    end

    # "</" is escaped so no string value can close the <script> early.
    def ld_script(data)
      %(<script type="application/ld+json">\n#{JSON.pretty_generate(data).gsub('</', '<\/')}\n</script>\n)
    end
  end

  class Builder
    def initialize(out: OUT, src: SRC)
      @out = out
      @src = src
      @partials = {}
      @assets   = {}
    end

    def build
      layout = ERB.new(File.read(File.join(@src, "_layout.html.erb")), trim_mode: "-")
      layout.filename = "_layout.html.erb"

      pages = Dir[File.join(@src, "pages", "*.html")].sort
      abort "No pages found in #{@src}/pages" if pages.empty?

      # Pages that belong in the sitemap, collected while rendering so the
      # sitemap is derived from exactly the pages that were just written.
      indexable = []
      pages.each do |path|
        name = File.basename(path)
        fm, content = parse(File.read(path), path)
        ctx = Context.new(name: name, front_matter: fm, content: content, builder: self)
        # One date per page, shared by the sitemap's <lastmod> and the
        # article's JSON-LD dateModified so the two can never disagree.
        modified = lastmod(path)
        html = layout.result(ctx.binding_for)
        # Insights posts end with the shared "About CapHive" paragraph
        # (_partials/about_caphive.html). Case studies are articles too but
        # carry their own client framing, so they are left out.
        insights_post = fm["og_type"] == "article" && !name.start_with?("case-")
        html = html.sub("</article>") { "#{partial('about_caphive', ctx)}</article>" } if insights_post
        # Fill in the structured data search engines and AI assistants read
        # (see StructuredData below), then drop maintainer comments so draft
        # notes and TODOs never ship in the public HTML.
        html = StructuredData.new(html, name: name, front_matter: fm, modified: modified).apply
        html = strip_comments(html)
        # A page's own text is not ERB, so its asset links are versioned here, as `asset` versions the layout's
        html = html.gsub(%r{\b(src|href)="(assets/[^"?#]+)"}) { %(#{Regexp.last_match(1)}="#{asset(Regexp.last_match(2))}") }
        File.write(File.join(@out, name), html)
        # A page that sets `robots` (404, thank-you: noindex) must not be
        # advertised to crawlers it asks to stay away.
        indexable << [name, path, fm, modified] unless fm["robots"]
      end
      check_redirects!
      write_sitemap(indexable)
      write_llms_txt(indexable)
      puts "website: built #{pages.size} pages -> #{@out.sub(ROOT + '/', '')}"
      puts "         sitemap.xml: #{indexable.size} URLs; redirects.yml: #{WebsiteRedirects.load.size} old URLs, all targets present"
      puts "         " + @assets.map { |p, v| "#{File.basename(p)}?v=#{v}" }.join("  ") unless @assets.empty?
    end

    # Rendered against the calling page's context, not memoised — the scripts
    # partial carries that page's JSON-LD. Only the parsed template is cached.
    def partial(name, ctx)
      erb   = File.join(@src, "_partials", "#{name}.html.erb")
      plain = File.join(@src, "_partials", name.end_with?(".html") ? name : "#{name}.html")
      if File.exist?(erb)
        template = (@partials[erb] ||= begin
          t = ERB.new(File.read(erb), trim_mode: "-")
          t.filename = erb
          t
        end)
        template.result(ctx.binding_for)
      elsif File.exist?(plain)
        @partials[plain] ||= File.read(plain)
      else
        raise "website: no partial #{name} (looked for #{erb} and #{plain})"
      end
    end

    # /assets/ is served with max-age=86400 by both nginx and the Rails
    # middleware, so every asset URL carries a content hash. Change the file and
    # the URL changes with it; nothing to remember to run.
    def asset(path)
      file = File.join(@out, path)
      raise "website: asset not found: #{file}" unless File.exist?(file)
      "#{path}?v=#{@assets[path] ||= Digest::MD5.file(file).hexdigest[0, 8]}"
    end

    private

    # Every target in website_src/redirects.yml must be a page that exists,
    # or nginx would 301 an old link straight into a 404 — worse than the
    # plain 404 it replaced, because the redirect gets cached. Checked
    # against the output folder, after the pages have been written.
    def check_redirects!
      missing = WebsiteRedirects.load.reject { |_from, to| File.exist?(File.join(@out, to)) }
      return if missing.empty?

      lines = missing.map { |from, to| "  #{from} -> #{to}" }.join("\n")
      abort "website: redirects.yml points at pages that do not exist:\n#{lines}"
    end

    # Generated rather than hand-kept: the hand-written file drifted (two live
    # pages missing, most entries undated). <lastmod> is what tells Google and
    # Bing a page changed and is worth re-crawling; <priority>/<changefreq>
    # are left out because Google ignores both.
    def write_sitemap(indexable)
      urls = indexable.map do |name, _path, _fm, modified|
        loc = BASE + (name == "index.html" ? "" : name)
        "  <url><loc>#{loc}</loc><lastmod>#{modified}</lastmod></url>"
      end
      File.write(File.join(@out, "sitemap.xml"), <<~XML)
        <?xml version="1.0" encoding="UTF-8"?>
        <!--
          GENERATED by `rake website:build` from website_src/pages — do not edit;
          the next build overwrites it. Every page is listed except those whose
          front matter sets `robots` (noindex). URLs must be absolute (sitemap
          protocol); the host comes from WebsiteBuild::BASE.
        -->
        <urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
        #{urls.join("\n")}
        </urlset>
      XML
    end

    # llms.txt (https://llmstxt.org): a plain-markdown map of the site for AI
    # assistants — who CapHive is, then every indexable page with its one-line
    # description, grouped. Generated from the same page list as the sitemap so
    # it can't go stale. The intro is hand-written in website_src/_llms_intro.md
    # because it states facts about the company, which must be confirmed, not
    # derived. No major assistant has said it reads this file; it is cheap
    # insurance, not a ranking lever.
    def write_llms_txt(indexable)
      intro = File.read(File.join(@src, "_llms_intro.md")).strip
      # Bucket each page: long-form articles split into case studies and
      # insights; everything else is a product/company page.
      groups = { "Product and company pages" => [], "Insights" => [], "Case studies" => [] }
      indexable.each do |name, _path, fm, _modified|
        next if name == "index.html"

        bucket = if fm["og_type"] != "article" then "Product and company pages"
                 elsif name.start_with?("case-") then "Case studies"
                 else "Insights"
                 end
        # Titles carry the " | CapHive" suffix for the browser tab; the link
        # text doesn't need it. Descriptions are folded YAML, so squash spaces.
        title = fm["title"].sub(/\s*\|\s*CapHive\z/, "").gsub("&amp;", "&")
        desc  = fm["description"].to_s.gsub(/\s+/, " ").gsub("&amp;", "&").strip
        groups[bucket] << "- [#{title}](#{BASE}#{name}): #{desc}"
      end
      sections = groups.map { |head, lines| "## #{head}\n\n#{lines.join("\n")}" }
      File.write(File.join(@out, "llms.txt"), "#{intro}\n\n#{sections.join("\n\n")}\n")
    end

    # Remove <!-- ... --> maintainer comments from rendered HTML. Script and
    # style blocks are passed through untouched — a "<!--" inside them is code,
    # not a comment. The source files keep every note; only the output drops them.
    def strip_comments(html)
      html.split(%r{(<script\b.*?</script>|<style\b.*?</style>)}m).map do |chunk|
        chunk.start_with?("<script", "<style") ? chunk : chunk.gsub(/[ \t]*<!--.*?-->[ \t]*\n?/m, "")
      end.join
    end

    # Date of the last commit that touched the page source. A page with
    # uncommitted edits (or never committed) uses the file's mtime instead,
    # so a change is dated when it is made rather than when it is committed.
    def lastmod(path)
      dirty = IO.popen(["git", "-C", ROOT, "status", "--porcelain", "--", path], &:read)
      committed = IO.popen(["git", "-C", ROOT, "log", "-1", "--format=%cs", "--", path], &:read).strip
      return committed if dirty.empty? && !committed.empty?

      File.mtime(path).strftime("%Y-%m-%d")
    rescue Errno::ENOENT
      # No git on this machine: the file date is the best we have.
      File.mtime(path).strftime("%Y-%m-%d")
    end

    # "---\n<yaml>\n---\n<body>". The capture keeps its own trailing newline —
    # taking it would silently chomp the last line of a YAML block scalar, which
    # is how the JSON-LD blocks lost the newline before </body>.
    def parse(raw, path)
      m = raw.match(/\A---\n(.*?\n)---\n/m)
      raise "website: #{path} has no YAML front matter" unless m
      [YAML.safe_load(m[1]), m.post_match]
    end
  end
end

namespace :website do
  desc "Render website_src/ into public/website/ (the deployed static site)"
  task :build do
    WebsiteBuild::Builder.new.build
  end
end
