// Where a lookup may use a personal field, and how each column it returns reaches Claude
// (support-console-no-pii card ③). Runs on the parse tree that is about to execute.
//
// Every expression is given a treatment:
//   plain     — not personal; shown as stored (the last check still reads it)
//   neutral   — NULL, '' or blanks: may stand beside a personal value without revealing it
//   personal  — shown as a stand-in of its kind
//   safe | cleaned — text, shown with personal values blanked
//   custom    — json_fields: shown without its personal-looking keys
//   reply | never  — not readable
// A personal value may be returned whole, compared with another personal value or with blank, counted
// and grouped by. Anything that would reveal it piece by piece, or by guessing, is refused.
// Text (safe, cleaned) may be searched and sorted, but only returned whole: the last check recognises a
// name or an email by reading all of it.
import { refuse, ident, unwrap, functionName } from "./sql_tree.js"

const SEARCH = "personal field used to search"
const TRANSFORMED = "personal field transformed"
const SORTED = "personal field used to sort"
const NOT_READABLE = "text field not readable"
const CUT_UP = "text cut up or converted"

const PLAIN = { t: "plain" }
const NEUTRAL = { t: "neutral" }
// Strictest last, for a name that could be any of several columns.
const ORDER = ["neutral", "plain", "safe", "cleaned", "custom", "personal", "reply", "never"]
const rank = (treatment) => ORDER.indexOf(treatment.t)
const strictest = (list) => list.reduce((a, b) => (rank(b) > rank(a) ? b : a), NEUTRAL)
const unreadable = (treatment) => ["custom", "reply", "never"].includes(treatment.t)
const isText = (treatment) => treatment.t === "safe" || treatment.t === "cleaned"

// Return their arguments' values whole: a stand-in of the result says no more than one of the value.
const WHOLE = new Set(["lower", "upper", "lcase", "ucase", "trim", "ltrim", "rtrim", "coalesce", "ifnull", "concat", "concat_ws", "any_value"])
// Text functions that return a whole value, or only a number about it: no more than LIKE already tells.
const ROW_VALUES = new Set(["first_value", "last_value", "nth_value", "lag", "lead"])
const MEASURES = new Set(["length", "char_length", "character_length", "octet_length", "locate", "instr", "position", "find_in_set", "field",
  "regexp_like", "json_contains"])
// Read a JSON document's shape, never its values.
const JSON_SHAPE = new Set(["json_keys", "json_length", "json_valid", "json_contains_path", "json_type"])
// Encode text so that the last check could not recognise a personal value in it.
const ENCODERS = new Set(["hex", "unhex", "to_base64", "reverse", "ascii", "ord", "bin", "conv", "compress", "quote", "insert", "replace",
  "translate", "soundex", "md5", "sha", "sha1", "sha2", "crc32", "aes_encrypt", "char", "weight_string", "make_set", "export_set", "elt"])
const EQUALITY = new Set(["=", "<>", "!=", "<=>"])
const SEARCHES = new Set(["LIKE", "NOT LIKE", "REGEXP", "NOT REGEXP", "RLIKE", "NOT RLIKE", "BETWEEN", "NOT BETWEEN", "<", ">", "<=", ">="])

// @param ast    a checked SELECT (node-sql-parser)
// @param fields the personal-fields list (personal_fields.js)
// @returns {{columns: [{name, treatment}], star: boolean}} the returned columns, in order
// @throws Refusal
export function personalUse(ast, fields) {
  // E78 — LEFT(text, n) in a plain outer SELECT: read whole, and cut once the last check has seen all of it.
  const plain = !ast._next && !ast.distinct && !ast.groupby && !ast.having
  return select(ast, { fields, scopes: [], ctes: new Map(), cuttable: new Set(plain ? ast.columns : []) })
}

// @returns {{expr, length}|null} the column and length of a LEFT(column, n)
function leftOf(expr) {
  const [column, length] = expr.type === "function" && functionName(expr) === "left" ? expr.args.value : []
  return column?.type === "column_ref" && length?.type === "number" ? { expr: column, length: length.value } : null
}

