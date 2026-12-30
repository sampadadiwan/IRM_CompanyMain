// Shared by every mock: the page frame, the example data, the @ menu and the comments box.
const $ = s => document.querySelector(s), $$ = s => [...document.querySelectorAll(s)]
const esc = t => String(t).replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`)
// Amounts are held in lakhs so every total on every page comes from the same rows
const rs = l => "₹" + (l * 100000).toLocaleString("en-IN"), cr = l => `₹${(l / 100).toFixed(2)} Cr`
const badge = (colour, icon, text) => `<span class="badge bg-${colour}-subtle text-${colour}"><i class="ti ti-${icon}"></i> ${text}</span>`
const info = t => `<i class="ti ti-info-circle text-muted" tabindex="0" data-bs-toggle="tooltip" title="${esc(t)}" aria-label="${esc(t)}"></i>`

const ROWS = [
  { id: 1, name: "Asha Rao", folio: "FII-001", fund: "Fund II", call: 50, got: 50, verified: "Yes", paid: "18/11/2026", late: 0 },
  { id: 2, name: "Arun Mehta", folio: "FII-002", fund: "Fund II", call: 50, got: 48, verified: "No", paid: "19/11/2026", late: 39 },
  { id: 3, name: "Kavya Rao", folio: "FII-003", fund: "Fund II", call: 100, got: 0, verified: "No", paid: "", late: 39 },
  { id: 4, name: "Nair Family Trust", folio: "FII-004", fund: "Fund II", call: 75, got: 25, verified: "Yes", paid: "20/11/2026", late: 39 },
  { id: 5, name: "Deepak Shah", folio: "FI-007", fund: "Fund I", call: 40, got: 0, verified: "No", paid: "", late: 14 },
  { id: 6, name: "Lotus Holdings", folio: "FI-009", fund: "Fund I", call: 60, got: 60, verified: "Yes", paid: "14/12/2026", late: 0 },
  { id: 7, name: "Priya Iyer", folio: "FI-011", fund: "Fund I", call: 30, got: 30, verified: "No", paid: "15/12/2026", late: 0 }
].map(r => ({ ...r, due: r.call - r.got, status: r.got >= r.call ? "Paid" : "Overdue" }))
const sum = (rows, k) => rows.reduce((t, r) => t + r[k], 0)
const statusBadge = r => r.status === "Paid" ? badge("success", "circle-check", "Paid") : badge("danger", "alarm", "Overdue")

// Same markup as NumberStatsComponent
const card = (n, label, colour, icon, tip) => `<div class="col-sm col-md d-flex"><div class="card m-2 border-top stat-card-accent border-${colour} shadow-sm flex-fill"><div class="card-body d-flex align-items-center"><div><h2 class="fs-4 fw-normal">${n}</h2><span class="card-subtitle mb-0 text-${colour}">${label}</span> ${info(tip)}</div><div class="ms-auto ps-2"><span class="text-${colour} display-6 number-stats-icon"><i class="ti ti-${icon}"></i></span></div></div></div></div>`

const tips = () => { $$(".tooltip").forEach(t => t.remove()); $$('[data-bs-toggle="tooltip"]').forEach(e => bootstrap.Tooltip.getOrCreateInstance(e)) }
const flash = t => { $("#flash").classList.remove("d-none"); $("#flash span").textContent = t; scrollTo(0, 0) }

// Typing `trigger` in a text box opens a menu; picking an item calls onPick
function picker(box, trigger, items, onPick) {
  const host = box.parentElement, menu = document.createElement("div")
  host.classList.add("pick-host"); menu.className = "list-group shadow bg-white pick-menu d-none"; host.append(menu)
  const re = new RegExp(`(^|\\s)\\${trigger}([\\w ]{0,20})$`)
  const close = () => menu.classList.add("d-none")
  box.addEventListener("input", () => {
    const m = box.value.slice(0, box.selectionStart).match(re)
    const found = m ? items.filter(i => i.name.toLowerCase().includes(m[2].toLowerCase())) : []
    if (!found.length) return close()
    menu.replaceChildren(...found.map(i => {
      const b = document.createElement("button")
      b.type = "button"; b.className = "list-group-item list-group-item-action"; b.disabled = !!i.off
      b.innerHTML = `<i class="ti ti-${i.icon} me-2"></i>${esc(i.name)} <span class="small text-muted">${esc(i.hint)}</span>`
      b.onclick = () => {
        const at = box.selectionStart, start = at - m[2].length - 1
        const put = onPick ? "" : `${trigger}${i.name} `
        box.value = box.value.slice(0, start) + put + box.value.slice(at); close(); box.focus(); if (onPick) onPick(i)
      }
      return b
    }))
    menu.classList.remove("d-none")
  })
  box.addEventListener("keydown", e => { if (e.key === "Escape" && !menu.classList.contains("d-none")) { e.stopPropagation(); close() } })
}
const PEOPLE = [
  { name: "Rahul Nair", hint: "Finance", icon: "user" }, { name: "Sana Khan", hint: "Investor relations", icon: "user" },
  { name: "Dev Patel", hint: "can't open Fund II, so can't be mentioned here", icon: "lock", off: true }]
const markPeople = t => PEOPLE.reduce((h, p) => h.replaceAll("@" + p.name, `<span class="badge bg-info-subtle text-info">@${p.name}</span>`), esc(t))

const THREADS = { 2: [{ by: "Meera Shah", at: "29/12/2026 10:12", text: "@Rahul Nair short by ₹2,00,000. Is this a bank charge?" }] }
function comments(el, id) {
  const list = THREADS[id] ||= []; let done = list.done
  const draw = () => {
    el.innerHTML = `${done ? `<div class="alert alert-success d-flex align-items-center gap-2"><i class="ti ti-circle-check"></i> Resolved by Meera Shah. Kept on this record. <button class="btn btn-sm btn-outline-secondary ms-auto" data-reopen><i class="ti ti-rotate"></i> Reopen</button></div>` : ""}
    <ul class="list-unstyled mb-3">${list.map(c => `<li class="d-flex gap-2 py-2 border-top"><i class="ti ti-user-circle fs-6 text-muted"></i><div><div>${esc(c.by)} <span class="small text-muted">${c.at}</span></div><div>${markPeople(c.text)}</div></div></li>`).join("") || `<li class="text-muted py-2"><i class="ti ti-mood-empty"></i> No comments yet. Ask a colleague a question here.</li>`}</ul>
    ${done ? "" : `<div><textarea class="form-control" rows="2" aria-label="Comment" placeholder="Write a comment. Type @ to mention a colleague"></textarea></div>
    <div class="d-flex flex-wrap align-items-center gap-2 mt-2"><small class="text-muted"><i class="ti ti-lock"></i> Only your firm's staff see this. Investors never do.</small><span class="ms-auto d-flex gap-2">${list.length ? `<button class="btn btn-sm btn-outline-success" data-resolve><i class="ti ti-check"></i> Resolve</button>` : ""}<button class="btn btn-sm btn-primary" data-post disabled><i class="ti ti-send"></i> Comment</button></span></div>`}`
    const box = el.querySelector("textarea"), on = (s, f) => { const b = el.querySelector(s); if (b) b.onclick = f }
    if (box) { picker(box, "@", PEOPLE); box.addEventListener("input", () => { el.querySelector("[data-post]").disabled = !box.value.trim() }) }
    on("[data-post]", () => { const text = box.value.trim(); if (!text) return; list.push({ by: "Meera Shah", at: "29/12/2026 now", text }); draw(); document.dispatchEvent(new CustomEvent("commented", { detail: text })) })
    on("[data-resolve]", () => { list.done = done = true; draw() }); on("[data-reopen]", () => { list.done = done = false; draw() })
  }
  draw()
}

// Frame: bar, sidebar, breadcrumb
document.addEventListener("DOMContentLoaded", () => {
  const b = document.body, main = $("main"), menu = [["layout-dashboard", "Dashboard"], ["users", "Stakeholders"], ["briefcase", "Portfolio"], ["building-bank", "Funds"], ["file-text", "Documents"], ["list-check", "Tasks"], ["report", "Reports"]]
  main.className = "mock-main"
  main.insertAdjacentHTML("afterbegin", `<div class="card bg-secondary-subtle shadow-none mb-4"><div class="card-body px-4 py-3"><ol class="breadcrumb mb-0 gap-1"><li class="breadcrumb-item"><i class="ti ti-home"></i></li>${b.dataset.crumb.split(">").map(c => `<li class="breadcrumb-item">${c.trim()}</li>`).join("")}</ol></div></div><div class="alert alert-success d-none" id="flash" role="status"><i class="ti ti-circle-check"></i> <span></span></div>`)
  const shell = document.createElement("div"); shell.className = "mock-shell"
  shell.innerHTML = `<aside class="mock-side"><img src="http://localhost:3001/img/logo-without-tagline.jpg" alt="CapHive" style="max-width:130px" class="mb-3">${menu.map(([i, t]) => `<a class="${t === b.dataset.active ? "active" : ""}"><i class="ti ti-${i}"></i>${t}</a>`).join("")}</aside>`
  main.before(shell); shell.append(main)
  b.insertAdjacentHTML("afterbegin", `<div class="mock-note"><strong>Mock, not the app.</strong> <span>${b.dataset.note}</span><a class="ms-auto" href="index.html">All mocks</a></div>`)
  $$("[data-show]").forEach(x => x.addEventListener("click", e => { e.preventDefault(); show(x.dataset.show) }))
  if (window.start) window.start()
  const pane = location.hash.match(/pane=(\w+)/); if (pane) show(pane[1])
  tips()
})
const show = k => { $$("[data-pane]").forEach(p => p.classList.toggle("on", p.dataset.pane === k)); $$("[data-show]").forEach(p => p.classList.toggle("active", p.dataset.show === k)) }
