import { Turbo } from "@hotwired/turbo-rails"
import { refreshPage } from "util/page_refresh"

Turbo.StreamActions.place_card = function () {
  if (!document.getElementById(this.getAttribute("board"))) return

  const column = document.getElementById(this.target)
  const previousId = this.getAttribute("previous-card")
  const previous = previousId && document.getElementById(previousId)
  const placeable =
    column && (!previousId || previous?.parentElement === column)
  if (!placeable) return refreshPage()

  const card = this.templateContent.firstElementChild
  const old = document.getElementById(card.id)
  old?.remove()
  if (previous) previous.after(card)
  else column.prepend(card)
}
