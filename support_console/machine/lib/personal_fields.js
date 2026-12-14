// The personal-fields list the release ships in the code archive (support-console-no-pii card ①), and
// the conversation's "Hide personal data from the AI" choice (card ⑨).
import fs from "node:fs"
import path from "node:path"

// E59, X16 — hidden unless the relay said "0": a missing or unreadable choice can only hide more.
export const hidePii = (env = process.env) => env.SUPPORT_HIDE_PII !== "0"

// @returns the list, or null when the archive has none (X1: every hidden lookup is then refused)
export function loadPersonalFields(codeDir = process.env.SUPPORT_CONSOLE_CODE_DIR) {
  try {
    return compile(JSON.parse(fs.readFileSync(path.join(codeDir, "personal_fields.json"), "utf8")))
  } catch {
    return null
  }
}

// What prepareStatement takes: the list when hidden, undefined (no personal rules) when visible.
export const fieldsForTurn = () => (hidePii() ? loadPersonalFields() : undefined)

// Patterns compiled once, with the same flags as Ruby (SupportConsolePersonalFields#detectors).
export function compile(list) {
  const patterns = (group) => Object.entries(list.detectors[group]).map(([kind, source]) => [kind, new RegExp(source, "gi")])
  return {
    columns: list.columns,
    unlisted: list.unlisted || [],
    replyKeys: new Set(list.reply_keys),
    customKeyPattern: new RegExp(list.custom_field_key_pattern, "i"),
    everywhere: patterns("everywhere"),
    all: [...patterns("everywhere"), ...patterns("text_only")],
  }
}
