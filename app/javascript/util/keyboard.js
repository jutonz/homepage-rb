const TEXT_ENTRY = "input, textarea, select, [contenteditable]"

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
