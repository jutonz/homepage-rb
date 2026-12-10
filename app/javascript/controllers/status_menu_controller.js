import { BaseController } from "controllers/application"

export default class extends BaseController {
  static targets = ["filter", "option"]

  reset() {
    this.filterTarget.value = ""
    this.filter()
  }

  close() {
    this.element.hidePopover()
  }

  filter() {
    const query = this.filterTarget.value.toLowerCase()
    this.optionTargets.forEach((option) => {
      option.hidden = !option.dataset.label.toLowerCase().includes(query)
    })
  }

  navigate(event) {
    const visible = this.optionTargets.filter((option) => !option.hidden)
    const index = visible.indexOf(document.activeElement)

    if (event.metaKey || event.ctrlKey || event.altKey) return

    if (/^[1-6]$/.test(event.key) && this.filterTarget.value === "") {
      this.optionTargets[Number(event.key) - 1].click()
    } else if (event.key === "ArrowDown") {
      event.preventDefault()
      visible[(index + 1) % visible.length]?.focus()
    } else if (event.key === "ArrowUp") {
      event.preventDefault()
      const previous = index === -1 ? visible.length - 1 : index - 1
      visible[(previous + visible.length) % visible.length]?.focus()
    } else if (event.key === "Enter" && event.target === this.filterTarget) {
      event.preventDefault()
      visible[0]?.click()
    }
  }
}
