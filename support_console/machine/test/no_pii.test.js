// Personal data hidden from Claude (openspec/changes/support-console-no-pii). Each test is named
// "no-pii <ID> — …" so features/ai/support_console/no_pii_lookups.feature can run it by ID; the IDs are in
// business-rules.md. Lookups run through the real data tool; only the MySQL connection is a stand-in.
import { test, mock } from "node:test"
import assert from "node:assert/strict"
import { execFileSync } from "node:child_process"
import crypto from "node:crypto"
import fs from "node:fs"
import os from "node:os"
import path from "node:path"
import { fileURLToPath } from "node:url"
import mysql from "mysql2/promise"

const here = path.dirname(fileURLToPath(import.meta.url))
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "no-pii-"))
const codeDir = path.join(tmp, "code")
fs.mkdirSync(codeDir)
const LIST = execFileSync("ruby", [path.join(here, "support/personal_fields.rb")], { encoding: "utf8" })
fs.writeFileSync(path.join(codeDir, "personal_fields.json"), LIST)
fs.writeFileSync(path.join(codeDir, "REVISION"), "abc1234\n")
fs.writeFileSync(path.join(codeDir, "tables_with_entity_id.json"), JSON.stringify(["investor_kycs", "investors", "investor_accesses", "users", "documents",
  "capital_remittances", "capital_remittance_payments", "capital_calls", "import_uploads", "account_entries", "funds", "notes"]))
const EVENTS = path.join(tmp, "events.ndjson")

Object.assign(process.env, {
  SUPPORT_CONSOLE_CODE_DIR: codeDir, SUPPORT_EVENTS_FILE: EVENTS, SUPPORT_CONSOLE_LOCAL: "1", SUPPORT_HIDE_PII: "1", SUPPORT_PII_KEY: "conversation-4410",
  SUPPORT_DB_HOST: "127.0.0.1", SUPPORT_DB_USER: "support_ro", SUPPORT_DB_NAME: "irm", SUPPORT_DB_PASSWORD_FILE: "",
})
const { compile } = await import("../lib/personal_fields.js")
const { buildNames, scrubText } = await import("../lib/last_check.js")
const fields = compile(JSON.parse(LIST))

// --- a MySQL connection that answers one lookup at a time ---------------------------------------------

// The client's people, and the business names that never count as people (E68).
const PEOPLE = ["Anil Mehta", "Anil & Kavya Mehta", "Priya Nair", "Ravi Family Office", "Golden Angels", "Infosys"]
const BUSINESSES = ["Golden Angels", "Growth Fund I"]
let lookup = { rows: [] } // {rows: [{…}], columns: […], error}
let namesFail = false
// Answers as mysql2 does: [rows, fields]. Everything the data tool sends goes through here.
const connection = {
  async end() {},
  async query(query) {
    const sql = query.sql ?? query
    if (/^SET SESSION/.test(sql)) return [{}]
    if (/@@read_only/.test(sql)) return [[{ ro: 1, sro: 1 }]]
    if (/^CREATE TEMPORARY/.test(sql)) throw new Error("denied")
    if (/^SHOW GRANTS/.test(sql)) return [[{ g: "GRANT SELECT ON `irm`.* TO `support_ro`@`%`" }]]
    if (/^SHOW REPLICA/.test(sql)) return [[{ Seconds_Behind_Source: 2 }]]
    if (/LIMIT 50000$/.test(sql)) {
      if (namesFail) throw Object.assign(new Error("maximum statement execution time exceeded"), { errno: 3024 })
      return [(/FROM entities/.test(sql) ? BUSINESSES : PEOPLE).map((name) => [name])]
    }
    if (lookup.error) throw new Error(lookup.error)
    return [lookup.rows, (lookup.columns || []).map((name) => ({ name }))]
  },
}
// A fresh object per turn: the names are kept per connection.
mock.method(mysql, "createConnection", async () => ({ ...connection }))

