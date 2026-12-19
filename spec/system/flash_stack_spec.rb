require "rails_helper"

RSpec.describe "Flash stack", :js, type: :system do
  def sign_in_and_visit(path)
    user = create(:user)
    login_as(user)
    visit(path)
    wait_for_stimulus("flash-stack")
    user
  end

  def freeze_clock
    playwright.clock.install
    playwright.clock.pause_at(Time.now + 60)
  end

  def fake_clock = playwright.clock.install

  def show(detail)
    page.execute_script(
      "window.dispatchEvent(new CustomEvent('flash:show', " \
      "{detail: #{detail.to_json}}))"
    )
  end

  def show_bare
    page.execute_script("window.dispatchEvent(new CustomEvent('flash:show'))")
  end

  def flashes
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll(
        "[data-role=flash-stack] [data-role=flash]"
      )].map((flash) => ({
          type: flash.dataset.flashType,
          text: flash.textContent,
          origin: flash.dataset.flashOrigin || "server",
          region: flash.closest("[role]").getAttribute("role"),
          controller: flash.dataset.controller,
          delay: flash.dataset.flashDelayValue,
          role: flash.dataset.role,
          children: flash.children.length,
          classes: flash.className.split(" ")
        }))
    JS
  end

  def summary
    flashes.map { it.values_at("origin", "region", "type", "text") }
  end

  def record_renders
    page.execute_script(<<~JS)
      window.__renders = []
      document.addEventListener("turbo:render", (event) => {
        window.__renders.push(event.detail.renderMethod)
      })
    JS
  end

  def settled_renders(count)
    deadline = Time.current + 5
    value = page.evaluate_script("window.__renders")
    until value.size >= count || Time.current > deadline
      sleep(0.05)
      value = page.evaluate_script("window.__renders")
    end
    value
  end

  def mark_client_flash(text)
    page.execute_script(<<~JS)
      const flash = [...document.querySelectorAll("[data-flash-origin=client]")]
        .find((node) => node.textContent === #{text.to_json})
      window.__kept = window.__kept || {}
      window.__kept[#{text.to_json}] = flash
      flash.dataset.marker = "kept"
    JS
  end

  def kept_flash_connected?(text)
    page.evaluate_script(
      "window.__kept[#{text.to_json}].isConnected && " \
        "window.__kept[#{text.to_json}].dataset.marker === 'kept'"
    )
  end

  def stamp_shown_at
    page.execute_script("window.__shownAt = Date.now()")
  end

  def run_to_original_mark
    remaining = page.evaluate_script(
      "window.__shownAt + #{FlashComponent::DISMISS_DELAY_MS} - Date.now()"
    )
    playwright.clock.run_for([remaining, 0].max + 100)
  end

  def keep_flash_then_submit_empty_form
    wait_for_stimulus("flash-stack")
    show({type: "notice", text: "kept"})
    expect(page).to have_css("[data-flash-origin=client]", text: "kept")
    mark_client_flash("kept")
    record_renders

    click_button("Add Images")
  end

  def expect_alert_beside_kept_flash
    expect(page).to have_css("[role=alert] [data-flash-type=alert]")
    expect(settled_renders(1)).to eq(["morph"])
    expect(kept_flash_connected?("kept")).to be(true)
    expect(flashes.map { it["origin"] }).to match_array(%w[client server])
    expect(flashes.find { it["origin"] == "server" }["region"]).to eq("alert")
  end

  def save_theme
    choose("Dark")
    click_button("Save theme")
  end

  it "shows a Flash for each event in the region for its type" do
    freeze_clock
    sign_in_and_visit(settings_path)

    %w[notice success warning alert error].each do |type|
      show({type:, text: "T #{type}"})
    end
    show({type: "bogus", text: "unknown"})
    show({text: "missing type"})
    show({type: "notice", text: "<b>&\""})

    expect(page).to have_css("[data-role=flash]", count: 8)
    expect(summary).to eq(
      [
        ["client", "status", "notice", "T notice"],
        ["client", "status", "success", "T success"],
        ["client", "status", "warning", "T warning"],
        ["client", "status", "notice", "unknown"],
        ["client", "status", "notice", "missing type"],
        ["client", "status", "notice", "<b>&\""],
        ["client", "alert", "alert", "T alert"],
        ["client", "alert", "error", "T error"]
      ]
    )
    colors = flashes.to_h { [it["text"], it["classes"]] }
    expect(colors["T notice"]).to include("border-sky-500", "bg-sky-50")
    expect(colors["T success"]).to include(
      "border-emerald-500", "bg-emerald-50"
    )
    expect(colors["T warning"]).to include("border-amber-500", "bg-amber-50")
    expect(colors["T alert"]).to include("border-rose-500", "bg-rose-50")
    expect(colors["T error"]).to include("border-rose-500", "bg-rose-50")
    expect(colors["unknown"]).to include("border-sky-500")
    expect(colors["missing type"]).to include("border-sky-500")
    expect(flashes.map { it["children"] }).to all(eq(0))
    expect(flashes.map { it.values_at("role", "controller", "delay") }.uniq)
      .to eq([["flash", "flash", "5000"]])
  end

  it "ignores blank events, then keeps and dismisses six Flashes" do
    freeze_clock
    sign_in_and_visit(settings_path)

    show({type: "alert", text: ""})
    show({type: "alert"})
    show({type: "alert", text: "   "})
    show({type: "alert", text: nil})
    show_bare
    show({type: "notice", text: "after blanks"})

    expect(page).to have_css("[data-role=flash]", text: "after blanks")
    expect(summary).to eq([["client", "status", "notice", "after blanks"]])

    %w[alert success warning error notice].each_with_index do |type, i|
      show({type:, text: "F#{i}"})
    end
    expect(page).to have_css("[data-role=flash]", count: 6)
    page.find("[data-role=flash]", text: "after blanks").click
    page.find("[data-role=flash]", text: "F0").click

    expect(flash_geometry.map { it["onTop"] }).to eq([true] * 6)
    expect(page).to have_css("[data-role=flash]", count: 6)
    playwright.clock.run_for(FlashComponent::DISMISS_DELAY_MS - 1)
    expect(page).to have_css("[data-role=flash]", count: 6)
    playwright.clock.run_for(1)
    expect(page).to have_no_css("[data-role=flash]")
  end

  it "keeps the stack position, insets and gaps at both widths" do
    freeze_clock
    sign_in_and_visit(settings_path)
    pw.set_viewport_size(width: 1400, height: 900)

    show({type: "notice", text: "one"})
    expect(page).to have_css("[data-role=flash]", count: 1)
    first = flash_geometry
    expect(first.map { it.values_at("fromBottom", "left", "right") }).to eq(
      [[80, 40, 40]]
    )

    show({type: "notice", text: "two"})
    show({type: "alert", text: "three"})
    expect(page).to have_css("[data-role=flash]", count: 3)
    tops = flash_geometry
    expect(tops.map { it["fromBottom"] }.last).to eq(80)
    gaps = tops.each_cons(2).map { |above, below|
      below["top"] - above["bottom"]
    }
    expect(gaps).to eq([12, 12])

    pw.set_viewport_size(width: 390, height: 900)

    narrow = flash_geometry
    expect(narrow.map { it.values_at("left", "right") }.uniq).to eq(
      [[16, 16]]
    )
    expect(narrow.last["fromBottom"]).to eq(80)
  end

  it "stacks a Flash from the browser under a Flash from the server" do
    fake_clock
    sign_in_and_visit(settings_path)
    save_theme
    expect(page).to have_css("[data-role=flash]", text: "Theme saved.")

    show({type: "notice", text: "browser notice"})
    show({type: "alert", text: "browser alert"})

    expect(page).to have_css("[data-role=flash]", count: 3)
    expect(summary).to eq(
      [
        ["server", "status", "notice", "Theme saved."],
        ["client", "status", "notice", "browser notice"],
        ["client", "alert", "alert", "browser alert"]
      ]
    )
    stacked = flash_geometry
    expect(stacked.map { it["onTop"] }).to eq([true] * 3)
    gaps = stacked.each_cons(2).map { |above, below|
      below["top"] - above["bottom"]
    }
    expect(gaps).to eq([12, 12])
    page.find("[data-role=flash]", text: "Theme saved.").click
    expect(page).to have_css("[data-role=flash]", count: 3)
  end

  it "shows a Flash dispatched from inside an open dialog" do
    user = create(:user)
    project = create(:issues_project, user:, key: "D")
    login_as(user)
    visit(project_path(project))
    wait_for_stimulus("flash-stack")
    open_palette
    page.execute_script(<<~JS)
      const dialog = document.querySelector("dialog[open]")
      window.Stimulus
        .getControllerForElementAndIdentifier(dialog, "command-palette")
        .dispatch("show", {
          target: window, prefix: "flash",
          detail: {type: "error", text: "from dialog"}
        })
    JS

    expect(page).to have_css("[data-role=flash]", text: "from dialog")
    expect(page).to have_css("dialog[open][aria-label='Command palette']")
  end

  it "keeps a Flash through a page refresh and dismisses it on time" do
    fake_clock
    sign_in_and_visit(settings_path)
    show({type: "notice", text: "kept"})
    stamp_shown_at
    expect(page).to have_css("[data-flash-origin=client]", text: "kept")
    mark_client_flash("kept")
    playwright.clock.run_for(3000)
    record_renders

    page.execute_script("Turbo.visit(location.href, {action: 'replace'})")
    expect(settled_renders(1)).to eq(["morph"])
    expect(kept_flash_connected?("kept")).to be(true)

    page.execute_script("Turbo.session.refresh(document.baseURI)")
    expect(settled_renders(2)).to eq(%w[morph morph])
    expect(kept_flash_connected?("kept")).to be(true)
    expect(page).to have_css("[data-flash-origin=client]", text: "kept")

    run_to_original_mark
    expect(page).to have_no_css("[data-flash-origin=client]", wait: 0.5)
  end

  it "shows a server Flash above kept Flashes after a redirect" do
    fake_clock
    sign_in_and_visit(settings_path)
    show({type: "notice", text: "kept one"})
    show({type: "notice", text: "kept two"})
    stamp_shown_at
    expect(page).to have_css("[data-flash-origin=client]", count: 2)
    mark_client_flash("kept one")
    mark_client_flash("kept two")
    playwright.clock.run_for(3000)
    record_renders

    save_theme

    expect(page).to have_css("[data-role=flash]", text: "Theme saved.")
    expect(settled_renders(1)).to eq(["morph"])
    expect(kept_flash_connected?("kept one")).to be(true)
    expect(kept_flash_connected?("kept two")).to be(true)
    expect(summary).to eq(
      [
        ["server", "status", "notice", "Theme saved."],
        ["client", "status", "notice", "kept one"],
        ["client", "status", "notice", "kept two"]
      ]
    )
    run_to_original_mark
    expect(page).to have_no_css("[data-flash-origin=client]", wait: 0.5)
    playwright.clock.run_for(FlashComponent::DISMISS_DELAY_MS)
    expect(page).to have_no_css("[data-role=flash]")
  end

  it "shows a flash.now alert after a 422 on a fully loaded page" do
    fake_clock
    sign_in_and_visit(new_inbox_image_path)

    keep_flash_then_submit_empty_form

    expect_alert_beside_kept_flash
  end

  it "shows a flash.now alert after a 422 on a page from a Drive visit" do
    fake_clock
    sign_in_and_visit(settings_path)
    page.execute_script("Turbo.visit(#{new_inbox_image_path.to_json})")
    expect(page).to have_button("Add Images")

    keep_flash_then_submit_empty_form

    expect_alert_beside_kept_flash
  end

  it "clears the Flashes from the browser on a visit to another page" do
    fake_clock
    sign_in_and_visit(settings_path)
    show({type: "notice", text: "stale"})
    expect(page).to have_css("[data-flash-origin=client]")

    click_link("Manage API tokens")

    expect(page).to have_current_path(settings_api_tokens_path)
    wait_for_stimulus("flash-stack")
    expect(page).to have_css(
      "[data-role=flash-stack] [role=status]", visible: :all
    )
    expect(page).to have_no_css("[data-role=flash]")

    visit(new_plant_path)
    wait_for_stimulus("flash-stack")
    show({type: "alert", text: "stale too"})
    expect(page).to have_css("[data-flash-origin=client]")
    fill_in("Name", with: "Snake Plant")
    click_button("Create Plant")

    expect(page).to have_css("[data-role=flash]", text: "Plant was created.")
    expect(summary).to eq(
      [["server", "status", "notice", "Plant was created."]]
    )
  end
end
