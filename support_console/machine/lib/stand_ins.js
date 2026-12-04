// Personal values → stand-ins (support-console-no-pii card ④).
//
//   ‹PAN·a91c0b7e-44d1›   the part before the dash is the same for values that are equal ignoring spaces
//                         and capitals (H9); the whole code is the same only for identical values (H8)
//   ‹IFSC·5d20c1aa-9b7e invalid, 10 characters›   a malformed value says so (E26)
//
// Codes are keyed by the conversation, so they mean nothing anywhere else (E24) and cannot be reversed.
import crypto from "node:crypto"

export const HIDDEN = "‹HIDDEN›"

const digits = (value) => value.replace(/\D/g, "")
// How a value is tidied before comparing: numbers by their digits (a phone without its country code).
const TIDY = { phone: (value) => digits(value).slice(-10), bank: digits }
const FORMATS = {
  pan: /^[A-Z]{5}[0-9]{4}[A-Z]$/i,
  ifsc: /^[A-Z]{4}0[A-Z0-9]{6}$/i,
  email: /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/,
}

// @returns the stand-in for one value; blanks and NULL hide nothing, so they stay (E25)
export function standIn(kind, raw, key = process.env.SUPPORT_PII_KEY) {
  if (raw === null || raw === undefined || raw === "") return raw
  if (!key) throw new Error("personal-data key missing")
  const value = raw instanceof Date ? raw.toISOString().slice(0, 10) : typeof raw === "object" ? JSON.stringify(raw) : String(raw)
  const code = (text, length) => crypto.createHmac("sha256", key).update(text).digest("hex").slice(0, length)
  const tidy = (TIDY[kind] || ((text) => text.trim().replace(/\s+/g, " ").toLowerCase()))(value)
  const malformed = FORMATS[kind] && !FORMATS[kind].test(value.trim()) ? ` invalid, ${value.length} characters` : ""
  return `‹${kind.toUpperCase()}·${code(`${tidy}`, 8)}-${code(`exact:${value}`, 4)}${malformed}›`
}

// Applies each returned column's treatment (personal_use.js).
//
// @param visible {{columns: string[], rows: object[]}} what Claude asked for
// @returns {{rows, maskedCount, groups: Map, cuts: Map}} for the last check: column → "safe" | "cleaned",
//   and column → how many characters of it were asked for
export function maskRows({ columns, rows }, outputs, fields) {
  const treatments = new Map()
  const cuts = new Map()
  const add = (name, column) => {
    addTreatment(treatments, name, column.treatment)
    if (name && column.cut !== undefined) cuts.set(name, column.cut)
  }
  if (outputs.star) {
    // With a *, MySQL decides the columns: match them by name. One name may be several columns.
    for (const column of outputs.columns) if (column.name) add(columns.find((name) => name.toLowerCase() === column.name), column)
  } else {
    // Otherwise they are in the order they were asked for.
    if (columns.length !== outputs.columns.length) throw new Error("Lookup refused (unreadable).")
    columns.forEach((name, i) => add(name, outputs.columns[i]))
  }

  let maskedCount = 0
  const show = (name, value) => {
    const treatment = treatments.get(name)
    if (value === null || value === undefined) return value
    switch (treatment?.t) {
      case "personal": {
        const shown = standIn(treatment.kind, value)
        if (shown !== value) maskedCount++
        return shown
      }
      case "custom":
        return customFields(value, fields)
      // Only a * reaches here with these: named, they are refused.
      case "reply":
      case "never":
        return HIDDEN
      default:
        return value
    }
  }
  const masked = rows.map((row) => Object.fromEntries(Object.entries(row).map(([name, value]) => [name, show(name, value)])))
  const groups = new Map([...treatments].filter(([, t]) => ["safe", "cleaned", "custom"].includes(t.t)).map(([name, t]) => [name, t.t === "safe" ? "safe" : "cleaned"]))
  return { rows: masked, maskedCount, groups, cuts }
}

// Two columns with one name share a cell, so it takes the stricter treatment.
const STRICTNESS = ["neutral", "plain", "safe", "cleaned", "custom", "personal", "reply", "never"]
function addTreatment(treatments, name, treatment) {
  if (!name) return
  const current = treatments.get(name)
  if (!current || STRICTNESS.indexOf(treatment.t) > STRICTNESS.indexOf(current.t)) treatments.set(name, treatment)
}

// json_fields without the values of its personal-looking keys; the keys stay, so Claude knows they exist.
function customFields(value, fields) {
  let data = value
  if (typeof value === "string") {
    try { data = JSON.parse(value) } catch { return HIDDEN }
  }
  if (!data || typeof data !== "object" || Array.isArray(data)) return HIDDEN
  return Object.fromEntries(Object.entries(data).map(([key, item]) => [key, fields.customKeyPattern.test(key) && item ? HIDDEN : item]))
}