// Runs a lookup for client 18 in a fresh turn. rows: what MySQL returns, in the statement's column order.
let turns = 0
async function run(sql, rows = [], { key = "conversation-4410", hide = "1", columns, error } = {}) {
  Object.assign(process.env, { SUPPORT_PII_KEY: key, SUPPORT_HIDE_PII: hide })
  fs.writeFileSync(EVENTS, "")
  const db = await import(`../lib/db.js?turn=${++turns}`)
  // The hidden client column the scope rules add (tenant-scope), as MySQL would return it
  const { prepareStatement } = await import("../lib/sql_rules.js")
  const { tablesWithEntityId } = await import("../lib/tables.js")
  const scope = prepareStatement(sql, 18, tablesWithEntityId(codeDir), "irm").scopeColumns || []
  const names = [...(columns || Object.keys(rows[0] || {})), ...scope]
  lookup = { rows: rows.map((row) => ({ ...row, ...Object.fromEntries(scope.map((name) => [name, "18"])) })), columns: names, error }
  try {
    return { ...(await db.runLookup(sql, 18)), event: lastEvent() }
  } catch (failure) {
    return { reason: failure.message, event: lastEvent() }
  }
}
const lastEvent = () => JSON.parse(fs.readFileSync(EVENTS, "utf8").trim().split("\n").at(-1) || "{}")
async function refused(sql, reason) {
  const result = await run(sql)
  assert.equal(result.event.outcome, "blocked", `not refused: ${JSON.stringify(result)}`)
  assert.equal(result.event.reason, reason)
}
const KYC = "FROM investor_kycs WHERE entity_id = 18"
const stem = (standIn) => /^‹([A-Z_]+·[0-9a-f]{8})-/.exec(standIn)[1]

// --- § 2 Lookup check ---------------------------------------------------------------------------------

test("no-pii H3 — grouping by PAN finds duplicates", async () => {
  const { rows } = await run(`SELECT PAN, COUNT(*) n ${KYC} GROUP BY PAN HAVING COUNT(*) > 1`, [{ PAN: "ABCPM1234K", n: "2" }])
  assert.match(rows[0].PAN, /^‹PAN·[0-9a-f]{8}-[0-9a-f]{4}›$/)
  assert.equal(rows[0].n, "2")
})
test("no-pii H4 — counting blanks is allowed", async () => {
  const { rows } = await run(`SELECT COUNT(*) n ${KYC} AND investor_id = 1368 AND (bank_account_number IS NULL OR bank_account_number = '')`, [{ n: "2" }])
  assert.equal(rows[0].n, "2")
})
test("no-pii H5 — two personal fields can be compared", async () => {
  const { rows } = await run("SELECT a.id, b.id other FROM investor_kycs a JOIN investor_kycs b ON b.PAN = a.PAN AND b.id > a.id WHERE a.entity_id = 18 AND b.entity_id = 18", [{ id: "501", other: "502" }])
  assert.deepEqual(rows, [{ id: "501", other: "502" }])
})
test("no-pii H6 — a personal field can be matched against a list of another", async () => {
  const { rows } = await run("SELECT id FROM investors WHERE entity_id = 18 AND pan IN (SELECT PAN FROM investor_kycs WHERE entity_id = 18 AND pan_verified = 0)", [{ id: "1368" }])
  assert.deepEqual(rows, [{ id: "1368" }])
})

