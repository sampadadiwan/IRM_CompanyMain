## 1. Sending

- [x] 1.1 `CustomNotification#body_html` / `email_image` / `image_alignment`: each image figure becomes an aligned `<div>` with a sized, borderless, responsive `<img>`; only an edited caption is kept.
- [x] 1.2 Use `body_html` in `render_erb_body`, the placeholder path and `custom_notifications/show.html.erb`.
- [x] 1.3 Fix Yahoo rendering by emitting a block `<div>` instead of a `<figure>`.

## 2. Editor

- [x] 2.1 Turn off Trix's default name/size caption for image attachments in `application.js`.
- [x] 2.2 `notification_image_controller.js`: Left / Centre / Right buttons saved as the attachment's `align`; editor alignment via a keyed `<style>`.
- [x] 2.3 Drag-to-resize handle on the image's corner, aspect kept, clamped to 50–580px.
- [x] 2.4 Wire the controller on the body editor in `custom_notifications/_form.html.erb`.

## 3. Cucumber coverage

- [x] 3.1 Emails omit default image captions.
- [x] 3.2 Emails carry the editor's alignment and size.
- [x] 3.3 Editor resize (real drag) and align.
- [x] 3.4 Width capped at 580px.

## 4. Post-deploy steps

- [x] 4.1 Write `post_deploy_steps/custom-notification-images.md` from design.md › Post-deploy steps; run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