// One SELECT with its UNION arms. ctx: {fields, scopes (innermost first), ctes: name → returned columns}
function select(ast, ctx) {
  const ctes = new Map(ctx.ctes)
  for (const cte of ast.with || []) {
    const returned = select(unwrap(cte.stmt), { fields: ctx.fields, scopes: [], ctes })
    // WITH c(x, y) AS … renames by position, which a * would hide.
    if (cte.columns?.length && returned.star) refuse("unreadable")
    const columns = cte.columns?.length ? returned.columns.map((column, i) => ({ ...column, name: ident(cte.columns[i]?.column) })) : returned.columns
    ctes.set(ident(cte.name), { ...returned, columns })
  }

  const parts = []
  for (let part = ast; part; part = part._next) parts.push(part)
  const single = parts.length === 1
  // E79 — an arm in brackets has an ORDER BY of its own.
  const arms = parts.map((part) => arm(part, { ...ctx, ctes }, single || part.parentheses_symbol))
  const combined = single ? arms[0] : union(arms)

  // The ORDER BY of the combined rows sorts them by their names. The parser keeps it in _orderby after a
  // bracketed arm, and on the last arm otherwise.
  const last = parts.at(-1)
  const whole = [...parts.flatMap((part) => part._orderby || []), ...(single || last.parentheses_symbol ? [] : last.orderby || [])]
  for (const item of whole) sorted(item.expr, { ...ctx, ctes, scopes: [], outputs: combined })
  return combined
}

// E18–E20 — each UNION column is the mix of its arms'. A personal value never shares a column with
// anything else: a typed guess beside it would get the same code when it is right.
function union(arms) {
  if (arms.some((a) => a.star)) {
    if (arms.some((a) => a.columns.some((c) => c.treatment.t === "personal" || unreadable(c.treatment)))) refuse("list the columns you need")
    return { star: true, columns: arms.flatMap((a) => a.columns) }
  }
  return { star: false, columns: arms[0].columns.map((column, i) => ({ name: column.name, treatment: mix(arms.map((a) => a.columns[i]?.treatment ?? PLAIN)) })) }
}

// @param ownOrder whether its ORDER BY sorts its own rows, not a UNION's
function arm(node, outer, ownOrder) {
  const items = (node.from || []).map((item) => source(item, outer))
  const ctx = { ...outer, scopes: [items, ...outer.scopes] }

  // Conditions first, then what is returned.
  for (const item of node.from || []) {
    if (item.on) condition(item.on, ctx)
    // USING (email) compares two columns that are not named separately: ask for ON instead.
    for (const name of item.using || []) if (lookup({ column: name }, ctx).t === "personal") refuse(SEARCH)
  }
  if (node.where) condition(node.where, ctx)

  const columns = []
  let star = false
  for (const column of node.columns) {
    const { expr, as } = column
    const left = ctx.cuttable?.has(column) ? leftOf(expr) : null
    const whole = left && value(left.expr, ctx)
    if (whole && isText(whole)) {
      // The statement that runs reads the column whole, under the name MySQL would have given it.
      Object.assign(column, { expr: left.expr, as: as ?? `LEFT(${ident(left.expr.column)}, ${left.length})` })
      columns.push({ name: ident(column.as), treatment: whole, cut: left.length })
    } else if (expr.type === "column_ref" && ident(expr.column) === "*") {
      star = true
      const covered = expr.table ? items.filter((item) => item.alias === ident(expr.table)) : items
      for (const item of covered) columns.push(...starColumns(item, ctx.fields))
    } else {
      const treatment = value(expr, ctx)
      // X6 — asked for by name: say so, so Claude picks a column it can read.
      if (treatment.t === "reply" || treatment.t === "never") refuse(NOT_READABLE)
      columns.push({ name: as ? ident(as) : expr.type === "column_ref" ? ident(expr.column) : null, treatment })
    }
  }
  // With a * the columns are matched by name, so a personal one must have a name.
  if (star && columns.some((c) => c.name === null && c.treatment.t !== "plain")) refuse("list the columns you need")

  const outputs = { columns, star }
  const after = { ...ctx, outputs }
  // Grouping by a personal field is fine (H3): its code stands for the group.
  for (const expr of node.groupby?.columns || []) value(expr, after)
  if (node.having) condition(node.having, after)
  if (ownOrder) for (const item of node.orderby || []) sorted(item.expr, after)
  for (const named of node.window?.expr || []) overClause(named, ctx)
  return outputs
}