const SEARCHES = {
  "E7 — LIKE": "full_name LIKE 'Anil%'", "E8 — REGEXP": "PAN REGEXP '^A'", "E9 — a range": "full_name > 'M'", "E10 — a typed value": "PAN = 'ABCPM1234K'",
  "E11 — a typed list": "full_name IN ('Anil Mehta')",
}
for (const [name, where] of Object.entries(SEARCHES)) {
  test(`no-pii ${name} on a personal field is refused`, () => refused(`SELECT id ${KYC} AND ${where}`, "personal field used to search"))
}
test("no-pii E12 — part of a value is refused", () => refused(`SELECT SUBSTRING(PAN, 1, 5) ${KYC}`, "personal field transformed"))
test("no-pii E13 — first and last names joined come back as one stand-in", async () => {
  const { rows } = await run("SELECT CONCAT(first_name, ' ', last_name) n FROM users WHERE entity_id = 18", [{ n: "Rohan Shah" }])
  assert.match(rows[0].n, /^‹NAME·/)
})
test("no-pii E14 — a value's length is refused", () => refused(`SELECT LENGTH(PAN) ${KYC}`, "personal field transformed"))
test("no-pii E15 — converting a value is refused", async () => {
  await refused(`SELECT HEX(PAN) ${KYC}`, "personal field transformed")
  await refused(`SELECT CAST(PAN AS BINARY) ${KYC}`, "personal field transformed")
})
test("no-pii E16 — many values in one cell are refused", () => refused(`SELECT GROUP_CONCAT(full_name) ${KYC} GROUP BY investor_id`, "personal field transformed"))
test("no-pii E17 — sorting by a personal field is refused, by name, position or alias", async () => {
  await refused("SELECT id FROM investors WHERE entity_id = 18 ORDER BY investor_name", "personal field used to sort")
  await refused("SELECT id, investor_name FROM investors WHERE entity_id = 18 ORDER BY 2", "personal field used to sort")
  await refused("SELECT id, investor_name x FROM investors WHERE entity_id = 18 ORDER BY x", "personal field used to sort")
  await refused(`SELECT investor_name x FROM investors WHERE entity_id = 18 UNION SELECT full_name ${KYC} ORDER BY x`, "personal field used to sort")
})
test("no-pii E18 — a column renamed in a sub-query is still a stand-in", async () => {
  const { rows } = await run("SELECT x.e FROM (SELECT primary_email AS e FROM investors WHERE entity_id = 18) x", [{ e: "anil@gmail.com" }])
  assert.match(rows[0].e, /^‹EMAIL·/)
})
test("no-pii E19 — a column renamed in a WITH is still a stand-in", async () => {
  const { rows } = await run(`WITH k AS (SELECT id, PAN AS p ${KYC}) SELECT p FROM k`, [{ p: "ABCPM1234K" }])
  assert.match(rows[0].p, /^‹PAN·/)
  const renamed = await run(`WITH k(a, b) AS (SELECT id, PAN ${KYC}) SELECT b FROM k`, [{ b: "ABCPM1234K" }])
  assert.match(renamed.rows[0].b, /^‹PAN·/)
})
test("no-pii E20 — a UNION cannot put a personal field beside anything else", async () => {
  await refused("SELECT name FROM funds WHERE entity_id = 18 UNION ALL SELECT investor_name FROM investors WHERE entity_id = 18", "personal field transformed")
  await refused(`SELECT PAN ${KYC} UNION ALL SELECT 'ABCPM1234K'`, "personal field transformed")
})
test("no-pii E21 — * on a table of figures comes back as stored", async () => {
  const { rows } = await run("SELECT * FROM capital_calls WHERE entity_id = 18", [{ id: "9", call_amount_cents: "1000" }])
  assert.deepEqual(rows, [{ id: "9", call_amount_cents: "1000" }])
})
test("no-pii E22 — the data tool refuses on its own, without the hook", () => refused(`SELECT id ${KYC} AND full_name LIKE 'Anil%'`, "personal field used to search"))
test("no-pii E23 — MIN and MAX of a personal field are refused, ANY_VALUE is not", async () => {
  await refused(`SELECT MIN(PAN) ${KYC}`, "personal field used to sort")
  await refused(`SELECT id ${KYC} AND PAN = (SELECT MAX(PAN) ${KYC} AND id IN (501, 503))`, "personal field used to sort")
  const { rows } = await run(`SELECT investor_id, ANY_VALUE(PAN) p ${KYC} GROUP BY investor_id`, [{ investor_id: "1368", p: "ABCPM1234K" }])
  assert.match(rows[0].p, /^‹PAN·/)
})
test("no-pii E77 — text cut up or converted is refused", async () => {
  for (const use of ["SUBSTRING(details, 1, 8)", "RIGHT(details, 8)", "SUBSTRING_INDEX(details, ' ', 1)", "LPAD(details, 5, '')", "CAST(details AS BINARY)", "CAST(details AS CHAR(5))",
    "CONVERT(details USING utf16)", "details + 0", "SUM(details)", "TRIM(LEADING 'Anil' FROM details)", "LEFT(LOWER(details), 8)"]) {
    await refused(`SELECT ${use} FROM notes WHERE entity_id = 18`, "text cut up or converted")
  }
  await refused("SELECT x.v FROM (SELECT LEFT(details, 8) v FROM notes WHERE entity_id = 18) x", "text cut up or converted")
  // What says no more than LIKE still runs.
  const { rows } = await run("SELECT status, LENGTH(details) n, GROUP_CONCAT(DISTINCT status) s FROM documents WHERE entity_id = 18", [{ status: "Sent", n: "12", s: "Sent,Draft" }])
  assert.deepEqual(rows, [{ status: "Sent", n: "12", s: "Sent,Draft" }])
})
test("no-pii E78 — LEFT of a text is cut after the last check has read all of it", async () => {
  const sql = "SELECT id, LEFT(error_text, 25) e, LEFT(error_text, 12) FROM import_uploads WHERE entity_id = 18"
  const text = "Row 14: investor Anil Mehta not found"
  // MySQL is asked for the whole column.
  const { prepareStatement } = await import("../lib/sql_rules.js")
  const prepared = prepareStatement(sql, 18, new Set(["import_uploads"]), "irm", undefined, fields)
  assert.match(prepared.sql, /`error_text` AS `e`, `error_text` AS `LEFT\(error_text, 12\)`/)
  const { rows } = await run(sql, [{ id: "77", e: text, "LEFT(error_text, 12)": text }])
  assert.deepEqual(rows, [{ id: "77", e: "Row 14: investor ‹NAME› n", "LEFT(error_text, 12)": "Row 14: inve" }])
})
test("no-pii E79 — sorting inside a UNION's arms, or all of it, is refused", async () => {
  const arm = `SELECT id, PAN ${KYC}`
  await refused(`(${arm} ORDER BY PAN LIMIT 1 OFFSET 3) UNION ALL (${arm} AND id < 0)`, "personal field used to sort")
  await refused(`(${arm} AND id < 0) UNION ALL (${arm} ORDER BY PAN LIMIT 1 OFFSET 3)`, "personal field used to sort")
  await refused(`(${arm}) UNION ALL (${arm}) ORDER BY PAN`, "personal field used to sort")
  const { rows } = await run(`(${arm} ORDER BY id LIMIT 1) UNION ALL (${arm} ORDER BY id DESC LIMIT 1) ORDER BY id`, [{ id: "501", PAN: "" }])
  assert.deepEqual(rows, [{ id: "501", PAN: "" }])
})
test("no-pii E80 — a personal field is not a yes or no", async () => {
  await refused(`SELECT id ${KYC} AND PAN`, "personal field used to search")
  await refused(`SELECT PAN XOR 1 ${KYC}`, "personal field used to search")
  await refused(`SELECT IF(PAN, 1, 0) ${KYC}`, "personal field used to search")
  await refused(`SELECT JSON_VALID(PAN) ${KYC}`, "personal field transformed")
  const { rows } = await run(`SELECT ISNULL(PAN) b ${KYC}`, [{ b: "0" }])
  assert.deepEqual(rows, [{ b: "0" }])
})
test("no-pii E83 — text is only joined to a separator", async () => {
  for (const use of ["CONCAT('x', name)", "CONCAT(id, name)", "CONCAT(name, name)", "CONCAT_WS('x', name, id)", "GROUP_CONCAT(name SEPARATOR 'x')"]) {
    await refused(`SELECT ${use} FROM documents WHERE entity_id = 18`, "text cut up or converted")
  }
  const { rows } = await run("SELECT CONCAT(id, ': ', name, ' (', status, ')') d FROM documents WHERE entity_id = 18", [{ d: "3301: Anil Mehta (Sent)" }])
  assert.equal(rows[0].d, "3301: ‹NAME› (Sent)")
})
test("no-pii E63 — a typed value dressed as a column cannot be compared", () =>
  refused("SELECT k.id FROM investor_kycs k JOIN (SELECT 'ABCPM1234K' AS p) g ON g.p = k.PAN WHERE k.entity_id = 18", "personal field used to search"))
