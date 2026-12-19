module FlashHelpers
  def flash_geometry
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-role=flash]")].map((flash) => {
        const box = flash.getBoundingClientRect()
        const hit = document.elementFromPoint(
          box.left + box.width / 2, box.top + box.height / 2
        )
        return {
          text: flash.textContent,
          top: box.top,
          bottom: box.bottom,
          fromBottom: Math.round(innerHeight - box.bottom),
          left: Math.round(box.left),
          right: Math.round(innerWidth - box.right),
          onTop: flash.contains(hit)
        }
      })
    JS
  end
end
