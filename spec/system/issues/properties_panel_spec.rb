require "rails_helper"

RSpec.describe "Issue properties panel", type: :system do
  def scrolls_sideways?
    page.evaluate_script(
      "document.documentElement.scrollWidth > " \
      "document.documentElement.clientWidth"
    )
  end

  def copy_button
    page.find("aside button[data-copy-target=button]")
  end

  def live_region_text
    page.find("aside [aria-live=polite]", visible: :all).text(:all)
  end

  def grant_clipboard
    playwright.context.grant_permissions(
      ["clipboard-read", "clipboard-write"]
    )
  end

  def reject_clipboard_writes
    page.execute_script(<<~JS)
      navigator.clipboard.writeText = () =>
        Promise.reject(new DOMException("no", "NotAllowedError"))
    JS
  end

  def expect_name(name)
    expect(page).to have_css(
      "aside button[aria-label='#{name}'][title='#{name}']"
    )
  end

  def focus_copy_button
    page.execute_script(
      "document.querySelector('aside [data-copy-target=button]').focus()"
    )
  end

  def overwrite_clipboard(text)
    playwright.evaluate(
      "(text) => navigator.clipboard.writeText(text)", arg: text
    )
  end

  def clipboard_becomes?(text)
    playwright.evaluate(<<~JS, arg: text)
      async (text) => {
        for (let i = 0; i < 50; i++) {
          if (await navigator.clipboard.readText() === text) return true
          await new Promise((resolve) => setTimeout(resolve, 50))
        }
        return false
      }
    JS
  end

  def expect_idle
    expect(page).to have_css("aside [data-copy-target=idleIcon]")
    expect(page).not_to have_css(
      "aside [data-copy-target=successIcon], " \
      "aside [data-copy-target=failureIcon]"
    )
    expect_name("Copy branch name")
    expect(live_region_text).to eq("")
  end

  it "copies on click, Enter and Space and resets after two seconds", :js do
    user = create(:user)
    issue = create(:issue, user:, project_key: "INFRA")
    login_as(user)
    grant_clipboard
    playwright.clock.install
    visit(issue_path(issue))
    expect(page).to have_css("[data-copy-loaded]")

    copy_button.click
    expect(page).to have_css("aside [data-copy-target=successIcon]")
    expect(page).not_to have_css("aside [data-copy-target=idleIcon]")
    expect_name("Copied")
    expect(live_region_text).to eq("Copied")
    expect(clipboard_becomes?(issue.branch_name)).to be(true)

    playwright.clock.run_for(1500)
    overwrite_clipboard("stale")
    focus_copy_button
    page.send_keys(:enter)
    expect(clipboard_becomes?(issue.branch_name)).to be(true)
    playwright.clock.run_for(1000)
    expect_name("Copied")
    expect(page).to have_css("aside [data-copy-target=successIcon]")

    overwrite_clipboard("stale")
    page.send_keys(:space)
    expect(clipboard_becomes?(issue.branch_name)).to be(true)
    playwright.clock.run_for(2000)
    expect_idle
  end

  it "shows a failure icon then resets when the clipboard rejects", :js do
    user = create(:user)
    issue = create(:issue, user:)
    login_as(user)
    playwright.clock.install

    visit(issue_path(issue))
    expect(page).to have_css("[data-copy-loaded]")
    reject_clipboard_writes
    copy_button.click

    expect(page).to have_css("aside [data-copy-target=failureIcon]")
    expect(page).not_to have_css("aside [data-copy-target=idleIcon]")
    expect_name("Copy failed")
    expect(live_region_text).to eq("Copy failed")
    playwright.clock.run_for(2000)
    expect_idle
  end

  it "stops the timer when leaving through Turbo mid-cycle", :js do
    user = create(:user)
    issue = create(:issue, user:)
    login_as(user)
    grant_clipboard
    errors = []
    playwright.on("console", ->(m) { errors << m.text if m.type == "error" })
    playwright.on("pageerror", ->(e) { errors << e.to_s })
    playwright.clock.install
    visit(issue_path(issue))
    expect(page).to have_css("[data-copy-loaded]")
    page.execute_script(
      "window.oldStatus = " \
      "document.querySelector('aside [data-copy-target=status]')"
    )

    copy_button.click
    expect_name("Copied")
    within("aside") { click_link(issue.project.name) }
    expect(page).to have_current_path(project_path(issue.project))
    playwright.clock.run_for(2500)

    expect(errors).to eq([])
    expect(page.evaluate_script("window.oldStatus.textContent"))
      .to eq("Copied")
  end

  it "restores idle on Back after a Turbo leave mid-cycle", :js do
    user = create(:user)
    issue = create(:issue, user:)
    login_as(user)
    grant_clipboard
    visit(issue_path(issue))
    expect(page).to have_css("[data-copy-loaded]")
    copy_button.click
    expect_name("Copied")
    within("aside") { click_link(issue.project.name) }
    expect(page).to have_current_path(project_path(issue.project))
    expect(page).not_to have_css("[data-controller=copy]")

    page.go_back

    expect(page).to have_current_path(issue_path(issue))
    expect_idle
  end

  it "fits a phone without sideways scroll", :js do
    user = create(:user)
    project = create(:issues_project, user:, key: "A" * 30)
    issue = create(:issue, :with_labels, :with_pr_url, user:, project:)
    other = create(:issue, user:, project:)
    create(:issues_link, source_issue: issue, target_issue: other)
    login_as(user)
    playwright.viewport_size = {width: 320, height: 900}

    visit(issue_path(issue))

    expect(page).to have_css("aside [data-role=branch-name] code")
    expect(page).to have_css("#issue_links li", text: other.identifier)
    expect(page).to have_field("Find an Issue to link")
    expect(scrolls_sideways?).to be(false)
  end
end
