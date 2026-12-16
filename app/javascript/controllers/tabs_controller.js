import { Controller } from "@hotwired/stimulus"

// Tab switches are Back / Forward steps: the popstate side lives in custom/tab_history.js, which
// application.js loads before Turbo. This controller pushes the entries and switches tabs on a pop
import { syncTurboLocation } from "custom/tab_history"

// The pane id a tab link shows ("#capital-calls-tab" → "capital-calls-tab"), or null for anything else
function paneOf(link) {
  const target = link.getAttribute('href') || link.getAttribute('data-bs-target')
  return target && target.startsWith('#') && target.length > 1 ? target.slice(1) : null
}

// A tab bar's own tab links: not a nested tab bar's, not the phone bar's copy (which has none)
function tabLinksOf(bar) {
  return [...bar.querySelectorAll('a[data-bs-toggle="pill"], a[data-bs-toggle="tab"]')]
    .filter(link => link.closest('[data-controller~="tabs"]') === bar)
}

// ── Which URL parameter a bar uses ──
// A page's main bar uses ?tab=. A bar that arrives inside a main tab's turbo frame (the fund page's
// Compliance → one tab per pack) uses ?subtab= and leaves ?tab= naming the main tab:
//   ?tab=compliance-tab&subtab=pack-24-tab
// Its panes are not in the page until that frame loads, and a lazy frame only loads once its main tab is
// open - so a URL naming only the subtab could never be opened by a reload or a Back that refetches.
// A nested bar that is already in the page (evergreen Dealing → Redemptions) keeps using ?tab=.
export default class extends Controller {
  connect() {
    // Dropdown tabs: show the picked screen's name on the dropdown's own label
    this.element.addEventListener('shown.bs.tab', this.syncDropdownLabel)
    // Opening a tab pushes a history entry, so Back returns to the previous tab (see custom/tab_history.js)
    this.element.addEventListener('shown.bs.tab', this.rememberTab)
    document.addEventListener('tabs:history-pop', this.restoreFromHistory)
    // Phones: the tab bar collapses into one dropdown tab (before any ?tab= switch, so it follows that too)
    this.buildMobileTabs()

    // The tab the page opens on without ?tab=, for a Back to the page's first entry. Worked out before any
    // ?tab= switch below, and kept on the element: a page Turbo restores from its cache comes back with
    // whatever tab was open when it was cached, so it can't be read off the restored bar
    if (this.element.dataset.tabsDefaultPane === undefined) {
      this.element.dataset.tabsDefaultPane = this.initialPane() || ''
    }

    // Defer the ?tab= switch by one frame so Bootstrap's Tab instances are fully initialized on
    // the fresh DOM — without this, a Turbo advance visit (e.g. "View details" link) fires
    // connect() before layout is complete and Tab.show() silently fails on the first click.
    var urlParams = new URLSearchParams(window.location.search);
    let tab = urlParams.get('tab');

    // This bar came with a main tab's frame and the URL names one of its tabs: open that one
    const subtab = this.framePane() && urlParams.get('subtab')

    if (subtab && this.ownTabLinks().some(link => paneOf(link) === subtab)) {
      requestAnimationFrame(() => this.clickTab(subtab))
    } else if(tab) {
      requestAnimationFrame(() => this.clickTab(tab));
    } else {
      tab = $("#click_tab").val();
      if(tab) {
        requestAnimationFrame(() => this.clickTab(tab));
      }
    }
  }

  disconnect() {
    this.element.removeEventListener('shown.bs.tab', this.syncDropdownLabel)
    this.element.removeEventListener('shown.bs.tab', this.rememberTab)
    document.removeEventListener('tabs:history-pop', this.restoreFromHistory)
    // The collapsed phone bar's listeners on the full bar (see buildMobileTabs)
    this.mobileTabsListeners?.abort()
  }

  ownTabLinks() {
    return tabLinksOf(this.element)
  }

  // The main tab's pane whose turbo frame this bar was loaded in, or null for a bar that is part of the page
  framePane() {
    const pane = this.element.closest('turbo-frame')?.closest('.tab-pane')
    return pane?.closest('[data-controller~="tabs"]') ? pane : null
  }

  // The tab of this bar the URL stands for: the one it names, or with none the tab the bar opens on
  paneInUrl(url) {
    const tab = url.searchParams.get('tab')
    if (!this.framePane()) return tab || this.element.dataset.tabsDefaultPane
    // An older link may still name this bar's tab in ?tab=
    const named = this.ownTabLinks().some(link => paneOf(link) === tab) ? tab : null
    return url.searchParams.get('subtab') || named || this.element.dataset.tabsDefaultPane
  }

