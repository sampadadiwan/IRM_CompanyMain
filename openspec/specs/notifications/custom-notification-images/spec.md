# notifications/custom-notification-images Specification

## Purpose

Defines how images pasted into a custom notification body can be sized and aligned in the editor,
and how they are rendered in the email recipients receive.

## Requirements

### Requirement: Pasted images are sent without a file name caption
An image in a custom notification body SHALL be sent without Trix's default file name and size
caption, including in bodies saved before this change. A caption the user typed SHALL be sent
under the image. File (non-image) attachments SHALL keep their name.

#### Scenario: Default caption dropped
- **WHEN** an approval's custom notification body contains pasted images and the approval is approved
- **THEN** the investor's email contains the images without their file names or sizes

### Requirement: Images are sent as aligned, sized blocks
Each image in a sent custom notification SHALL be rendered as a block element on its own line,
not a `<figure>`. The block SHALL be aligned left, center or right as set in the editor, through
both the `align` attribute and `text-align`. The image SHALL carry the width and height set in the
editor, have no border, and shrink to fit narrow screens. The custom notification show page SHALL
render the body the same way.

#### Scenario: Centred image
- **WHEN** a custom notification body has an image aligned "center" and the approval is approved
- **THEN** the investor's email shows the image in a centred block at the size set in the editor

### Requirement: Images can be resized and aligned in the editor
Selecting an image in the custom notification body editor SHALL show a resize handle on its
bottom-right corner and Left, Centre and Right buttons. Dragging the handle SHALL resize the image
with its aspect ratio kept, to a width between 50px and 580px. The size and alignment SHALL be
saved with the body and shown again when it is reopened.

#### Scenario: Resize and centre
- **WHEN** a user selects a pasted image, drags its handle to make it 300px wide and chooses "Centre"
- **THEN** the body to be saved has the image 300px wide, with its proportions kept, aligned "center"
- **AND** the editor shows the image centred

#### Scenario: Width capped at the email width
- **WHEN** a user drags an image's handle to make it 900px wide
- **THEN** the body to be saved has the image 580px wide
