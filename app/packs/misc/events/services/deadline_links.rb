# DeadlineLinksHelper outside a view (AI tools, services): route helpers need a class that
# includes them, not a plain object extended at runtime.
class DeadlineLinks
  include Rails.application.routes.url_helpers
  include DeadlineLinksHelper
end
