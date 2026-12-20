module PlaywrightHelpers
  def pw = page.driver.with_playwright_page { it }

  def cdp = pw.context.new_cdp_session(pw)

  def box(selector) = pw.locator(selector).first.bounding_box

  def center(box) = [box["x"] + box["width"] / 2, box["y"] + box["height"] / 2]

  def touch(cdp, type, x = nil, y = nil)
    points = x ? [{x:, y:}] : []
    cdp.send_message(
      "Input.dispatchTouchEvent", params: {type:, touchPoints: points}
    )
  end

  def tap_card(selector)
    session = cdp
    x, y = center(box(selector))
    touch(session, "touchStart", x, y)
    touch(session, "touchEnd")
  end

  def count_clicks
    page.execute_script(<<~JS)
      window.releaseClicks = 0
      window.turboClicks = 0
      window.addEventListener("click", () => window.releaseClicks++,
        {capture: true})
      document.addEventListener("turbo:click", () => window.turboClicks++)
    JS
  end

  def click_on_release
    count_clicks
    page.execute_script(<<~JS)
      window.addEventListener("mouseup", (event) => event.target.click(),
        {once: true})
    JS
  end

  def release_clicks = page.evaluate_script("window.releaseClicks")

  def turbo_clicks = page.evaluate_script("window.turboClicks")

  def menu_open?(controller)
    page.evaluate_script(
      "!!document.querySelector('[data-controller=#{controller}]:popover-open')"
    )
  end

  def hold(*modifiers, key, downs: 5)
    modifiers.each { pw.keyboard.down(it) }
    downs.times { pw.keyboard.down(key) }
    pw.keyboard.up(key)
    modifiers.reverse_each { pw.keyboard.up(it) }
  end

  def modifier_key = RUBY_PLATFORM.include?("darwin") ? "Meta" : "Control"
end