  // The subtab to name when a main tab is opened: its frame may already be loaded and showing a subtab other
  // than the one it opens on (the user left Compliance on its second pack, and has now come back to it)
  openSubtab(pane) {
    const bar = document.getElementById(pane)?.querySelector('turbo-frame [data-controller~="tabs"]')
    const active = bar && tabLinksOf(bar).find(link => link.classList.contains('active'))
    const subtab = active && paneOf(active)
    return subtab && subtab !== bar.dataset.tabsDefaultPane ? subtab : null
  }

  // The pane shown on load without ?tab=: the page's #click_tab if it is one of ours, else the bar's active tab
  initialPane() {
    const links = this.ownTabLinks()
    const clickTab = $("#click_tab").val()
    if (clickTab && links.some(link => paneOf(link) === clickTab)) return clickTab
    const active = links.find(link => link.classList.contains('active'))
    return active ? paneOf(active) : null
  }

  // Phones only: a wrapped bar of pills (7 tabs → 4 rows on the fund page) collapses into one tab bar of the
  // same look - the same card, one active pill showing the open screen with a ▾, and a menu (the
  // layouts/_dropdown_tab look) listing every screen, dropdown-tab screens under their group's heading.
  // Nothing is built on wider screens, so the normal app's DOM is untouched; d-md-none / d-md-flex also
  // restore the full bar if a phone-built page is later widened (e.g. a tablet rotated)
  buildMobileTabs() {
    // A bar built before Turbo cached the page comes back without its listeners: drop it and rebuild
    this.element.querySelectorAll('[data-tabs-mobile-nav]').forEach(built => {
      if (built.closest('[data-controller~="tabs"]') === this.element) built.remove()
    })
    // Listeners a previous build left on the full bar would update the dropped copy: remove them too
    this.mobileTabsListeners?.abort()
    this.mobileTabsListeners = new AbortController()
    const { signal } = this.mobileTabsListeners
    if (!window.matchMedia('(max-width: 767.98px)').matches) return

    this.element.querySelectorAll('.nav-pills[role="tablist"]').forEach(nav => {
      // A bar inside a nested tabs controller is that controller's job
      if (nav.closest('[data-controller~="tabs"]') !== this.element) return

      // The bar's own screen links: plain tabs and dropdown-tab items (not dropdown toggles, not disabled
      // rows, which are spans; not links of a tab bar nested inside one of this bar's panes)
      const links = [...nav.querySelectorAll('a[data-bs-toggle="pill"], a[data-bs-toggle="tab"]')]
        .filter(link => link.closest('.nav') === nav)
      if (links.length < 2) return

      // Each screen's icon, name and (for a dropdown-tab screen) group name, as the full bar shows them
      const screens = links.map(link => {
        const group = link.closest('.dropdown')?.querySelector('[data-bs-toggle="dropdown"]')
        return {
          link,
          // Just the Tabler glyph classes - the source icon's own margins differ between pills and menu rows
          icon: [...(link.querySelector('i.ti')?.classList || [])].filter(c => c.startsWith('ti')).join(' '),
          // A pill's text can carry the template's line breaks and indentation: collapse them
          label: link.dataset.tabLabel || link.textContent.replace(/\s+/g, ' ').trim(),
          // The group's own label, without the "· screen" suffix syncDropdownLabel appends
          group: group ? [...group.childNodes].filter(n => n.nodeType === Node.TEXT_NODE)
            .map(n => n.textContent).join('').trim() : null,
          // The group tab's own icon, for its heading row in the menu
          groupIcon: [...(group?.querySelector('i.ti')?.classList || [])].filter(c => c.startsWith('ti')).join(' ')
        }
      })

      // The same card and pill classes as the full bar, phones only; no role="tablist", so this copy is
      // never mistaken for a real tab bar (here or by syncDropdownLabel)
      const mobileNav = document.createElement('nav')
      // (without the d-none / d-md-flex a cached, already-collapsed page's full bar still carries, or the copy
      // would be hidden on phones too)
      mobileNav.className = [...nav.classList].filter(c => c !== 'd-none' && c !== 'd-md-flex').concat('d-md-none').join(' ')
      mobileNav.dataset.tabsMobileNav = ''
      mobileNav.innerHTML = `
        <div class="nav-item dropdown w-100">
          <a class="nav-link active dropdown-toggle w-100" data-bs-toggle="dropdown" data-bs-offset="0,8" href="#" role="button" aria-expanded="false"></a>
          <ul class="dropdown-menu" style="min-width: 100%"></ul>
        </div>`
      const toggle = mobileNav.querySelector('.dropdown-toggle')
      const menu = mobileNav.querySelector('.dropdown-menu')

      // One menu row per screen (fixed-width icon slot, as in _dropdown_tab). A group (Cash Flows, Manage) is a
      // top-level tab too, so it gets a row of the same size and icon as the others - just not clickable - and
      // its screens sit indented under it, their icons lined up with the group's label
      const iconSlot = '<i class="text-center" style="width: 1.25rem"></i><span></span>'
      let lastGroup = null
      const rows = screens.map(screen => {
        if (screen.group && screen.group !== lastGroup) {
          const heading = document.createElement('li')
          heading.innerHTML = `<span class="dropdown-item-text d-flex align-items-center gap-2">${iconSlot}</span>`
          heading.querySelector('i').className = `${screen.groupIcon} text-center`
          heading.querySelector('span span').textContent = screen.group
          menu.append(heading)
        }
        lastGroup = screen.group

        const item = document.createElement('li')
        item.innerHTML = `<a class="dropdown-item d-flex align-items-center gap-2" href="#">${iconSlot}</a>`
        const row = item.firstChild
        // Indent a group's screen by the icon slot + gap, so it reads as part of the row above
        if (screen.group) row.style.paddingLeft = 'calc(var(--bs-dropdown-item-padding-x, 1rem) + 1.75rem)'
        row.querySelector('i').className = `${screen.icon} text-center`
        row.querySelector('span').textContent = screen.label
        // Picking a row shows that screen exactly as clicking its pill / menu row in the full bar would
        row.addEventListener('click', (event) => {
          event.preventDefault()
          bootstrap.Tab.getOrCreateInstance(screen.link).show()
          // A dropdown item shown programmatically leaves its (hidden) menu marked open
          this.closeDropdownMenu(screen.link)
        })
        menu.append(item)
        return row
      })

      // The pill shows the open screen ("Cash Flows · Remittances" for a grouped one) and its row is ticked
      const showCurrent = (index) => {
        const screen = screens[index]
        toggle.innerHTML = '<i class="me-1"></i><span></span>'
        toggle.querySelector('i').className = `${screen.icon} me-1`
        toggle.querySelector('span').textContent = screen.group ? `${screen.group} · ${screen.label}` : screen.label
        rows.forEach((row, i) => row.classList.toggle('active', i === index))
      }
      showCurrent(Math.max(links.findIndex(link => link.classList.contains('active')), 0))

      // A screen switched any way (a row here, ?tab= deep link, #click_tab, a link on the page) updates the pill
      nav.addEventListener('shown.bs.tab', (event) => {
        const index = links.indexOf(event.target)
        if (index >= 0) showCurrent(index)
      }, { signal })

      // Hide the full bar on phones only, and put the collapsed one where it was
      nav.classList.add('d-none', 'd-md-flex')
      nav.before(mobileNav)
    })
  }