// One FROM entry: a table of the schema, or a CTE / derived table with its own returned columns.
function source(item, ctx) {
  if (item.expr) return { alias: ident(item.as), returned: select(unwrap(item.expr), { ...ctx, outputs: null }) }
  const table = ident(item.table)
  const alias = ident(item.as) || table
  return !item.db && ctx.ctes.has(table) ? { alias, returned: ctx.ctes.get(table) } : { alias, table }
}

const starColumns = (item, fields) => item.returned
  ? item.returned.columns
  : Object.entries(fields.columns[item.table] || {}).map(([name, entry]) => ({ name, treatment: parse(entry) }))

// "personal:pan", "text:cleaned", "json:custom" → a treatment
function parse(entry) {
  const [group, detail] = entry.split(":")
  return group === "personal" ? { t: "personal", kind: detail } : { t: detail }
}

// What a column reference holds. Unqualified names that could be several columns take the strictest.
function lookup(ref, ctx) {
  const name = ident(ref.column)
  const alias = ident(ref.table)
  const found = []
  let known = false
  for (const items of ctx.scopes) {
    for (const item of items) {
      if (alias && item.alias !== alias) continue
      if (item.table) {
        known = true
        const entry = ctx.fields.columns[item.table]?.[name]
        if (entry) found.push(parse(entry))
        continue
      }
      const matches = item.returned.columns.filter((column) => column.name === name)
      if (matches.length || item.returned.star) known = true
      found.push(...matches.map((column) => column.treatment))
    }
    if (alias && known) break
  }
  // GROUP BY, HAVING and ORDER BY may use a returned column's name.
  if (!alias && ctx.outputs) {
    const named = ctx.outputs.columns.filter((column) => column.name === name)
    if (named.length) known = true
    found.push(...named.map((column) => column.treatment))
  }
  // X5 — a column nothing returns: its source cannot be traced.
  if (!known) refuse("unreadable")
  return strictest([PLAIN, ...found])
}

// A value made of several values: personal only when all of it is (E13).
function mix(treatments) {
  const values = treatments.filter((treatment) => treatment.t !== "neutral")
  if (values.length === 0) return NEUTRAL
  const personal = values.filter((treatment) => treatment.t === "personal")
  if (personal.length === 0) return strictest(values)
  if (personal.length !== values.length) refuse(TRANSFORMED)
  return personal[0]
}

// The treatment of an expression's value.
function value(node, ctx) {
  if (!node) return NEUTRAL
  if (node.ast || node.type === "select") return mix(select(unwrap(node), { ...ctx, outputs: null }).columns.map((column) => column.treatment))

  switch (node.type) {
    case "null":
      return NEUTRAL
    case "single_quote_string":
    case "double_quote_string":
    case "string":
      return String(node.value).trim() === "" ? NEUTRAL : PLAIN
    case "column_ref":
      return lookup(node, ctx)
    case "aggr_func":
      return aggregate(node, ctx)
    case "function":
      return call(node, ctx)
    case "case":
      return caseOf(node, ctx)
    case "binary_expr":
      if (node.operator === "->" || node.operator === "->>") return jsonValue(node.left, node.right, ctx)
      if (EQUALITY.has(node.operator) || SEARCHES.has(node.operator) || /^(AND|OR|XOR|&&|\|\||IS|IS NOT|IN|NOT IN)$/.test(node.operator)) {
        condition(node, ctx)
        return PLAIN
      }
      return transformed([node.left, node.right], ctx)
    case "fulltext_search":
      for (const column of node.columns) if (["personal", "custom", "reply", "never"].includes(lookup(column, ctx).t)) refuse(SEARCH)
      return PLAIN
    default:
      return transformed(children(node), ctx)
  }
}

