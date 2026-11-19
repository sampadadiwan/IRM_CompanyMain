// Import and register all your controllers from the importmap under controllers/*

import { application } from "controllers/application"

// Lazy load controllers as they appear in the DOM: a page imports only the controllers its
// data-controller attributes name, and a MutationObserver picks up ones added later (Turbo
// frames/streams, modals, cocoon rows). Eager loading imported all ~200 controllers - and the
// libraries they pull in - on every full page load. The import map pins controllers with
// preload: false (config/importmap.rb) so the browser doesn't fetch them all anyway.
// Consequence for controller code: another controller on the page may not be loaded yet when
// yours connects, so treat getControllerForElementAndIdentifier(...) as possibly null.
import { lazyLoadControllersFrom } from "@hotwired/stimulus-loading"
lazyLoadControllersFrom("controllers", application)

import { isFadeFrame, enterFadeFrames, settleFadeFrames, FADED_IN_ATTR } from "custom/frame_fade_in"

// ── Tab frames fade in (ported from the subtle_ui branch) ─────────────────────
// Fade frames (custom/frame_fade_in.js: `.frame-fade-in`, and every turbo-frame inside a tab pane)
// get pushed into their hidden `--entering` state here, *before* Turbo swaps in the new content -
// not after. Hiding it after turbo:frame-load let the browser paint the fully-visible new content
// for a frame first, which read as a flicker (appear, disappear, then slide in).
// Only a frame's first load fades: a frame already showing content (FADED_IN_ATTR) is re-rendered in
// place, so search/pagination and broadcast reloads don't blink the whole frame out and back in.
document.documentElement.addEventListener('turbo:before-frame-render', function (e) {
    if (isFadeFrame(e.target) && !e.target.hasAttribute(FADED_IN_ATTR)) {
        e.target.classList.add('frame-fade-in--entering');
    }
});

//This is required to ensure that forms loaded via turbo have the ClientSideValidations turned on.
document.documentElement.addEventListener('turbo:frame-load', function (e) {
    // console.log($(e.target).find('form'));
    if($(e.target).find('form').length > 0) {
        $(e.target).find('form').enableClientSideValidations();
    }

    // Now that the new content is in and still hidden, drop back to the default (visible) state so
    // the CSS transition animates it in - straight away, not after a hold: the frame was showing its
    // loading spinner until before-frame-render hid it, so a hold only added a blank beat between
    // spinner and content. Turbo already repaints between before-frame-render and frame-load, so the
    // hidden state is on screen; reading offsetWidth just guarantees it is applied before the class
    // comes off, so the transition always starts from opacity 0.
    if (isFadeFrame(e.target)) {
        e.target.setAttribute(FADED_IN_ATTR, '');
        if (e.target.classList.contains('frame-fade-in--entering')) {
            void e.target.offsetWidth;
            e.target.classList.remove('frame-fade-in--entering');
        }
    }
});

// The turbo:* listeners above only fire the first time a frame's `src` is fetched. After that,
// switching back to an already-loaded tab is just Bootstrap toggling `.tab-pane` visibility - no
// Turbo event fires - so these listen to Bootstrap's own tab-switch events to replay the
// transition every time a tab is opened, loaded or not. Works for screens picked from a dropdown
// tab (layouts/_dropdown_tab) too: their menu rows carry the same href="#pane".
function resolveTabPane(e) {
    var targetSelector = e.target.getAttribute('href') || e.target.getAttribute('data-bs-target');
    return targetSelector && targetSelector.startsWith('#') && document.querySelector(targetSelector);
}

document.documentElement.addEventListener('show.bs.tab', function (e) {
    var pane = resolveTabPane(e);
    if (pane) enterFadeFrames(pane);
});

document.documentElement.addEventListener('shown.bs.tab', function (e) {
    var pane = resolveTabPane(e);
    if (pane) settleFadeFrames(pane);
});

