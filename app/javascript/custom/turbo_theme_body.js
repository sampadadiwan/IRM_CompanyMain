// ── A body Turbo renders keeps the theme's look from the first paint ──
// Turbo replaces <body> on every visit with the server's markup, and the modernize theme's scripts
// (public/modernize/js/theme.js, app.min.js) then run again to put the theme's state back. Whatever they
// change after the body is on screen shows as a jump on every link click, and most on revisiting a cached
// page, where the preview is a copy of the finished page and the fresh body undoes it for a moment.
// So the incoming body is put in its finished state before it is drawn. Full page loads and refreshes (no
// Turbo render) are untouched.
document.addEventListener('turbo:before-render', (event) => {
  const newBody = event.detail.newBody

  // 1. The theme's full-page preloader: a white cover over the whole window (z-index 99999) with the
  //    loader in the middle, faded out by theme.js once the DOM is ready. On a full load it hides the page
  //    while it assembles; on a Turbo render it covered a page already on screen in white and faded it out
  //    over 400 ms. Nothing to cover here, so it goes before the body is drawn
  newBody.querySelectorAll(':scope > .preloader').forEach((cover) => cover.remove())

  // 2. The sidebar's full / mini setting: app.min.js reads it from the theme's cookie and sets
  //    data-sidebartype on <body> after the DOM is ready. The server's <body> has none, so the fresh body
  //    drew the full sidebar and the theme then shrank it to mini - the sidebar opened and closed on every
  //    visit. Carry the setting the page on screen has (the theme still sets it again, to the same value)
  const sidebarType = document.body.getAttribute('data-sidebartype')
  if (sidebarType && !newBody.hasAttribute('data-sidebartype')) {
    newBody.setAttribute('data-sidebartype', sidebarType)
  }
})
