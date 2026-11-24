# Design: Images in Custom Notification Emails

## Context

Custom notification bodies are Trix rich text. They are rendered into emails by
`CustomNotification#render_erb_body` (ERB bodies) or by placeholder substitution, and both use the
stored HTML as-is. Trix stores an image as
`<figure class="attachment attachment--preview" data-trix-attachment="{json}"><img ...><figcaption ...></figure>`.

## Decisions

1. **Rewrite at send time, not at save time.** `body_html` transforms the stored HTML on every
   render. Bodies saved before the change are fixed without a migration, and the editor keeps the
   Trix markup it needs to round-trip.
2. **A `<div>`, not a styled `<figure>`.** Mail clients style `<figure>` inconsistently (Yahoo
   inline). A `<div>` is a block element everywhere. Alignment is set by both the `align` attribute
   (Outlook's Word renderer honours it more reliably) and `text-align`.
3. **Explicit `width`/`height` attributes.** Outlook ignores CSS sizes. `max-width: 100%;
   height: auto` lets other clients shrink the image on mobile.
4. **Caption only when edited.** Trix marks a user-typed caption `attachment__caption--edited`.
   Every other caption is the default name and size and is dropped. New pastes get no default caption
   from `application.js`, so the editor matches the email.
5. **Alignment lives in the attachment JSON.** Trix saves arbitrary attachment attributes in
   `data-trix-attachment`, and the controller sets `align` there. Trix draws nothing for `align` and
   doesn't refresh the figure, so the controller keeps a `<style>` with one rule per aligned
   figure, keyed by `data-trix-id`. Changing the figures directly would look like typing to Trix's
   mutation observer.
6. **Drag handle inside the attachment toolbar.** Trix marks that toolbar `data-trix-mutable` and
   removes it on deselect, so the handle goes with it. The image follows the pointer live, and the
   size is set on the attachment on pointer-up. Width is clamped to 50–580px, the email layout's
   content width (Outlook ignores `max-width`).
7. **Allow-list alignments.** Only `left`, `center` and `right` from the JSON are used. Bad JSON
   yields no alignment. The `src` is HTML-escaped and sizes are cast to integers.

## Post-deploy steps

- `staging_in` · `qa-checklist`: run `qa-checklist.md` on staging and record the sign-off.
- No migrations, flags or rake tasks.

## Risks

- Regex-matching figures: `IMAGE_FIGURE_REGEXP` matches only `attachment--preview` figures up to
  the first `</figure>`, and Trix doesn't nest figures. Each match is parsed with Nokogiri, and
  a figure with no `<img>` is left unchanged.
- The show page now renders `body_html.html_safe` instead of `safe_rich_text`. The body is the
  client's own rich-text HTML, the same trust level as the email path.