// ── Opening a tab scrolls its tab bar to the top (ported from the subtle_ui branch) ──
// The newly revealed pane gets the full viewport instead of starting below the record header and
// action buttons. Applies to every tab bar except ones inside a modal/offcanvas, which manage
// their own viewport.
//
// Most panes hold a lazy turbo-frame still fetching when 'shown.bs.tab' fires, so the pane is just
// a spinner, the document is temporarily short, and the scroll clamps above the target. So the
// scroll runs at 'shown' for immediate feedback, and again on each 'turbo:frame-load' in that pane
// once real content has given the page its full height - until the user takes over or 8s pass.
// The re-alignment uses behavior 'auto', which follows the CSS scroll-behavior - smooth under the
// modernize theme (:root, unless the user prefers reduced motion), instant elsewhere. It starts in
// the same frame the new content starts fading in from opacity 0, and only when the tab bar has
// drifted, so it is one short correction rather than a lurch per frame load.
var pendingTabScroll = null; // { nav: Element, pane: Element|null, deadline: epoch ms }

// The theme's header.topbar is position:fixed, so "top of the window" means just below it -
// measured live rather than hard-coding its height, plus 8px breathing room
function topbarOffset() {
    var topbar = document.querySelector('header.topbar');
    return (topbar ? topbar.offsetHeight : 0) + 8;
}

function scrollTabBarToTop(nav, behavior) {
    var top = Math.max(nav.getBoundingClientRect().top + window.scrollY - topbarOffset(), 0);
    // Already in place (within a few px) - don't nudge the page for nothing
    if (Math.abs(top - window.scrollY) <= 4) return;
    window.scrollTo({ top: top, behavior: behavior || 'smooth' });
}

// Keep the page tall enough for the tab bar to reach the top while the incoming pane is shown.
// Without it, leaving a long pane for one still loading shrank the page to a spinner: the browser
// clamped the scroll (one jump), the scroll below stopped short, and the rows arriving forced a
// second scroll. With the pane at least this tall, the single scroll at 'shown' lands on target and
// the re-align on frame-load finds nothing to correct. It stays while the pane is shown, so a short
// pane (an empty grid) doesn't shrink the page after loading and clamp it again.
document.documentElement.addEventListener('show.bs.tab', function (e) {
    if (e.target.closest('.modal, .offcanvas')) return;
    // Opt-out for tabs that sit above more content (the report builder's settings, with the preview
    // below): padding the pane to the window height there leaves a blank screen above the preview
    if (e.target.closest('[data-tab-fill-window="false"]')) return;
    // Inline tabs - a small switcher inside a card (Scenario Studio's IRR / TVPI / DPI) - aren't
    // page navigation: padding the pane to the window height left a screen of blank card
    if (e.target.closest('[data-tab-inline]')) return;
    var nav = e.target.closest('.nav, [role="tablist"]');
    var pane = resolveTabPane(e);
    // The incoming pane is still display:none here, so measure where it will sit from its container
    if (!nav || !pane || !pane.parentElement) return;
    var gap = pane.parentElement.getBoundingClientRect().top - nav.getBoundingClientRect().top;
    pane.style.minHeight = Math.max(window.innerHeight - topbarOffset() - gap, 0) + 'px';
});

document.documentElement.addEventListener('shown.bs.tab', function (e) {
    if (e.target.closest('.modal, .offcanvas')) return;
    // ...nor scroll the page to bring an inline switcher to the top
    if (e.target.closest('[data-tab-inline]')) return;
    // A dropdown tab's screen sits in a .dropdown-menu inside the bar, so this finds the bar itself
    var nav = e.target.closest('.nav, [role="tablist"]');
    if (!nav) return;
    scrollTabBarToTop(nav);
    pendingTabScroll = { nav: nav, pane: resolveTabPane(e), deadline: Date.now() + 8000 };
});

// Any scroll input from the user (wheel, touch, keys, scrollbar drag or a click) means they've
// taken over - stop re-aligning under them
['wheel', 'touchmove', 'keydown', 'mousedown'].forEach(function (evt) {
    window.addEventListener(evt, function () { pendingTabScroll = null; }, { passive: true });
});

function realignPendingTabScroll(e) {
    if (!pendingTabScroll) return;
    // Frames loading elsewhere on the page (another pane, the header) don't move the page
    if (pendingTabScroll.pane && !pendingTabScroll.pane.contains(e.target)) return;
    if (Date.now() > pendingTabScroll.deadline || !document.contains(pendingTabScroll.nav)) {
        pendingTabScroll = null;
        return;
    }
    scrollTabBarToTop(pendingTabScroll.nav, 'auto');
}