  // A tab the user opened becomes a history entry: ?tab=pane-id (and &subtab=) is pushed, carrying the page's Turbo state
  // (see custom/tab_history.js). Shows that only follow the URL - connect() opening ?tab= / #click_tab, a
  // Back / Forward switching tabs - find the URL already naming the tab and push nothing.
  rememberTab = (event) => {
    const link = event.target
    // A nested tab bar's switch belongs to its own tabs controller - it pushes the entry itself
    if (link.closest('[data-controller~="tabs"]') !== this.element) return
    // Tabs in a modal / offcanvas, and inline switchers inside a card, are not page navigation
    if (link.closest('.modal, .offcanvas, [data-tab-inline]')) return
    const pane = paneOf(link)
    if (!pane) return

    const url = new URL(window.location.href)
    if (this.paneInUrl(url) === pane) return

    const framePane = this.framePane()
    if (framePane) {
      // Name the main tab too: it is what loads the frame this subtab lives in
      url.searchParams.set('tab', framePane.id)
      url.searchParams.set('subtab', pane)
    } else {
      url.searchParams.set('tab', pane)
      // The previous main tab's subtab means nothing here
      const subtab = this.openSubtab(pane)
      if (subtab) url.searchParams.set('subtab', subtab)
      else url.searchParams.delete('subtab')
    }
    // Bootstrap's tab links are href="#pane", but the hash must not end up in the URL
    url.hash = ''
    // Same Turbo state as the entry it follows, so a Back to it stays inside this page visit
    window.history.pushState(window.history.state, '', url)
    syncTurboLocation(url)
  }

