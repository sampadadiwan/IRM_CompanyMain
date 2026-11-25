# Slack message text → plain text for CapHive (slack-capture card ⑦, E13, E14): user mentions become
# "@Name", channel mentions "#name", links "label (url)", formatting marks are dropped, entities
# unescaped, and attached files are counted, not saved.
module SlackTextConverter
  module_function

  # names: { "U0RAJ" => "Raj Iyer" } — looked up by the caller
  def call(text, names: {}, files: 0)
    out = text.to_s.dup
    out.gsub!(/<@([UW][A-Z0-9]+)(?:\|[^>]*)?>/) { "@#{names[Regexp.last_match(1)] || Regexp.last_match(1)}" }
    out.gsub!(/<#[CG][A-Z0-9]+\|([^>]*)>/) { "##{Regexp.last_match(1)}" }
    out.gsub!(/<!(here|channel|everyone)(?:\|[^>]*)?>/) { "@#{Regexp.last_match(1)}" }
    out.gsub!(/<(https?:[^|>]+)\|([^>]+)>/) { "#{Regexp.last_match(2)} (#{Regexp.last_match(1)})" }
    out.gsub!(/<(https?:[^>]+)>/) { Regexp.last_match(1) }
    out.gsub!(/(?<![\w*])\*([^*\n]+)\*(?![\w*])/, '\1')
    out.gsub!(/(?<![\w_])_([^_\n]+)_(?![\w_])/, '\1')
    out.gsub!(/(?<![\w~])~([^~\n]+)~(?![\w~])/, '\1')
    out = CGI.unescapeHTML(out).strip
    files.to_i.positive? ? "#{out} (#{files} attachment#{'s' if files > 1} in Slack not saved)" : out
  end

  def mentioned_ids(text) = text.to_s.scan(/<@([UW][A-Z0-9]+)/).flatten.uniq
end
