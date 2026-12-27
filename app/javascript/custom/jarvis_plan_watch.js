// The Jarvis plans this page has seen start. The card and the passkey popup are separate controllers, and both must know which plans to tell
// Jarvis about when they end; each plan is told once, however often its card is redrawn.
const watched = new Set()
const announced = new Set()

export function watchPlan(id) { watched.add(String(id)) }

export function announcePlan(id, text) {
  const key = String(id)
  if (!text || !watched.has(key) || announced.has(key)) return
  announced.add(key)
  // An open Jarvis panel listens for this and tells the model "Plan update: ..."
  window.dispatchEvent(new CustomEvent("outbox:outcome", { detail: { source: "Plan", text } }))
}