const children = (node) => Object.values(node).flat().filter((child) => child && typeof child === "object")

// Values that are not personal and can be read.
function readable(nodes, ctx) {
  const treatments = nodes.map((node) => value(node, ctx))
  if (treatments.some((treatment) => treatment.t === "personal")) refuse(TRANSFORMED)
  if (treatments.some(unreadable)) refuse(NOT_READABLE)
  return strictest([PLAIN, ...treatments])
}

// E77 — anything else computed from values: never from text either, which could come back in pieces, as
// bytes or as a number, where the last check would not recognise a personal value.
function transformed(nodes, ctx) {
  const treatment = readable(nodes, ctx)
  return isText(treatment) ? refuse(CUT_UP) : treatment
}

// E83 — text may only be joined to a typed separator: "x" or an id right against a name would hide it from
// the last check.
const separates = (node, edge) => ["single_quote_string", "double_quote_string", "string"].includes(node?.type) && edge.test(node.value)
const STARTS_APART = /^[^\p{L}\p{M}\p{N}_.]/u
const ENDS_APART = /[^\p{L}\p{M}\p{N}_.]$/u
const keepsApart = (node) => separates(node, STARTS_APART) && separates(node, ENDS_APART)

// Does this function return its text arguments whole and apart?
function returnsWhole(name, args, treatments) {
  if (name === "concat") {
    return treatments.every((treatment, i) => !isText(treatment) ||
      ((i === 0 || separates(args[i - 1], ENDS_APART)) && (i === args.length - 1 || separates(args[i + 1], STARTS_APART))))
  }
  if (name === "concat_ws") return keepsApart(args[0])
  // TRIM(LEADING 'Anil' FROM …) takes letters off.
  return !name.endsWith("trim") || args.length === 1
}

function aggregate(node, ctx) {
  overClause(node.over, ctx)
  const expr = node.args?.expr
  const name = functionName(node)
  // Counting says how many, not which (H4) — of an unreadable field too.
  if (name === "count") {
    if (expr?.type !== "star") value(expr, ctx)
    return PLAIN
  }
  for (const item of node.args?.orderby || []) sorted(item.expr, ctx)
  if ((name === "min" || name === "max") && expr) {
    const treatment = value(expr, ctx)
    // E23 — the first of two values says which comes first; ANY_VALUE gives one without sorting.
    if (treatment.t === "personal") refuse(SORTED)
    return unreadable(treatment) ? refuse(NOT_READABLE) : treatment
  }
  if (name === "group_concat" && expr && (!node.args.separator || keepsApart(node.args.separator.value))) return readable([expr], ctx)
  // E16 — the rest
  return expr ? transformed([expr], ctx) : PLAIN
}

function call(node, ctx) {
  overClause(node.over, ctx)
  const name = functionName(node)
  const args = node.args?.value ? [node.args.value].flat() : []
  if (ENCODERS.has(name)) refuse(TRANSFORMED)
  if (name === "json_extract" || name === "json_value") return args.slice(1).map((key) => jsonValue(args[0], key, ctx)).reduce((a, b) => strictest([a, b]), PLAIN)
  if (name === "json_unquote" && args.length === 1) return value(args[0], ctx)
  if (name === "isnull") {
    args.forEach((arg) => value(arg, ctx))
    return PLAIN
  }
  if (JSON_SHAPE.has(name)) {
    // E80 — JSON_VALID(pan) says whether it is a number.
    if (args.some((arg) => value(arg, ctx).t === "personal")) refuse(TRANSFORMED)
    return PLAIN
  }
  if (ROW_VALUES.has(name)) return readable(args, ctx)
  if (MEASURES.has(name)) {
    readable(args, ctx)
    return PLAIN
  }
  if (name === "exists") {
    // Only whether a row is there.
    for (const arg of args) select(unwrap(arg), { ...ctx, outputs: null })
    return PLAIN
  }
  if (name === "if") {
    condition(args[0], ctx)
    return mix(args.slice(1).map((arg) => value(arg, ctx)))
  }
  if (name === "nullif") {
    compare(args[0], args[1], ctx)
    return value(args[0], ctx)
  }
  if (WHOLE.has(name)) {
    const treatments = args.map((arg) => value(arg, ctx))
    if (treatments.some(unreadable)) refuse(NOT_READABLE)
    if (treatments.some(isText) && !returnsWhole(name, args, treatments)) refuse(CUT_UP)
    return mix(treatments)
  }
  return transformed(args, ctx)
}