test("no-pii E64 — sorting inside a window function is refused", async () => {
  await refused(`SELECT RANK() OVER (ORDER BY full_name) r ${KYC}`, "personal field used to sort")
  await refused(`SELECT RANK() OVER w r ${KYC} WINDOW w AS (ORDER BY full_name)`, "personal field used to sort")
})
test("no-pii E65 — emails can be compared ignoring case", async () => {
  const { rows } = await run("SELECT u.id FROM users u JOIN investor_accesses a ON LOWER(a.email) = LOWER(u.email) WHERE u.entity_id = 18 AND a.entity_id = 18", [{ id: "344" }])
  assert.deepEqual(rows, [{ id: "344" }])
})
test("no-pii X4 — * on a table with personal fields hides them, and what cannot be read", async () => {
  const { rows } = await run(`SELECT * ${KYC}`, [{ id: "501", PAN: "ABCPM1234K", pan_verification_response: "{\"name\":\"ANIL\"}", pan_verified: "0" }])
  assert.match(rows[0].PAN, /^‹PAN·/)
  assert.equal(rows[0].pan_verification_response, "‹HIDDEN›")
  assert.equal(rows[0].pan_verified, "0")
})
test("no-pii X5 — a column whose source cannot be traced is refused", () => refused(`SELECT x.other FROM (SELECT id ${KYC}) x`, "unreadable"))

