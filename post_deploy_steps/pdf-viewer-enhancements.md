# Post-deploy steps — pdf-viewer-enhancements

Document viewer: review comments, personal watermark stamped into downloads, reading stats. Design:
`openspec/changes/archive/2026-11-30-pdf-viewer-enhancements/design.md` (Post-deploy steps).

## staging_in

### viewer-manual-check — Check the viewer in a real browser
On a 12-page PDF and a Word document with Download and Print on, as a firm employee, an LP and an emailed-link
reader:
- download from the page header and from the gear menu, and confirm the reader's watermark (name · email · time) is on every page of the file;
- print from the gear menu, and confirm the watermark is on the printed pages;
- add a note as one employee and confirm a colleague sees it and gets the bell alert;
- confirm the LP and the link reader see the reading notice and no comment tools;
- confirm the Viewed By tab shows opens, pages read and time.

Done when every item above was seen working. Printing and Word stamping were not covered by the automated tests.

## production

### viewer-licence-check — Stamped download has no PDFTron trial mark
Open any PDF with Download allowed, download it from the page header, and open the file in a desktop PDF reader.
Done when the reader's watermark is on the pages and no "trial" text appears. Asked separately in each region.

### viewer-cs-note — Tell clients about the reading notice
Customer Success tells the region's active client firms that LPs and emailed-link readers now see "Your reading
activity on this document is visible to <firm>.", and that downloads and prints carry the reader's name.
Done when the note is sent to the region's clients.
