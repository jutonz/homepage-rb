module KeydownHelpers
  def record_keydowns
    page.execute_script(<<~JS)
      window.__keydowns = []
      window.__errors = []
      window.addEventListener("keydown", (event) => {
        const modifiers = ["ctrl", "meta", "alt", "shift"]
          .filter((name) => event[`${name}Key`]).join("+")
        window.__keydowns.push([event.key, modifiers, event.defaultPrevented])
      })
      const consoleError = console.error
      console.error = (...args) => {
        window.__errors.push(args.map(String).join(" "))
        consoleError(...args)
      }
    JS
  end

  def keydowns_for(*keys)
    page.evaluate_script("window.__keydowns").select { keys.include?(it[0]) }
  end

  def page_errors
    page.evaluate_script("window.__errors")
  end

  def press_ignored_combos(key)
    page.send_keys([:meta, key], [:alt, key])
    page.send_keys([:control, :meta, key], [:control, :alt, key])
    page.execute_script(<<~JS)
      document.activeElement.dispatchEvent(new KeyboardEvent("keydown",
        {key: "#{key}", ctrlKey: true, shiftKey: true, bubbles: true}))
      document.activeElement.dispatchEvent(new KeyboardEvent("keydown",
        {key: "#{key.upcase}", ctrlKey: true, bubbles: true}))
    JS
  end

  def dispatch_ctrl_uppercase
    page.execute_script(<<~JS)
      for (const key of ["N", "P", "J", "K"]) {
        document.activeElement.dispatchEvent(new KeyboardEvent("keydown",
          {key, ctrlKey: true, bubbles: true, cancelable: true}))
      }
    JS
  end

  def expect_ignored_keydowns(key)
    expect(keydowns_for(key)).to eq(
      [
        [key, "meta", false], [key, "alt", false],
        [key, "ctrl+meta", false], [key, "ctrl+alt", false],
        [key, "ctrl+shift", false]
      ]
    )
    expect(keydowns_for(key.upcase)).to eq([[key.upcase, "ctrl", false]])
  end
end