// --- § 3 Stand-ins and text groups ---------------------------------------------------------------------

test("no-pii H7 — a PAN reaches Claude only as a stand-in", async () => {
  const result = await run(`SELECT id, PAN, pan_verified ${KYC} AND id = 501`, [{ id: "501", PAN: "ABCPM1234K", pan_verified: "0" }])
  assert.match(result.rows[0].PAN, /^‹PAN·[0-9a-f]{8}-[0-9a-f]{4}›$/)
  assert.ok(!JSON.stringify(result).includes("ABCPM1234K"))
  assert.equal(result.event.masked_count, 1)
  assert.equal(result.event.hide_pii, true)
})
test("no-pii H8 — the same PAN gets the same stand-in", async () => {
  const { rows } = await run(`SELECT id, PAN ${KYC}`, [{ id: "501", PAN: "ABCPM1234K" }, { id: "502", PAN: "ABCPM1234K" }])
  assert.equal(rows[0].PAN, rows[1].PAN)
})
test("no-pii H9 — values differing only by spaces and case share the first part of the code", async () => {
  const { rows } = await run(`SELECT id, PAN ${KYC}`, [{ id: "501", PAN: "ABCPM1234K" }, { id: "503", PAN: " abcpm1234k" }])
  assert.notEqual(rows[0].PAN, rows[1].PAN)
  assert.equal(stem(rows[0].PAN), stem(rows[1].PAN))
})
test("no-pii H10 — an import's error text keeps its meaning, not its people", async () => {
  const { rows, event } = await run("SELECT error_text FROM import_uploads WHERE entity_id = 18", [{ error_text: "Row 14: investor Anil Mehta (anil@gmail.com) not found" }])
  assert.equal(rows[0].error_text, "Row 14: investor ‹NAME› (‹EMAIL›) not found")
  assert.equal(event.flagged, false)
})
test("no-pii H11 — the status in a provider reply is readable", async () => {
  const { rows } = await run(`SELECT JSON_UNQUOTE(JSON_EXTRACT(pan_verification_response, '$.status')) s ${KYC}`, [{ s: "failed" }])
  assert.equal(rows[0].s, "failed")
})
test("no-pii H12 — figures and statuses are exactly as stored", async () => {
  const stored = [{ id: "1", call_amount_cents: "500000", status: "Pending", due: null }]
  const { rows, event } = await run("SELECT id, call_amount_cents, status, payment_date due FROM capital_remittances WHERE entity_id = 18 LIMIT 5", stored)
  assert.deepEqual(rows, stored)
  assert.equal(event.masked_count, 0)
})
test("no-pii E24 — another conversation gets other codes", async () => {
  const sql = `SELECT PAN ${KYC}`
  const here = await run(sql, [{ PAN: "ABCPM1234K" }])
  const there = await run(sql, [{ PAN: "ABCPM1234K" }], { key: "conversation-4411" })
  assert.notEqual(stem(here.rows[0].PAN), stem(there.rows[0].PAN))
})
test("no-pii E25 — blank and NULL stay blank and NULL", async () => {
  const { rows } = await run(`SELECT PAN, bank_account_number ${KYC}`, [{ PAN: "", bank_account_number: null }])
  assert.deepEqual(rows, [{ PAN: "", bank_account_number: null }])
})
test("no-pii E26 — a malformed IFSC says so", async () => {
  const { rows } = await run(`SELECT ifsc_code ${KYC}`, [{ ifsc_code: "HDFC000123" }])
  assert.match(rows[0].ifsc_code, / invalid, 10 characters›$/)
})
test("no-pii E27 — a harmless custom field is readable", async () => {
  const { rows } = await run("SELECT JSON_EXTRACT(json_fields, '$.class_of_units') c FROM investors WHERE entity_id = 18", [{ c: "A" }])
  assert.equal(rows[0].c, "A")
})
test("no-pii E28 — a column name two tables share takes the stricter treatment", async () => {
  const { rows } = await run("SELECT email FROM investor_accesses a JOIN users u ON u.id = a.user_id WHERE a.entity_id = 18 AND u.entity_id = 18", [{ email: "anil@gmail.com" }])
  assert.match(rows[0].email, /^‹EMAIL·/)
})
test("no-pii E29 — describe_tables says how each column is shown", async () => {
  process.env.SUPPORT_HIDE_PII = "1"
  const db = await import(`../lib/db.js?turn=${++turns}`)
  lookup = { rows: ["PAN", "pan_verification_response", "pan_verified"].map((column_name) => ({ table_name: "investor_kycs", column_name })) }
  const [pan, reply, verified] = await db.describeTables(["investor_kycs"])
  assert.equal(pan.shown_as, "personal:pan")
  assert.equal(reply.shown_as, "json:reply")
  assert.equal(verified.shown_as, undefined)
})
test("no-pii E30 — a ledger explanation keeps its figures", async () => {
  const explanation = "Pro-rata on committed 500000000 of 5000000000"
  const { rows } = await run("SELECT explanation FROM account_entries WHERE entity_id = 18", [{ explanation }])
  assert.equal(rows[0].explanation, explanation)
})
test("no-pii E31 — the key behind the codes reaches the data tool, never Claude", async () => {
  process.env.SUPPORT_CONSOLE_CLIENTS_DIR = path.join(tmp, "clients")
  const { buildClaudeRun } = await import("../relay/claude_command.js")
  const built = buildClaudeRun({ entityId: 18, turnId: "t1", question: "q", brief: "b", hidePii: true, piiKey: "secret-key" })
  const mcp = JSON.parse(fs.readFileSync(built.args[built.args.indexOf("--mcp-config") + 1], "utf8"))
  assert.equal(mcp.mcpServers.db.env.SUPPORT_PII_KEY, "secret-key")
  assert.ok(!JSON.stringify(built.env).includes("secret-key"))
  assert.ok(!built.args.join(" ").includes("secret-key"))
})
test("no-pii E32 — an LP firm's PAN is a stand-in, and its name a marker when it is an investor's", async () => {
  const { rows, event } = await run("SELECT e.name, e.pan FROM investors i JOIN entities e ON e.id = i.investor_entity_id WHERE i.entity_id = 18", [{ name: "Ravi Family Office", pan: "AAACR1234F" }])
  assert.equal(rows[0].name, "‹NAME›")
  assert.match(rows[0].pan, /^‹PAN·/)
  assert.equal(event.flagged, false)
})
test("no-pii E66 — a custom field called bank_name is not personal", async () => {
  const { rows } = await run("SELECT JSON_EXTRACT(json_fields, '$.bank_name') b FROM investors WHERE entity_id = 18", [{ b: "HDFC Bank" }])
  assert.equal(rows[0].b, "HDFC Bank")
})
test("no-pii X6 — a raw provider reply is refused", () => refused(`SELECT pan_verification_response ${KYC}`, "text field not readable"))
test("no-pii X7 — a personal custom field is refused", () => refused("SELECT JSON_EXTRACT(json_fields, '$.father_name') FROM investors WHERE entity_id = 18", "text field not readable"))
test("no-pii X8 — a reply key that is not listed is refused", () => refused(`SELECT pan_verification_response->>'$.name' ${KYC}`, "text field not readable"))

