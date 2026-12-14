# Images in Custom Notification Emails

## Why

Images pasted into a custom notification body did not arrive in investors' inboxes the way they
looked in the editor:

- Trix adds a default caption, the file name and size (for example "logo.png 16.46 KB"). The body is
  stored and sent as raw HTML, so recipients saw that caption under every image.
- Trix stores an image as a `<figure>`, which the email layout doesn't style. Each mail client
  falls back to its own rendering. Yahoo shows it inline, with the following text running alongside
  the image's bottom edge.
- Users could not size or align an image, so a large pasted image ran wider than the email.

## What Changes

- **No default caption on pasted images.** `Trix.config.attachments.preview.caption` is set to
  show neither name nor size. File (non-image) attachments keep their name. A caption the user
  types is kept.
- **Images are sent as email-safe markup.** `CustomNotification#body_html` replaces each image
  `<figure>` with a plain `<div>` that carries `align=` and `text-align`. The `<img>` inside keeps
  its `width`/`height`, has no border, and shrinks to fit narrow screens (`max-width: 100%`). The
  ERB and placeholder render paths, and the custom notification show page, all use `body_html`.
- **Resize and align in the editor.** Selecting a pasted image shows a drag handle on its
  bottom-right corner and Left / Centre / Right buttons in its toolbar
  (`notification_image_controller.js`). The size keeps the aspect ratio, between 50px and 580px
  (the email's content width). Size and alignment are saved in the attachment's JSON, so they
  survive save and reload.

## Capabilities

### New Capabilities
- `notifications/custom-notification-images`: how images in a custom notification body are edited
  and sent.

### Modified Capabilities

(none)

## Impact

- **JS:** `app/javascript/application.js` (caption config); new
  `app/javascript/controllers/notification_image_controller.js`.
- **Model:** `app/packs/core/notifications/models/custom_notification.rb` (`body_html`,
  `email_image`, `image_alignment`; render paths use `body_html`).
- **Views:** `custom_notifications/_form.html.erb` (controller wiring on the body editor),
  `custom_notifications/show.html.erb` (renders `body_html`).
- **Tests:** Cucumber `features/core/custom_notifications.feature` (4 new scenarios), steps in
  `features/step_definitions/approval.rb`.
- **No migration.** Bodies saved before this change still carry Trix's default caption in their
  HTML. `email_image` drops it when sending, because only an `--edited` caption is kept.
