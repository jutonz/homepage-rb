import { Turbo } from "@hotwired/turbo-rails"
import { refreshPage } from "util/page_refresh"

function panelIds(action) {
  return action.getAttribute("panels").split(" ")
}

function syncPanel(board, panelId, panel) {
  const old = document.getElementById(panelId)
  if (!panel) old?.remove()
  else if (old) Turbo.morphElements(old, panel)
  else board.append(panel)
}

function syncPanels(board, ids, template) {
  ids.forEach((id) => syncPanel(board, id, template.getElementById(id)))
}

function loaderId(column) {
  return `${column.id}_more`
}

function dropCard(action) {
  const card = action.templateContent.firstElementChild
  document.getElementById(card.id)?.remove()
  panelIds(action).forEach((id) => document.getElementById(id)?.remove())
}

function reanchorPanel(panelId, card) {
  const panel = document.getElementById(panelId)
  const trigger = card.querySelector(`[data-card-panel-id-param="${panelId}"]`)
  if (!panel || !trigger) return

  panel.hidePopover()
  panel.showPopover({ source: trigger })
}

Turbo.StreamActions.place_card = function () {
  const board = document.getElementById(this.getAttribute("board"))
  if (!board) return

  const column = document.getElementById(this.target)
  const previousId = this.getAttribute("previous-card")
  const previous = previousId && document.getElementById(previousId)
  const placeable =
    column && (!previousId || previous?.parentElement === column)
  if (!placeable) {
    if (!column || !document.getElementById(loaderId(column))) {
      return refreshPage()
    }
    return dropCard(this)
  }

  const template = this.templateContent
  const card = template.firstElementChild
  const ids = panelIds(this)
  const open = ids.filter((id) =>
    document.getElementById(id)?.matches(":popover-open"),
  )
  const old = document.getElementById(card.id)
  old?.remove()
  if (previous) previous.after(card)
  else column.prepend(card)
  syncPanels(board, ids, template)
  open.forEach((id) => reanchorPanel(id, card))
}

Turbo.StreamActions.update_card = function () {
  const board = document.getElementById(this.getAttribute("board"))
  const card = document.getElementById(this.target)
  if (!board || !card) return

  const template = this.templateContent
  Turbo.morphElements(card, template.firstElementChild)
  syncPanels(board, panelIds(this), template)
}

Turbo.StreamActions.append_board_page = function () {
  const board = document.getElementById(this.getAttribute("board"))
  const column = document.getElementById(this.target)
  const loader = document.getElementById(loaderId(column))
  let next = null
  for (const element of [...this.templateContent.children]) {
    if (element.matches("turbo-frame")) next = element
    else if (document.getElementById(element.id)) continue
    else if (element.matches("[data-role=issue]")) column.append(element)
    else board.append(element)
  }
  if (next) loader?.replaceWith(next)
  else loader?.remove()
}
