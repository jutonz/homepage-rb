const TEXT_ENTRY = "input, textarea, select, [contenteditable]"
const CTRL_ARROWS = {
  n: "ArrowDown", j: "ArrowDown", p: "ArrowUp", k: "ArrowUp",
}
const CTRL_NAVIGATION_MENU = "[data-ctrl-navigation]:popover-open"

export function shortcutBlocked(event) {
  if (event.defaultPrevented || event.isComposing) return true
  if (document.querySelector("dialog[open]")) return true

  const target = event.target
  return target.closest(TEXT_ENTRY) !== null
}

export function plainKey(event) {
  if (event.metaKey || event.ctrlKey || event.altKey) return null
  return event.key.length === 1 ? event.key.toLowerCase() : event.key
}

export function ctrlArrowKey(event) {
  const ctrlOnly = event.ctrlKey && !event.metaKey && !event.altKey &&
    !event.shiftKey
  return (ctrlOnly && CTRL_ARROWS[event.key]) || null
}

export function inCtrlNavigationMenu(event) {
  return event.target.closest(CTRL_NAVIGATION_MENU) !== null
}
