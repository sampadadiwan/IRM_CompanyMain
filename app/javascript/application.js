// No bundler needed: HTTP/2 multiplexing means many small files carry no material performance penalty vs one large bundle. Caching is also better — only changed files invalidate their cache entry. See: https://github.com/rails/importmap-rails
// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
// Before Turbo: its popstate listener must be added ahead of Turbo's, or a Back between two tabs of a
// page refetches the whole page (see the LOAD ORDER note in custom/tab_history.js)
// Before Turbo too: leave_guard must see a form's submit event before Turbo cancels it to submit by fetch
import "custom/leave_guard"
import "custom/tab_history"
import "@hotwired/turbo-rails"
// Revisiting a cached page: the preview hands its loaded frames to the fresh page (no loaders, no tile)
import "custom/preview_handoff"
// Bodies Turbo renders start in the theme's finished state: no white preloader, the sidebar already full / mini
import "custom/turbo_theme_body"
import "@rails/actiontext"
import "@rails/activestorage"
import "trix"
import "controllers";

import "channels"
import "chartkick"
import '@client-side-validations/client-side-validations/src'
import "@nathanvda/cocoon"
import "turbo_progress_bar"
import "custom/submit_feedback"
import * as bootstrap from "bootstrap"

// Custom Handlers (Modularized)
import "custom/charts_handler"
import "custom/select2_handler"
import "custom/turbo_handler"
import "custom/turbo_frame_error_handler"
import "custom/turbo_stream_actions"
import "custom/tooltip_cleanup"
// A popup left open when the page was cached comes back closed (not stuck) on Back / Forward
import "custom/modal_restore_cleanup"

window.bootstrap = bootstrap

// Turbo's loading tile (custom/content_loading.scss) shows once a visit or form submission has taken this
// long; Turbo's default 500 ms left a slow click looking like nothing had happened. Not while a cached
// preview is on screen (custom/preview_handoff.js)
window.Turbo.config.drive.progressBarDelay = 200

// Pasted/uploaded images get no file name + size caption. Trix writes the caption into the saved HTML,
// and rich-text bodies stored as raw HTML (e.g. custom notification emails) send it to recipients
// under the image. File (non-image) attachments keep theirs: the name is all they show.
if (window.Trix) {
  Trix.config.attachments.preview.caption = { name: false, size: false }
}

// LocaleDateFormBuilder is the app's default form builder; register it as an alias so
// ClientSideValidations resolves the correct add/remove error handlers (it keys on the
// Ruby form builder class name stored in the form's data-client-side-validations attribute).
if (window.ClientSideValidations?.formBuilders) {
  ClientSideValidations.formBuilders["LocaleDateFormBuilder"] =
    ClientSideValidations.formBuilders["ActionView::Helpers::FormBuilder"]
}

/**
 * Global initialization for third-party scripts and UI components.
 */
document.addEventListener("turbo:load", () => {
  // Initialize ActionText attachments (ensure images are rendered)
  document.querySelectorAll("action-text-attachment").forEach(el => {
    if (!el.querySelector("img") && el.hasAttribute("url")) {
      const img = document.createElement("img")
      img.src = el.getAttribute("url")
      img.width = el.getAttribute("width")
      img.height = el.getAttribute("height")
      el.querySelector("figure")?.prepend(img)
    }
  })

  // Google Analytics in the authenticated app was removed deliberately: it tracked
  // signed-in fund staff and LP sessions, which the public cookie policy says the
  // signed-in application does not do. Don't reintroduce it without a privacy
  // review and a matching change to website_src/pages/cookies.html.

  // Initialize SimpleBar for custom scrollbars
  $(".data-simplebar").each(function() {
    new SimpleBar(this);
  });

  "use strict";
});