document.documentElement.addEventListener('turbo:frame-load', realignPendingTabScroll);

// ── Link tab bars get the same motion as Bootstrap tab bars ──
// Some tab bars are links, so each tab is its own deep-linkable page and the back button works -
// e.g. Financial Statements (financial_statements/_tabs). The links load into a turbo-frame
// (data-link-tab-frame) holding the header, the tab bar (data-link-tabs) and the tab's content
// (data-link-tab-pane), with turbo-action "advance", so only that frame is swapped. These three
// steps give it the fund page's motion, in the same order as the Bootstrap handlers above:
//   1. the request starts  → the clicked tab looks active and a spinner replaces the content
//                            (instant feedback - the response can take seconds); hold the page
//                            height and scroll the tab bar to the top straight away
//   2. before the swap     → the new content gets the same min-height (so the swap can't shrink the
//                            page, clamp the scroll and bounce it) and starts hidden (--entering)
//   3. the frame has loaded → fade the content in, and re-align if anything drifted
// The bounce had two causes: scrolling only after the swap (the page shrank and the scroll clamped)
// and the browser's scroll anchoring re-pinning the view during the swap - the frame turns the
// latter off with overflow-anchor: none (financial_statements/_tabs).

function linkTabFrame(el) {
    return el && el.matches && el.matches('turbo-frame[data-link-tab-frame]') ? el : null;
}

// Embedded in another page's Bootstrap tab pane (the fund page's Financials ▾ Statements): that page's
// own tab bar is the one at the top (the shown.bs.tab handler put it there), so the embedded bar is
// left where it is - scrolling it up would push the page's tab bar out of view
function linkTabFrameEmbedded(frame) {
    return !!frame.closest('.tab-pane');
}

// Height the content needs so the tab bar can sit at the top with the window filled below it -
// measured from where the content starts under the bar, as the show.bs.tab handler above does
function linkTabPaneMinHeight(nav, pane) {
    var gap = pane.getBoundingClientRect().top - nav.getBoundingClientRect().top;
    return Math.max(window.innerHeight - topbarOffset() - gap, 0);
}

// While a tab loads, the clicked tab looks active and the old content gives way to a spinner. That
// state lives in one <style> element at the end of <body>, never in the frame itself: Turbo caches
// the page for Back from two copies - the page as it was when the link was clicked, and the frame as
// it is just before the new tab renders (FrameController.previousFrameElement). Changing the frame
// (moving .active, swapping in a spinner) was caught by the second copy, so Back showed the spinner.
// The style element is outside the frame and was added after the click copy, so neither has it.
var LINK_TAB_LOADING_STYLE_ID = 'link-tab-loading-style';

function clearLinkTabLoading() {
    var style = document.getElementById(LINK_TAB_LOADING_STYLE_ID);
    if (style) style.remove();
}

function showLinkTabLoading(frame, clickedHref) {
    var style = document.getElementById(LINK_TAB_LOADING_STYLE_ID);
    if (!style) {
        style = document.createElement('style');
        style.id = LINK_TAB_LOADING_STYLE_ID;
        document.body.appendChild(style);
    }
    var f = '#' + CSS.escape(frame.id);
    var css =
        // The old tab's content is hidden and Bootstrap's spinner (.spinner-border, same size and
        // animation as layouts/_loading) is drawn in its place
        f + ' [data-link-tab-pane] > * { display: none !important; }' +
        f + ' [data-link-tab-pane]::before { content: ""; display: block; width: 2rem; height: 2rem;' +
        ' margin: 3rem auto; border: .25em solid currentcolor; border-right-color: transparent;' +
        ' border-radius: 50%; animation: .75s linear infinite spinner-border; }';
    if (clickedHref) {
        // The clicked tab looks active and the current one doesn't - the bar's own pill colours.
        // Same specificity, so the clicked rule (last) wins when it is the active tab already.
        css += f + ' [data-link-tabs] .nav-link.active { color: var(--bs-nav-link-color); background-color: transparent; }' +
            f + ' [data-link-tabs] .nav-link[href="' + CSS.escape(clickedHref) + '"] {' +
            ' color: var(--bs-nav-pills-link-active-color); background-color: var(--bs-nav-pills-link-active-bg); }';
    }
    style.textContent = css;
}

