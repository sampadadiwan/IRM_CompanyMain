import { Controller } from "@hotwired/stimulus"
import { formatLocaleDateTime } from "custom/locale_date_format"
import { stampedCopy, saveBlob } from "custom/pdf_viewer/stamped_copy"
import { startReadingTimer } from "custom/pdf_viewer/reading_timer"
import { addReviewTools, disableAnnotationCreation, startReviewComments } from "custom/pdf_viewer/review_comments"

// WebViewer licence - used for the viewer and for PDFNet (which the in-browser Office -> PDF
// conversion relies on); kept in one place so a renewal is a one-line change
const LICENSE_KEY = 'CapHive Private Limited (altconnects.com):OEM:CapHive::B+:AMS(20230928):70A55F8D0437F80AF360B13AC982537860613F8D8776BD3B95853BA45A955E6D54F2B6F5C7';

// Phones get a whole page at a time; wider screens get the left navigation panel
const PHONE_MAX_WIDTH = 576;
const DESKTOP_MIN_WIDTH = 992;

// A document this long (or with bookmarks) opens with the left navigation panel showing
const NAV_PANEL_MIN_PAGES = 5;

export default class extends Controller {

    // Set by documents/_pdf.html.erb (DocumentViewerHelper#pdf_viewer_values) - who is reading decides
    // the comment tools, and where reading time is sent (design card ①)
    static values = {
        fundSide: Boolean,        // DocumentPolicy#fund_side? - comments on, no reading notice
        commentsUrl: String,      // fund-side only
        authorKey: String,        // "u<user id>" - the comment author
        authorName: String,
        readingUrl: String,
        readingDocumentId: String, // signed-in readers
        readingToken: String,      // emailed-link readers (12-hour signed token)
        firmName: String,          // for the download error message
        downloadError: String
    }

    viewer_instance;

    connect() {

        Core.setWorkerPath('/lib/core');

        let viewer_link = $("#viewer_link").val();
        let viewer_watermark = $("#viewer_watermark").val();
        let viewer_content_type = $("#viewer_content_type").val();
        let viewer_filename = $("#viewer_filename").val();

        // Hide the direct download link
        // $(".document_download_icon").hide();
        $("#viewer").hide();

        console.log(`pdf_controller connected: ${viewer_link}`);

        if (viewer_content_type == "application/pdf") {
            this.viewPDF(viewer_link, viewer_watermark, viewer_filename);
        } else {
            this.officeToPDF(viewer_link, viewer_watermark, viewer_filename);
        }

        this.init();

    }

    // Turbo navigation away fires no pagehide: send the pending reading time and stop the timers
    disconnect() {
        if (this.stopReadingTimer) this.stopReadingTimer();
    }

    viewPDF(viewer_link, viewer_watermark, viewer_filename) {
        WebViewer({
            fullAPI: true,
            licenseKey: LICENSE_KEY,
            path: '/lib',
        }, document.getElementById('viewer'))
            .then(async (instance) => {
                this.viewer_instance = instance;
                const { PDFNet, documentViewer } = instance.Core;
                await PDFNet.initialize();
                // const docViewer = instance.Core.documentViewer;
                // const annotManager = instance.Core.annotationManager;


                instance.UI.disableElements(['toolbarGroup-Shapes']);
                instance.UI.disableElements(['toolbarGroup-View']);
                instance.UI.disableElements(['toolbarGroup-Edit']);
                instance.UI.disableElements(['toolbarGroup-Annotate']);
                instance.UI.disableElements(['toolbarGroup-Forms']);
                instance.UI.disableElements(['toolbarGroup-FillAndSign']);




                // WebViewer's own Download and Print never appear: its download is unstamped and its print
                // dialog has a watermark editor that replaces ours. Our stamped versions take their place
                // in the gear menu when the document allows them (D4, E9)
                instance.UI.disableElements(['downloadButton', 'printButton', 'printModal']);
                this.addStampedMenuItems(instance, viewer_filename);


                // Review comments are for the owning firm's staff only (D1). Everyone else gets no
                // annotation tools and no Comments button - an empty panel is not offered (E31-E33)
                if (this.fundSideValue && this.commentsUrlValue) {
                    addReviewTools(instance);
                } else {
                    instance.UI.disableElements(['toggleNotesButton', 'notesPanel']);
                    disableAnnotationCreation(instance);
                }

                // The left panel is read-only navigation, however it is opened: no "+ Add item" /
                // rename / delete in the outline (fullAPI turns outline editing on), and no
                // signatures tab - nothing in this viewer creates signatures
                instance.UI.disableFeatures([instance.UI.Feature.OutlineEditing]);
                instance.UI.disableElements(['signaturePanelButton']);

                // Layout, the navigation panel and "resume reading" all need the loaded document
                // (page count, bookmarks), so hook them up before loading starts
                documentViewer.addEventListener('documentLoaded', () => {
                    this.arrangeForScreen(instance);
                    this.offerResume(instance);
                    this.startReading(instance);
                    this.loadReviewComments(instance);
                });

                // Read last visit's page now - loading reports page 1, which would overwrite it
                this.savedPage = this.readLastPage();

                // Remember the page the reader is on, for "Resume at page N" next time
                documentViewer.addEventListener('pageNumberUpdated', (pageNumber) => this.storeLastPage(pageNumber));

                instance.UI.loadDocument(viewer_link, {
                    filename: viewer_filename || 'myfile.pdf'
                });

                // Default fit; phones switch to whole-page fit once the document has loaded
                instance.UI.setFitMode(instance.UI.FitMode.FitWidth);

                $("#viewer_label").hide();
                $("#viewer").show();

                

                console.log(`In full screen ${instance.UI.isFullscreen()}`);


                instance.UI.disableElements(['ribbons']);
                instance.UI.disableElements(['toolsHeader']);
                instance.UI.disableElements(['toolbarGroup-Insert']);

                // Full screen sits on the top toolbar instead of inside the gear menu
                this.addHeaderFullscreenButton(instance);

                $(".document_download_icon").hide();

                // The page header's Download button (documents/show) gives the same stamped copy as the
                // gear menu's Download item, which users could not find
                if ($("#download_document").val() === "true") {
                    this.enableHeaderDownload(() => this.downloadStamped(instance, viewer_filename));
                }

                // The reader's name, email and the time the page opened (H1, H2)
                this.applyWatermark(instance, this.watermarkText());
            });
    }

