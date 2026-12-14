// Stamped copy (design card ⑤): builds the file a reader gets from the viewer's Download - a copy of
// the loaded PDF WITHOUT annotations (review comments never leave the viewer) with the reader's
// watermark stamped into every page's content. Runs in the browser with PDFNet, so it works the same
// for PDFs and for Office files the viewer converted; the stored file is never changed.
// Worked examples H3, H4, H5, E7, E11, E34, X1 - openspec/changes/pdf-viewer-enhancements/business-rules.md

// Grey at the same strength as the on-screen watermark (pdf_controller#applyWatermark)
const STAMP_GREY = 0.5;
const DIAGONAL_OPACITY = 0.3;
const HEADER_OPACITY = 0.4;

// Returns a Blob of the stamped PDF. Throws on ANY failure - the caller must then refuse the
// download (X1): an unstamped copy is never handed out.
export async function stampedCopy({ documentViewer, PDFNet, text, licenseKey }) {
  // The loaded document's bytes, with every annotation (highlights, notes) left out (E34)
  const data = await documentViewer.getDocument().getFileData({ includeAnnotations: false });

  let result = null;
  await PDFNet.runWithCleanup(async () => {
    const pdfDoc = await PDFNet.PDFDoc.createFromBuffer(data);
    pdfDoc.initSecurityHandler();

    // Every page of the copy
    const pageCount = await pdfDoc.getPageCount();
    const pages = await PDFNet.PageSet.createRange(1, pageCount);
    const grey = await PDFNet.ColorPt.init(STAMP_GREY, STAMP_GREY, STAMP_GREY, 0);

    // 1. Diagonal text across the middle of each page, as the viewer draws it on screen
    const diagonal = await PDFNet.Stamper.create(PDFNet.Stamper.SizeType.e_relative_scale, 0.6, 0.6);
    await diagonal.setAlignment(PDFNet.Stamper.HorizontalAlignment.e_horizontal_center,
                                PDFNet.Stamper.VerticalAlignment.e_vertical_center);
    await diagonal.setRotation(45);
    await diagonal.setFontColor(grey);
    await diagonal.setOpacity(DIAGONAL_OPACITY);
    // Page content, not an annotation: an annotation can be deleted in any PDF editor with one click
    await diagonal.setAsAnnotation(false);
    await diagonal.setAsBackground(false);
    await diagonal.stampText(pdfDoc, text, pages);

    // 2. Small line at the top centre of each page (the on-screen header watermark)
    const header = await PDFNet.Stamper.create(PDFNet.Stamper.SizeType.e_font_size, 6, 6);
    await header.setAlignment(PDFNet.Stamper.HorizontalAlignment.e_horizontal_center,
                              PDFNet.Stamper.VerticalAlignment.e_vertical_top);
    await header.setPosition(0, 8);
    await header.setFontColor(grey);
    await header.setOpacity(HEADER_OPACITY);
    await header.setAsAnnotation(false);
    await header.stampText(pdfDoc, text, pages);

    // Save to memory - nothing is written back to the viewer's own document
    const bytes = await pdfDoc.saveMemoryBuffer(PDFNet.SDFDoc.SaveOptions.e_linearized);
    result = new Blob([bytes], { type: "application/pdf" });
  }, licenseKey);

  if (!result) throw new Error("Stamping produced no file");
  return result;
}

// Saves a Blob as a file download with the given name
export function saveBlob(blob, filename) {
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = filename;
  document.body.appendChild(link);
  link.click();
  link.remove();
  // Give the browser time to start the download before the URL is released
  setTimeout(() => URL.revokeObjectURL(url), 10000);
}
