# QA Checklist: Images in Custom Notification Emails

## Editor
- [ ] Pasting or uploading an image into a custom notification body shows no file name/size caption.
- [ ] Selecting the image shows a corner handle and Left / Centre / Right buttons.
- [ ] Dragging the handle resizes live with proportions kept; it stops at 580px and 50px.
- [ ] Alignment shows in the editor and both size and alignment survive save and reopen.
- [ ] A typed caption is kept.
- [ ] Non-image file attachments still show their name.

## Email (test in Gmail, Outlook desktop, Outlook web, Yahoo, iOS Mail)
- [ ] Images arrive with no file name/size underneath, including in a notification saved before this release.
- [ ] Text after an image starts on a new line (Yahoo especially).
- [ ] Left / Centre / Right alignment is honoured.
- [ ] Size matches the editor; on a phone the image shrinks to fit.
- [ ] A typed caption appears under the image.
- [ ] ERB-enabled bodies and placeholder bodies both render images this way.

## Show page
- [ ] The custom notification show page renders images as they will be emailed.