// A tab request that fails ends in turbo_frame_error_handler's retry card instead of a render -
// drop the loading state there too, so nothing stays hidden behind the spinner
['turbo:frame-missing', 'turbo:fetch-request-error'].forEach(function (evt) {
    document.documentElement.addEventListener(evt, function (e) {
        if (linkTabFrame(e.target)) clearLinkTabLoading();
    });
});

// 1. A tab was clicked and its request is starting (frame navigations fire this on the frame;
//    lazy frames inside it fire on themselves and are skipped)
document.documentElement.addEventListener('turbo:before-fetch-request', function (e) {
    var frame = linkTabFrame(e.target);
    if (!frame) return;
    var nav = frame.querySelector('[data-link-tabs]');
    var pane = frame.querySelector('[data-link-tab-pane]');
    if (!nav || !pane) return;
    // Tall enough for the scroll to reach the bar even if the current tab is short - measured before
    // the content is hidden for the spinner, and it keeps the page from shrinking when it is.
    // (Harmless in the cached copy: the tab is simply at least a window tall.)
    pane.style.minHeight = linkTabPaneMinHeight(nav, pane) + 'px';

    // Which tab was clicked: the request URL is that tab's href, resolved the way Turbo resolves it
    var url = e.detail && e.detail.url ? String(e.detail.url) : null;
    var clicked = url && Array.prototype.find.call(nav.querySelectorAll('a.nav-link'), function (a) {
        return a.href === url;
    });
    showLinkTabLoading(frame, clicked ? clicked.getAttribute('href') : null);

    if (!linkTabFrameEmbedded(frame)) scrollTabBarToTop(nav);
});

// 2. The response is in and about to replace the frame's content
document.documentElement.addEventListener('turbo:before-frame-render', function (e) {
    var frame = linkTabFrame(e.target);
    if (!frame || !e.detail || !e.detail.newFrame) return;
    var nav = frame.querySelector('[data-link-tabs]');
    var oldPane = frame.querySelector('[data-link-tab-pane]');
    var newPane = e.detail.newFrame.querySelector('[data-link-tab-pane]');
    if (!newPane) return;
    // Same layout above the content in both tabs, so the old tab's measurements hold for the new one
    if (nav && oldPane) newPane.style.minHeight = linkTabPaneMinHeight(nav, oldPane) + 'px';
    // Hidden and offset before it is painted (a jump - frame_fade_in.scss), revealed in step 3
    newPane.classList.add('frame-fade-in--entering');
});

// 3. The new tab is in the page
document.documentElement.addEventListener('turbo:frame-load', function (e) {
    var frame = linkTabFrame(e.target);
    if (!frame) return;
    var nav = frame.querySelector('[data-link-tabs]');
    var pane = frame.querySelector('[data-link-tab-pane]');
    // Normally a no-op (step 1 already put the bar there); 'auto' if it drifted, as the Bootstrap path
    if (nav && !linkTabFrameEmbedded(frame)) {
        scrollTabBarToTop(nav, 'auto');
        // Lazy frames inside the new tab still loading can grow the page - re-align on their loads
        pendingTabScroll = { nav: nav, pane: frame, deadline: Date.now() + 8000 };
    }
    // The new tab is in and still hidden (--entering), so the spinner/active override can go now
    // without the old content ever showing again
    clearLinkTabLoading();
    if (pane && pane.classList.contains('frame-fade-in--entering')) {
        // Make sure the hidden state is applied, then release it so the transition plays
        void pane.offsetWidth;
        pane.classList.remove('frame-fade-in--entering');
    }
});

// app/javascript/application.js
// addEventListener("turbo:before-frame-render", (event) => {
//     if (document.startViewTransition) {
//       const originalRender = event.detail.render
//       event.detail.render = (currentElement, newElement) => {
//         document.startViewTransition(()=> originalRender(currentElement, newElement))
//       }
//     }
// })

