module ThemeHelpers
  SLATE_900 = "var(--color-slate-900)"
  WHITE = "var(--color-white)"

  def os_color_scheme(scheme)
    pw.emulate_media(colorScheme: scheme)
  end

  def resolved_color(css_value)
    page.evaluate_script(<<~JS)
      (() => {
        const probe = document.createElement("div")
        probe.style.backgroundColor = "#{css_value}"
        document.body.appendChild(probe)
        const color = getComputedStyle(probe).backgroundColor
        probe.remove()
        return color
      })()
    JS
  end

  def contrast_ratios(foregrounds, backgrounds)
    page.evaluate_script(<<~JS)
      (() => {
        const probe = document.createElement("div")
        document.body.appendChild(probe)
        const canvas = document.createElement("canvas")
        canvas.width = canvas.height = 1
        const context = canvas.getContext("2d", {willReadFrequently: true})
        const luminance = (token) => {
          probe.style.color = `var(--color-${token})`
          context.clearRect(0, 0, 1, 1)
          context.fillStyle = getComputedStyle(probe).color
          context.fillRect(0, 0, 1, 1)
          const [r, g, b] = context.getImageData(0, 0, 1, 1).data
          const [lr, lg, lb] = [r, g, b].map((channel) => {
            const c = channel / 255
            return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4
          })
          return 0.2126 * lr + 0.7152 * lg + 0.0722 * lb
        }
        const ratios = {}
        for (const fg of #{foregrounds.to_json}) {
          for (const bg of #{backgrounds.to_json}) {
            const [high, low] = [luminance(fg), luminance(bg)].sort().reverse()
            ratios[`${fg} on ${bg}`] = (high + 0.05) / (low + 0.05)
          }
        }
        probe.remove()
        return ratios
      })()
    JS
  end

  def element_contrast_ratios(selector)
    page.evaluate_script(<<~JS)
      (() => {
        const canvas = document.createElement("canvas")
        canvas.width = canvas.height = 1
        const context = canvas.getContext("2d", {willReadFrequently: true})
        const luminance = (css) => {
          context.clearRect(0, 0, 1, 1)
          context.fillStyle = css
          context.fillRect(0, 0, 1, 1)
          const [r, g, b] = context.getImageData(0, 0, 1, 1).data
          const [lr, lg, lb] = [r, g, b].map((channel) => {
            const c = channel / 255
            return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4
          })
          return 0.2126 * lr + 0.7152 * lg + 0.0722 * lb
        }
        const ratios = {}
        for (const element of document.querySelectorAll(#{selector.to_json})) {
          const style = getComputedStyle(element)
          const [high, low] = [
            luminance(style.color), luminance(style.backgroundColor)
          ].sort().reverse()
          ratios[element.textContent.trim()] = (high + 0.05) / (low + 0.05)
        }
        return ratios
      })()
    JS
  end

  def body_background
    page.evaluate_script(
      "getComputedStyle(document.body).backgroundColor"
    )
  end

  def color_schemes
    page.evaluate_script(<<~JS)
      [document.documentElement, document.body].map(
        (el) => getComputedStyle(el).colorScheme
      )
    JS
  end

  def expect_dark_page
    expect(body_background).to eq(resolved_color(SLATE_900))
  end

  def expect_light_page
    expect(body_background).to eq(resolved_color(WHITE))
  end
end