function caseOf(node, ctx) {
  const results = node.args.map((part) => {
    if (part.cond) node.expr ? compare(node.expr, part.cond, ctx) : condition(part.cond, ctx)
    return value(part.result, ctx)
  })
  return mix(results)
}

// H11, E27, X7, X8 — one key of a JSON column: listed keys of a provider reply, harmless keys of json_fields.
function jsonValue(document, key, ctx) {
  const treatment = value(document, ctx)
  if (treatment.t === "never") refuse(NOT_READABLE)
  if (treatment.t !== "reply" && treatment.t !== "custom") return treatment.t === "personal" ? refuse(TRANSFORMED) : treatment

  const name = /^\$\.(?:"([^"]+)"|(\w+))$/.exec(String(key?.value ?? ""))
  const field = name?.[1] ?? name?.[2]
  const readable = field && (treatment.t === "reply" ? ctx.fields.replyKeys.has(field) : !ctx.fields.customKeyPattern.test(field))
  return readable ? { t: "cleaned" } : refuse(NOT_READABLE)
}

// A condition: what it compares must not give a personal value away.
function condition(node, ctx) {
  if (node?.type === "binary_expr") {
    const { operator, left, right } = node
    if (/^(AND|OR|XOR|&&|\|\|)$/.test(operator)) {
      condition(left, ctx)
      condition(right, ctx)
      return
    }
    if (EQUALITY.has(operator) || operator === "IS" || operator === "IS NOT") return compare(left, right, ctx)
    if (operator === "IN" || operator === "NOT IN") {
      for (const option of right?.type === "expr_list" ? right.value : [right]) compare(left, option, ctx)
      return
    }
    if (SEARCHES.has(operator)) {
      const sides = [left, ...(right?.type === "expr_list" ? right.value : [right])].map((side) => value(side, ctx))
      if (sides.some((side) => side.t === "personal")) refuse(SEARCH)
      if (sides.some(unreadable)) refuse(NOT_READABLE)
      return
    }
  }
  if (node?.type === "unary_expr" && /^(NOT|!)$/i.test(node.operator)) return condition(node.expr, ctx)
  // E80 — on its own (WHERE pan), a value is true when it starts with a number other than 0.
  const treatment = value(node, ctx)
  if (treatment.t === "personal") refuse(SEARCH)
  if (unreadable(treatment)) refuse(NOT_READABLE)
}

// E10, E63 — a personal value is only compared with another personal value, or with blank.
function compare(left, right, ctx) {
  const [a, b] = [value(left, ctx), value(right, ctx)]
  if (a.t === "neutral" || b.t === "neutral") return
  if ((a.t === "personal") !== (b.t === "personal")) refuse(SEARCH)
  if (unreadable(a) || unreadable(b)) refuse(NOT_READABLE)
}

// E17 — sorting puts names in order, which places each one between its neighbours.
function sorted(expr, ctx) {
  const position = expr?.type === "number" ? ctx.outputs?.columns[expr.value - 1]?.treatment : null
  // A position after a * cannot be counted, so every returned column must be sortable.
  const treatments = expr?.type === "number" && ctx.outputs?.star ? ctx.outputs.columns.map((column) => column.treatment) : [position ?? value(expr, ctx)]
  if (treatments.some((treatment) => treatment.t === "personal" || unreadable(treatment))) refuse(SORTED)
}

// E64 — RANK() OVER (ORDER BY …) sorts too.
function overClause(over, ctx) {
  const spec = over?.as_window_specification?.window_specification
  if (!spec) return
  for (const part of spec.partitionby || []) value(part.expr, ctx)
  for (const item of spec.orderby || []) sorted(item.expr, { ...ctx, outputs: null })
}