  // Back / Forward between this page's own entries (see custom/tab_history.js): open the entry's tab - its
  // ?tab=, or the tab the page opened on. Only the tab bar that owns that tab acts; a nested bar's tab is
  // opened by the nested controller, whose clickTab shows the outer tab around it first
  restoreFromHistory = (event) => {
    const { url } = event.detail
    const tab = url.searchParams.get('tab')
    const pane = this.paneInUrl(url)
    const link = pane && this.ownTabLinks().find(link => paneOf(link) === pane)
    if (!link) return

    if (tab === pane) {
      // The entry names this tab: show it, and the outer tab around it if this bar is nested
      this.clickTab(pane)
    } else {
      // The page's first entry: every bar goes back to its own opening tab. Also a bar in a main tab's frame,
      // whose main tab is switched by the main bar. Only this bar's tab - going
      // through clickTab would also open a nested bar's outer tab over the outer bar's own default
      bootstrap.Tab.getOrCreateInstance(link).show()
      this.closeDropdownMenu(link)
    }
  }

  // A tab picked from a dropdown menu (e.g. the commitment page's Cash Flows ▾ → Remittances) appends
  // its name to the dropdown's group label ("Cash Flows · Remittances"), so the bar shows which
  // screen is open without losing the group
  syncDropdownLabel = (event) => {
    const item = event.target
    // Only this tab bar's own dropdowns, not those of a nested tab bar inside one of its panes
    const nav = item.closest('.nav')
    const current = item.closest('.dropdown')?.querySelector('[data-tab-dropdown-current]')
    // Any other dropdown in the bar is no longer selected, so it drops its "· screen" suffix
    nav?.querySelectorAll('[data-tab-dropdown-current]').forEach(el => { if (el !== current) el.textContent = '' })
    if (current && item.closest('.dropdown-menu')) current.textContent = ` · ${item.dataset.tabLabel}`
  }

  // Bootstrap's Tab#show on a dropdown item (layouts/_dropdown_tab) marks the group tab active and also
  // adds "show" to the menu, as if it had been picked from an open menu. A user's click closes the menu
  // through the Dropdown plugin; a ?tab= deep link has no click, so the menu stayed open over the pane.
  // Close it here, leaving the group tab active so the bar still shows which screen is open.
  closeDropdownMenu(link) {
    const dropdown = link.closest('.dropdown')
    const menu = link.closest('.dropdown-menu')
    if (!dropdown || !menu) return

    // The menu and both places Bootstrap records "expanded" (the .dropdown and its toggle)
    menu.classList.remove('show')
    dropdown.setAttribute('aria-expanded', 'false')
    dropdown.querySelector('[data-bs-toggle="dropdown"]')?.setAttribute('aria-expanded', 'false')
  }

  clickTab(tab) {
    console.log(`tab_controller switching to #${tab}`);
    // $(`a[href="#${tab}"]`).click();

    let tabLink = $(`a[href="#${tab}"]`);
    if (tabLink.length > 0) {
      // A tab nested inside another tab's pane (e.g. the evergreen fund page's Dealing → Redemptions):
      // show the outer tab first, or the inner one is switched on inside a hidden pane
      const outerPane = tabLink[0].closest('.tab-pane');
      const outerLink = outerPane && document.querySelector(`a[href="#${outerPane.id}"]`);
      if (outerLink) bootstrap.Tab.getOrCreateInstance(outerLink).show()
      bootstrap.Tab.getOrCreateInstance(tabLink[0]).show()
      // Showing a dropdown screen this way leaves its menu open over the page (see closeDropdownMenu)
      if (outerLink) this.closeDropdownMenu(outerLink)
      this.closeDropdownMenu(tabLink[0])
    } else {
      let element = document.getElementById(tab);
      if (element) {
        if (element.classList.contains('collapse')) {
          bootstrap.Collapse.getOrCreateInstance(element).show();
        } else {
          let trigger = element.querySelector('[data-bs-toggle="collapse"]');
          // The trigger toggles: clicking an already-open section (e.g. Commitments, open by
          // default) would close it, so only click when its target is closed
          const target = trigger && document.querySelector(trigger.getAttribute('data-bs-target'));
          if (trigger && !target?.classList.contains('show')) {
            trigger.click();
          }
        }
      }
    }
  }

}