    // "Priya Shah · priya@sunrise.in · 30/11/2026 16:10": the server gives the identity, the time is
    // now, in the app's date format (D2). Called again at download and print time (E7).
    watermarkText() {
        const identity = $("#viewer_watermark").val() || "";
        return `${identity} · ${formatLocaleDateTime(new Date())}`;
    }

    // Draws the watermark on every page on screen - and so on every printed page (H6)
    applyWatermark(instance, viewer_watermark) {
        const { documentViewer } = instance.Core;
        documentViewer.setWatermark({
            // Diagonal across the middle of each page
            diagonal: {
                fontSize: 20,
                fontFamily: 'sans-serif',
                color: 'grey',
                opacity: 30, // from 0 to 100
                text: viewer_watermark
            },
            // Small line at the top of each page
            header: {
                fontSize: 4,
                fontFamily: 'sans-serif',
                color: 'grey',
                opacity: 40,
                center: viewer_watermark,
                right: ''
            }
        });
        // Redraw pages already on screen with the new text (nothing to redraw before the first load)
        if (documentViewer.getDocument()) {
            documentViewer.refreshAll();
            documentViewer.updateView();
        }
    }

    // Our Download and Print in the gear menu (in place of WebViewer's), and Ctrl/Cmd+P inside the
    // viewer going to our print - or doing nothing when the document does not allow printing (E3, E4)
    addStampedMenuItems(instance, viewer_filename) {
        const items = [];
        if ($("#download_document").val() === "true") {
            items.push({ type: 'actionButton', className: 'row', img: 'icon-header-download', label: 'action.download',
                         dataElement: 'stampedDownloadButton', onClick: () => this.downloadStamped(instance, viewer_filename) });
        }
        const canPrint = $("#printing_document").val() === "true";
        if (canPrint) {
            items.push({ type: 'actionButton', className: 'row', img: 'icon-header-print-line', label: 'action.print',
                         dataElement: 'stampedPrintButton', onClick: () => this.printStamped(instance) });
        }
        if (items.length) instance.UI.settingsMenuOverlay.add(items);

        instance.UI.hotkeys.off('ctrl+p, command+p');
        if (canPrint) {
            instance.UI.hotkeys.on('ctrl+p, command+p', (event) => {
                event.preventDefault();
                this.printStamped(instance);
            });
        }
    }

    // Download (page header and gear menu): a copy without comments, the watermark stamped on every
    // page with the download time. Any failure refuses the download - never an unstamped copy (D5, X1)
    async downloadStamped(instance, viewer_filename) {
        // A second click while stamping is ignored (E10)
        if (this.stamping) return;
        this.stamping = true;
        this.setDownloadBusy(true);
        $("#viewer_download_error").addClass("d-none");

        try {
            const blob = await stampedCopy({
                documentViewer: instance.Core.documentViewer,
                PDFNet: instance.Core.PDFNet,
                text: this.watermarkText(),
                licenseKey: LICENSE_KEY
            });
            saveBlob(blob, this.pdfFilename(viewer_filename));
        } catch (error) {
            console.error("Stamped download failed", error);
            $("#viewer_download_error").removeClass("d-none");
        } finally {
            this.stamping = false;
            this.setDownloadBusy(false);
        }
    }

