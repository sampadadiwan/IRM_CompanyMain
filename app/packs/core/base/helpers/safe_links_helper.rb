# Helpers for values that reach a page from the address bar or from a record a user typed
module SafeLinksHelper
  # The anchor_string of a Pagy nav. Pagy pastes it into each <a> tag as it is, so the frame name, which
  # can come from the address, must be escaped here. An ordinary frame name comes out unchanged.
  # features/security/brakeman_triage_fixes.feature BT1
  def pager_anchor(frame, remote: true)
    anchor = %(data-turbo-frame="#{CGI.escapeHTML(frame.to_s)}")
    remote ? %(#{anchor} data-remote="true") : anchor
  end

  # True for an address that is safe to link: a path, or http(s). A stored "javascript:" address would
  # run in the reader's browser. Spaces and control characters are dropped first, as browsers ignore them.
  # features/security/brakeman_triage_fixes.feature BT2
  def linkable_url?(url)
    address = url.to_s.gsub(/[\u0000-\u0020]/, "")
    # No scheme at all is a path within the site
    return address.present? unless address.match?(/\A[a-z][a-z0-9+.-]*:/i)

    address.match?(/\Ahttps?:/i)
  end
end