// --- § 4 Last check --------------------------------------------------------------------------------------

test("no-pii H13 — a phone number in a note is blanked, and nobody is alerted", async () => {
  const { rows, event } = await run("SELECT details FROM notes WHERE entity_id = 18", [{ details: "call Sunita on 98450 12345" }])
  assert.equal(rows[0].details, "call Sunita on ‹PHONE›")
  assert.equal(event.flagged, false)
})
test("no-pii H14 — a known name in a document's name is blanked", async () => {
  const { rows, event } = await run("SELECT id, name FROM documents WHERE entity_id = 18", [{ id: "3301", name: "Anil_Mehta KYC.pdf" }])
  assert.equal(rows[0].name, "‹NAME› KYC.pdf")
  assert.equal(event.flagged, false)
})
test("no-pii H14 — a known name is blanked whatever follows it", async () => {
  const { rows } = await run("SELECT name FROM documents WHERE entity_id = 18", [{ name: "Anil Mehta.pdf" }, { name: "Anil Mehta's KYC" }, { name: "Anil Mehta-KYC" }])
  assert.deepEqual(rows.map((row) => row.name), ["‹NAME›.pdf", "‹NAME›'s KYC", "‹NAME›-KYC"])
})
test("no-pii E75 — text that starts like a stand-in is still checked", async () => {
  const { rows } = await run("SELECT CONCAT('‹', details) d FROM notes WHERE entity_id = 18", [{ d: "‹call Anil Mehta anil@gmail.com" }])
  assert.equal(rows[0].d, "‹call ‹NAME› ‹EMAIL›")
})
test("no-pii E76 — text returned as bytes is still checked", async () => {
  const rows = ["UPI/anil.mehta@okhdfc", Buffer.from("anil", "utf16le")].map((value) => ({ reference_no: Buffer.from(value) }))
  const result = await run("SELECT CAST(reference_no AS BINARY) reference_no FROM capital_remittance_payments WHERE entity_id = 18", rows)
  assert.deepEqual(result.rows.map((row) => row.reference_no), ["UPI/‹EMAIL›", "‹HIDDEN›"])
  assert.equal(result.event.flagged, true)
})
test("no-pii E33 — a name that is not one of the client's people is left alone", async () => {
  const { rows } = await run("SELECT name FROM documents WHERE entity_id = 18", [{ name: "Sunil Kapoor intro.pdf" }])
  assert.equal(rows[0].name, "Sunil Kapoor intro.pdf")
})
test("no-pii E34 — a number is never taken for a phone", async () => {
  const { rows } = await run("SELECT call_amount_cents FROM capital_calls WHERE entity_id = 18", [{ call_amount_cents: "9845012345" }])
  assert.equal(rows[0].call_amount_cents, "9845012345")
})
test("no-pii E35 — a one-word name is not matched", async () => {
  const { rows } = await run("SELECT name FROM documents WHERE entity_id = 18", [{ name: "Infosys deck.pdf" }])
  assert.equal(rows[0].name, "Infosys deck.pdf")
})
test("no-pii E67 — amounts and payment references are kept", async () => {
  const stored = [{ total: "1000000000.0000", reference_no: "NEFT 987654321012" }]
  const { rows, event } = await run("SELECT SUM(amount_cents) / 100 total, reference_no FROM capital_remittance_payments WHERE entity_id = 18 GROUP BY reference_no", stored)
  assert.deepEqual(rows, stored)
  assert.equal(event.flagged, false)
})
test("no-pii E68 — the client's own name is kept, though it is also an investor", async () => {
  const { rows } = await run("SELECT name FROM documents WHERE entity_id = 18", [{ name: "Golden Angels" }])
  assert.equal(rows[0].name, "Golden Angels")
})
test("no-pii X9 — an email in a column outside the list is blanked and flagged", async () => {
  const { rows, event } = await run("SELECT id, reference_no FROM capital_remittance_payments WHERE entity_id = 18", [{ id: "9001", reference_no: "UPI/anil.mehta@okhdfc" }, { id: "9002", reference_no: "NEFT 4471" }])
  assert.deepEqual(rows.map((row) => row.reference_no), ["UPI/‹EMAIL›", "NEFT 4471"])
  assert.equal(event.outcome, "ran")
  assert.equal(event.flagged, true)
  assert.equal(event.reason, "personal data caught: reference_no")
})
test("no-pii X10 — a value quoted in a database error is blanked", async () => {
  const result = await run("SELECT id FROM investors WHERE entity_id = 18", [], { error: "Truncated incorrect DOUBLE value: 'anil@gmail.com'" })
  assert.match(result.reason, /‹EMAIL›/)
  assert.ok(!JSON.stringify(result).includes("anil@gmail.com"))
})
test("no-pii X11 — without the client's names nothing is returned", async () => {
  namesFail = true
  const result = await run("SELECT name FROM documents WHERE entity_id = 18", [{ name: "Anil Mehta KYC.pdf" }])
  namesFail = false
  assert.equal(result.event.reason, "names unavailable")
  assert.equal(result.rows, undefined)
})