    // Print: refresh the watermark to the print time, then print without annotations or comments (H6, E34)
    printStamped(instance) {
        this.applyWatermark(instance, this.watermarkText());
        instance.UI.printInBackground({ includeAnnotations: false, includeComments: false });
    }

    // The downloaded copy is always a PDF: "LPA.pdf" stays, "Side Letter.docx" becomes "Side Letter.pdf"
    pdfFilename(viewer_filename) {
        const base = (viewer_filename || "document").replace(/\.[^.]+$/, "");
        return `${base}.pdf`;
    }

    // Spinner on the page header's Download while a copy is being stamped
    setDownloadBusy(busy) {
        const btn = $("#document_download_btn");
        if (!btn.length || btn.is("a")) return;
        btn.prop("disabled", busy);
        btn.find(".ti-download").toggleClass("d-none", busy);
        btn.find(".spinner-border").remove();
        if (busy) btn.prepend('<span class="spinner-border spinner-border-sm me-1" role="status" aria-hidden="true"></span>');
    }

    // Reading time for every reader (design card ⑥) - signed-in readers by document id, link readers
    // by their reading token
    startReading(instance) {
        if (this.stopReadingTimer) this.stopReadingTimer();
        this.stopReadingTimer = startReadingTimer({
            documentViewer: instance.Core.documentViewer,
            url: this.readingUrlValue,
            documentId: this.readingDocumentIdValue,
            token: this.readingTokenValue
        });
    }

    // Saved comments for fund-side readers (design card ③); a load failure leaves the viewer usable
    loadReviewComments(instance) {
        if (!this.fundSideValue || !this.commentsUrlValue) return;
        startReviewComments({
            instance,
            url: this.commentsUrlValue,
            authorKey: this.authorKeyValue,
            authorName: this.authorNameValue
        }).catch((error) => {
            console.error(error);
            instance.UI.displayErrorMessage("Comments could not be loaded. Reload the document to try again.");
        });
    }

    // Puts a Full screen toggle on the viewer's top toolbar, just left of the gear (menu) button,
    // and drops the same item from the gear menu so it appears in one place only.
    // Uses the public WebViewer header API - the vendored /lib files are not modified.
    addHeaderFullscreenButton(instance) {
        const dataElement = 'headerFullscreenButton';

        // Icon + tooltip for the current state; the icon/i18n keys are WebViewer's own,
        // the same ones its gear-menu item uses
        const buttonState = () => instance.UI.isFullscreen()
            ? { img: 'icon-header-full-screen-exit', title: 'action.exitFullscreen' }
            : { img: 'icon-header-full-screen', title: 'action.enterFullscreen' };

        // Insert the button before the gear menu in the default (top) header
        instance.UI.setHeaderItems((header) => {
            header.get('menuButton').insertBefore({
                type: 'actionButton',
                dataElement,
                ...buttonState(),
                onClick: () => instance.UI.toggleFullScreen()
            });
        });

        // Hide the gear menu's own Full screen item - the toolbar button replaces it
        instance.UI.disableElements(['fullscreenButton']);

        // Swap enter/exit icon whenever full screen changes (button, Esc key, or browser)
        instance.UI.addEventListener(instance.UI.Events.FULLSCREEN_MODE_TOGGLED, () => {
            instance.UI.setHeaderItems((header) => {
                const items = header.getItems().map((item) =>
                    item.dataElement === dataElement ? { ...item, ...buttonState() } : item
                );
                header.update(items);
            });
        });
    }

    // Fits the viewer to the screen it is on, once the document has loaded:
    // - phones: a whole page at a time (fit-to-width at ~180% needs sideways scrolling there)
    // - desktops: open the left panel on the document's own outline (bookmarks) if it has one,
    //   otherwise on page thumbnails - but only for documents long enough to need navigating
    async arrangeForScreen(instance) {
        const { documentViewer } = instance.Core;
        const width = window.innerWidth;

        // Phone: one page per screen, scaled so the whole page is visible
        if (width < PHONE_MAX_WIDTH) {
            instance.UI.setLayoutMode(instance.UI.LayoutMode.Single);
            instance.UI.setFitMode(instance.UI.FitMode.FitPage);
            return;
        }

        // Tablets keep the plain view - the panel would squeeze the page too much
        if (width < DESKTOP_MIN_WIDTH) return;

        // Bookmarks are the author's table of contents (e.g. "Fees and Expenses" in an LPA)
        const bookmarks = await documentViewer.getDocument().getBookmarks().catch(() => []);
        const pageCount = documentViewer.getPageCount();

        // A short document (a one-page invoice) needs no navigation panel
        if (bookmarks.length === 0 && pageCount < NAV_PANEL_MIN_PAGES) return;

        // Outline when the PDF has one, otherwise thumbnails
        instance.UI.setActiveLeftPanel(bookmarks.length > 0 ? 'outlinesPanel' : 'thumbnailsPanel');
        instance.UI.openElements(['leftPanel']);
    }

