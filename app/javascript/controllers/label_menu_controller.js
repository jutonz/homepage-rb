import { BaseController } from "controllers/application"
import { ctrlArrowKey } from "util/keyboard"

export default class extends BaseController {
  static targets = ["filter", "option", "form", "empty"]

  reset() {
    this.filterTarget.value = ""
    this.filter()
  }

  submit(event) {
    if (event.target.type === "checkbox") this.formTarget.requestSubmit()
  }

  filter() {
    const query = this.filterTarget.value.toLowerCase()
    this.optionTargets.forEach((option) => {
      option.hidden = !option.dataset.label.toLowerCase().includes(query)
    })
    this.emptyTarget.hidden =
      this.visible().length > 0 || this.optionTargets.length === 0
  }

  visible() {
    return this.optionTargets
      .filter((option) => !option.hidden)
      .map((option) => option.querySelector("input"))
  }

  navigate(event) {
    const visible = this.visible()
    const index = visible.indexOf(document.activeElement)
    const key = ctrlArrowKey(event) ?? event.key

    if (key === "ArrowDown") {
      event.preventDefault()
      visible[(index + 1) % visible.length]?.focus()
    } else if (key === "ArrowUp") {
      event.preventDefault()
      const previous = index === -1 ? visible.length - 1 : index - 1
      visible[(previous + visible.length) % visible.length]?.focus()
    } else if (key === "Enter" && event.target === this.filterTarget) {
      event.preventDefault()
      visible[0]?.click()
    }
  }
}