// --- § 1 and § 8, the machine's side ----------------------------------------------------------------------

test("no-pii X1 — without the list every hidden lookup is refused", async () => {
  const file = path.join(codeDir, "personal_fields.json")
  fs.renameSync(file, `${file}.gone`)
  const result = await run("SELECT id FROM capital_calls WHERE entity_id = 18", [{ id: "9" }])
  fs.renameSync(`${file}.gone`, file)
  assert.equal(result.event.reason, "personal-fields list missing")
})

// The relay with a fake claude, as relay.test.js runs it. @returns the environment Claude's hook gets
async function relayTurn(urlPath, body) {
  Object.assign(process.env, {
    SUPPORT_CONSOLE_RELAY_SECRET: "s", SUPPORT_CONSOLE_CLIENTS_DIR: path.join(tmp, "clients"), CLAUDE_BIN: path.join(here, "fake_claude.js"),
    FAKE_CLAUDE_ENV_FILE: path.join(tmp, "env.json"), FAKE_CLAUDE_ARGS_FILE: path.join(tmp, "args.json"),
  })
  const { createServer } = await import("../relay/server.js")
  const relay = createServer()
  await new Promise((resolve) => relay.listen(0, "127.0.0.1", resolve))
  const text = JSON.stringify({ session_key: `18:${crypto.randomUUID()}`, entity_id: 18, question: "q", brief: "b", ...body })
  const ts = Math.floor(Date.now() / 1000)
  const signature = crypto.createHmac("sha256", "s").update(`${ts}.POST.${urlPath}.${text}`).digest("hex")
  const res = await fetch(`http://127.0.0.1:${relay.address().port}${urlPath}`, { method: "POST", body: text, headers: { "X-Timestamp": String(ts), "X-Signature": signature } })
  await res.text()
  relay.close()
  assert.equal(res.status, 200)
  return { env: JSON.parse(fs.readFileSync(path.join(tmp, "env.json"))), brief: JSON.parse(fs.readFileSync(path.join(tmp, "args.json"))).join(" ") }
}
test("no-pii E59 — a turn that does not say is hidden", async () => {
  assert.equal((await relayTurn("/turns", {})).env.SUPPORT_HIDE_PII, "1")
  assert.equal((await relayTurn("/turns/hidden", { hide_pii: false })).env.SUPPORT_HIDE_PII, "1")
  const visible = await relayTurn("/turns", { hide_pii: false })
  assert.equal(visible.env.SUPPORT_HIDE_PII, "0")
  assert.ok(!visible.brief.includes("Personal data is hidden"))
})
test("no-pii E61 — with personal data visible, searching by name runs as before", async () => {
  const { rows, event } = await run(`SELECT full_name ${KYC} AND full_name LIKE 'Anil%'`, [{ full_name: "Anil Mehta" }], { hide: "0" })
  assert.deepEqual(rows, [{ full_name: "Anil Mehta" }])
  assert.equal(event.hide_pii, false)
})
test("no-pii E62 — with personal data visible, nothing is blanked or flagged", async () => {
  const { rows, event } = await run("SELECT reference_no FROM capital_remittance_payments WHERE entity_id = 18", [{ reference_no: "UPI/anil.mehta@okhdfc" }], { hide: "0" })
  assert.equal(rows[0].reference_no, "UPI/anil.mehta@okhdfc")
  assert.equal(event.flagged, false)
})
test("no-pii X16 — an unreadable choice is hidden", async () => {
  const { rows } = await run(`SELECT PAN ${KYC}`, [{ PAN: "ABCPM1234K" }], { hide: "maybe" })
  assert.match(rows[0].PAN, /^‹PAN·/)
})

test("rows that cannot be hidden are refused, and recorded", async () => {
  const result = await run(`SELECT PAN ${KYC}`, [{ PAN: "ABCPM1234K" }], { key: "" })
  assert.equal(result.rows, undefined)
  assert.equal(result.event.outcome, "blocked")
  assert.equal(result.event.reason, "personal data could not be hidden")
})

// The patterns' own edges, not an ID of their own: what each must and must not find.
test("detectors find personal values, not dates or amounts", () => {
  const found = (text) => scrubText(text, buildNames(PEOPLE), fields.all).text
  assert.equal(found("+91 98450-12345, 919845012345, 415-555-0134"), "‹PHONE›, ‹PHONE›, ‹PHONE›")
  assert.equal(found("2026-12-04 20261204 ₹1,00,00,000 516121371727.32"), "2026-12-04 20261204 ₹1,00,00,000 516121371727.32")
  assert.equal(found("HDFC0001234 / 50100234567812 / 123-45-6789"), "‹IFSC› / ‹BANK› / ‹SSN›")
})