    // localStorage key for this reader + this document, from the partial's hidden input.
    // Blank (no key) when the page did not render one - resume is then simply off.
    resumeKey() {
        const key = $("#viewer_resume_key").val();
        return key ? `pdf-viewer:last-page:${key}` : null;
    }

    // The page saved on the reader's last visit (null if none, or storage is blocked)
    readLastPage() {
        const key = this.resumeKey();
        if (!key) return null;
        try { return parseInt(localStorage.getItem(key), 10) || null; } catch (e) { return null; }
    }

    // Saves the current page; storage can be blocked (private mode), which just turns resume off
    storeLastPage(pageNumber) {
        const key = this.resumeKey();
        if (!key) return;
        try { localStorage.setItem(key, String(pageNumber)); } catch (e) { /* storage unavailable */ }
    }

    // If the reader stopped part-way through this document last time, shows the
    // "You were on page N" bar above the viewer with Resume / Dismiss buttons.
    // It never jumps on its own - the reader chooses.
    offerResume(instance) {
        // Read before loading started (see viewPDF)
        const lastPage = this.savedPage;

        // Nothing worth offering: never read, stopped on page 1, or the file now has fewer pages
        const pageCount = instance.Core.documentViewer.getPageCount();
        if (!lastPage || lastPage <= 1 || lastPage > pageCount) return;

        // Fill in and show the bar rendered by _pdf.html.erb
        const bar = $("#viewer_resume_bar");
        bar.find("[data-resume-page]").text(lastPage);
        bar.find("[data-resume-total]").text(pageCount);
        bar.removeClass("d-none");

        // Resume: jump to the saved page and remove the bar
        bar.find("[data-resume-go]").off("click").on("click", () => {
            instance.Core.documentViewer.setCurrentPage(lastPage, true);
            bar.addClass("d-none");
        });

        // Dismiss: keep reading from page 1
        bar.find("[data-resume-dismiss]").off("click").on("click", () => bar.addClass("d-none"));
    }

    // Turns the header's disabled "Download" button (spinner) into a live one running `onClick`.
    // A no-op on pages without the button (the viewer is also used outside documents/show).
    enableHeaderDownload(onClick) {
        const btn = $("#document_download_btn");
        if (!btn.length || btn.is("a")) return;
        btn.find(".spinner-border").remove();
        btn.find(".ti-download").removeClass("d-none");
        btn.prop("disabled", false).off("click.pdfDownload").on("click.pdfDownload", onClick);
    }

    // Registers the licence with PDFNet. Office -> PDF conversion (convertOfficeToPDF) passes no key
    // of its own, so this must stay
    init() {
        PDFNet.runWithCleanup(this.initCompleted, LICENSE_KEY);
    }

    initCompleted() {
        console.log("initCompleted");
    }

    officeToPDF(viewer_link, viewer_watermark, viewer_filename) {
        this.convertOfficeToPDF(viewer_link, `converted.pdf`, viewer_watermark, viewer_filename);
    }

    convertOfficeToPDF(inputUrl, outputName, viewer_watermark, viewer_filename, l) {

        Core.officeToPDFBuffer(inputUrl, { l }).then(buffer => {
            // The buffer is now a PDF; keep the original name but swap the office
            // extension for .pdf — loadDocument picks its loader from the filename
            // extension, so passing ".docx" here would re-run OOXML conversion on
            // the PDF bytes and fail with "not a valid zip archive"
            let pdf_filename = viewer_filename ? viewer_filename.replace(/\.[^.]+$/, "") + ".pdf" : outputName;
            this.viewPDF(buffer, viewer_watermark, pdf_filename);
        }).catch(err => {
            console.log('An error was encountered! :(', err);
            $(".document_download_icon").show();
            // No viewer to download from: fall back to the stored file, as the list's download icon does
            this.enableHeaderDownload(() => window.open(inputUrl, "_blank"));
            $("#pdf_viewer").remove();
        });
    }

}
