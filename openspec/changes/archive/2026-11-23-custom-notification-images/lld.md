# LLD: Images in Custom Notification Emails

## CustomNotification

- `IMAGE_FIGURE_REGEXP = %r{<figure\b[^>]*\battachment--preview\b[^>]*>(?:(?!</figure>).)*</figure>}m`
- `TRIX_ATTACHMENT_REGEXP = /\bdata-trix-attachment="([^"]*)"/`
- `IMAGE_ALIGNMENTS = %w[left center right]`
- `body_html`: `body.to_s.gsub(IMAGE_FIGURE_REGEXP) { email_image(_1) }`
- `email_image(figure)` returns
  `<div [align="x"] style="margin: 8px 0;[ text-align: x;]"><img src=".." [width=".."] [height=".."] alt="" style="border: 0; max-width: 100%; height: auto;">[<div style="font-size: 13px; color: #555; margin-top: 4px;">caption</div>]</div>`
- `image_alignment(figure)`: parse unescaped `data-trix-attachment` JSON → `align` if allow-listed.
- `render_erb_body` and the placeholder path call `body_html` instead of `body.to_s`.

## notification_image_controller.js

- Actions (from `_form.html.erb`): `trix-attachment-before-toolbar->addButtons`,
  `trix-initialize`, `trix-render` and `trix-attachment-edit` → `showAlignment`.
- `addButtons`: for preview (image) attachments, add the Left/Centre/Right buttons and the
  `.notification-image-resize--se` handle into the toolbar.
- Drag: pointerdown on the handle → live width on the `<img>` (aspect kept, 50–580px) → pointerup
  sets `width`/`height` on the Trix attachment.
- Align click: `attachment.setAttributes({ align })`, then `showAlignment` rebuilds the `<style>`.

## application.js

- `Trix.config.attachments.preview.caption = { name: false, size: false }`

## Tests (features/core/custom_notifications.feature)

1. Pasted images are sent without their file name and size underneath (`@rack_test`).
2. An image aligned in the editor is sent aligned, at the size it was set to (`@rack_test`).
3. A pasted image can be resized and aligned in the body editor (JS; real mouse drag via Playwright).
4. A pasted image can't be dragged wider than the email (JS; 900px → 580px).
