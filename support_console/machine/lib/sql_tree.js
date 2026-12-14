// Small helpers for reading node-sql-parser's tree, shared by the client-scope rules (sql_rules.js)
// and the personal-field rules (personal_use.js).

// A lookup that may not run; its message is the reason Claude and the lookup record see.
export class Refusal extends Error {}
export const refuse = (reason) => { throw new Refusal(reason) }

// Identifiers come as plain strings, or as {type: "backticks_quote_string", value} once quoted (and the
// rebuilt SQL quotes every one), or {expr: {value}} for some columns. @returns the lowercased name, or ""
export function ident(value) {
  if (value === null || value === undefined) return ""
  if (typeof value === "object") return ident(value.expr ? value.expr.value : value.value)
  return String(value).toLowerCase()
}

// Subquery nodes come wrapped as {tableList, columnList, ast}.
export const unwrap = (node) => (node?.ast ? node.ast : node)

export function functionName(node) {
  const name = node.name?.name ? node.name.name.map((part) => part.value).join(".") : node.name
  return String(name ?? "").toLowerCase()
}
