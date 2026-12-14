// The last check before rows reach Claude (support-console-no-pii card ⑤): anything that still looks
// like a personal value becomes a marker such as ‹EMAIL›. Found where the list expects free text, that
// is normal; found anywhere else, the list has a gap and the lookup is flagged.
import { HIDDEN } from "./stand_ins.js"

const MAX_NAMES = 50_000
const MAX_NAME_WORDS = 8
// As SupportConsoleQuestionCleaner reads names: "Anil Mehta.pdf" and "Anil Mehta's" hold "Anil Mehta".
const WORD = /[\p{L}\p{M}\p{N}]+/gu
// Amounts, ids and bare numbers are never changed (E67): MySQL returns decimals as text.
const NUMBER = /^-?\d+(\.\d+)?$/

const nameKey = (text) => [...String(text).matchAll(WORD)].map(([word]) => word.toLowerCase()).join(" ")

// Per connection: one turn has one.
const loaded = new WeakMap()

// The full names of the client's people: investors, KYCs, investor users and staff. Read once per turn,
// from the same read-only connection. Business names are left out (E68): the client's own, its funds and
// its portfolio companies, which are investors of their own category.
//
// @returns {Set<string>}
export async function knownNames(conn, entityId) {
  if (loaded.has(conn)) return loaded.get(conn)
  // Its own LIMIT overrides the session's row cap, which stays for Claude's lookups.
  const read = (sql) => conn.query({ sql: `${sql} LIMIT ${MAX_NAMES}`, rowsAsArray: true }, sql.match(/\?/g).map(() => entityId)).then(([rows]) => rows.map(([name]) => name))
  const people = await read(
    "SELECT investor_name AS n FROM investors WHERE entity_id = ? AND COALESCE(category, '') <> 'Portfolio Company' " +
    "UNION SELECT full_name FROM investor_kycs WHERE entity_id = ? UNION SELECT investor_name FROM investor_kycs WHERE entity_id = ? " +
    "UNION SELECT CONCAT_WS(' ', first_name, last_name) FROM investor_accesses WHERE entity_id = ? " +
    "UNION SELECT CONCAT_WS(' ', first_name, last_name) FROM users WHERE entity_id = ?")
  const businesses = await read(
    "SELECT name AS n FROM entities WHERE id = ? UNION SELECT name FROM funds WHERE entity_id = ? " +
    "UNION SELECT investor_name FROM investors WHERE entity_id = ? AND category = 'Portfolio Company'")
  loaded.set(conn, buildNames(people, businesses))
  return loaded.get(conn)
}

// Two words or more (E35): a first name alone, or "Infosys", would blank ordinary text.
export function buildNames(people, businesses = []) {
  const set = new Set(people.filter(Boolean).map(nameKey).filter((key) => key.includes(" ")))
  for (const name of businesses.filter(Boolean)) set.delete(nameKey(name))
  return set
}

// @param patterns [[kind, RegExp]] in the order they are tried
// @returns {{text, hits}}
export function scrubText(text, people, patterns) {
  let hits = 0
  let result = String(text)
  for (const [kind, pattern] of patterns) {
    result = result.replace(pattern, (match) => {
      if (kind === "aadhaar" && !validAadhaar(match)) return match
      hits++
      return `‹${kind.toUpperCase()}›`
    })
  }
  const named = scrubNames(result, people || new Set())
  return { text: named.text, hits: hits + named.hits }
}

// Replaces the longest run of words that is a known name, wherever it starts.
function scrubNames(text, people) {
  if (people.size === 0) return { text, hits: 0 }
  const words = [...text.matchAll(WORD)]
  let result = ""
  let from = 0
  let hits = 0
  for (let i = 0; i < words.length; i++) {
    for (let length = Math.min(MAX_NAME_WORDS, words.length - i); length >= 2; length--) {
      const run = words.slice(i, i + length)
      if (!people.has(run.map(([word]) => word.toLowerCase()).join(" "))) continue
      result += `${text.slice(from, run[0].index)}‹NAME›`
      from = run.at(-1).index + run.at(-1)[0].length
      i += length - 1
      hits++
      break
    }
  }
  return { text: result + text.slice(from), hits }
}

// E76 — bytes are read as the text they are; anything unprintable (another encoding) is hidden.
function bytesAsText(bytes) {
  const text = bytes.toString("utf8")
  return /[\uFFFD\u0000-\u0008\u000B\u000C\u000E-\u001F]/.test(text) ? HIDDEN : text
}

// @param masked {{rows, groups, cuts}} from stand_ins.js
// @returns {{rows, catches: string[]}} catches: columns outside the list's text groups that held a match
export function scrubRows({ rows, groups, cuts }, people, fields) {
  const catches = new Set()
  const scrub = (value, column) => {
    if (Buffer.isBuffer(value)) return scrub(bytesAsText(value), column)
    if (typeof value === "string") {
      // A number is never a personal value here. Stand-ins are read like any text, since a lookup can type
      // a ‹ too (E75); no pattern matches a code.
      if (NUMBER.test(value)) return value
      const group = groups.get(column)
      const { text, hits } = scrubText(value, people, group === "cleaned" ? fields.all : fields.everywhere)
      if (hits && !group) catches.add(column)
      return text
    }
    if (Array.isArray(value)) return value.map((item) => scrub(item, column))
    if (value && typeof value === "object" && !(value instanceof Date)) {
      return Object.fromEntries(Object.entries(value).map(([key, item]) => [key, scrub(item, column)]))
    }
    return value
  }
  // E78 — cut last, so that a name at the cut was seen whole.
  const cut = (value, name) => (!cuts.has(name) || value === null ? value : (typeof value === "string" ? value : JSON.stringify(value)).slice(0, cuts.get(name)))
  return { rows: rows.map((row) => Object.fromEntries(Object.entries(row).map(([name, value]) => [name, cut(scrub(value, name), name)]))), catches: [...catches] }
}

// Aadhaar's last digit is a Verhoeff check digit: nine in ten other 12-digit numbers fail it.
const D = [[0, 1, 2, 3, 4, 5, 6, 7, 8, 9], [1, 2, 3, 4, 0, 6, 7, 8, 9, 5], [2, 3, 4, 0, 1, 7, 8, 9, 5, 6], [3, 4, 0, 1, 2, 8, 9, 5, 6, 7],
  [4, 0, 1, 2, 3, 9, 5, 6, 7, 8], [5, 9, 8, 7, 6, 0, 4, 3, 2, 1], [6, 5, 9, 8, 7, 1, 0, 4, 3, 2], [7, 6, 5, 9, 8, 2, 1, 0, 4, 3],
  [8, 7, 6, 5, 9, 3, 2, 1, 0, 4], [9, 8, 7, 6, 5, 4, 3, 2, 1, 0]]
const P = [[0, 1, 2, 3, 4, 5, 6, 7, 8, 9], [1, 5, 7, 6, 2, 8, 3, 0, 9, 4], [5, 8, 0, 3, 7, 9, 6, 1, 4, 2], [8, 9, 1, 6, 0, 4, 3, 5, 2, 7],
  [9, 4, 5, 3, 1, 2, 6, 8, 7, 0], [4, 2, 8, 6, 5, 7, 3, 9, 0, 1], [2, 7, 9, 3, 8, 0, 6, 4, 1, 5], [7, 0, 4, 6, 9, 1, 3, 2, 5, 8]]
export const validAadhaar = (text) => [...text.replace(/\D/g, "")].reverse().reduce((check, digit, i) => D[check][P[i % 8][Number(digit)]], 0) === 0
