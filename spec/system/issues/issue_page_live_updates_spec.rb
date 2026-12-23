require "rails_helper"

RSpec.describe "Issue page live updates", :js, :real_cable, type: :system do
  def aside = "#issue_properties"

  def header = "[id^=header_title_]"

  def open_issue(issue)
    pw.add_init_script(script: <<~JS)
      window.refreshes = 0
      document.addEventListener("turbo:visit", (event) => {
        if (event.detail.action === "replace") window.refreshes += 1
      })
    JS
    login_as(issue.user)
    visit(issue_path(issue))
    wait_for_stimulus("status-menu")
    wait_for_stimulus("held-updates")
    expect(page).to have_css("turbo-cable-stream-source[connected]")
  end

  def change(issue, **attributes)
    issue.update!(**attributes)
    Issues::Broadcaster.issue_changed(issue)
  end

  def sync(issue, title)
    change(issue, title:)
    expect(page).to have_css(header, text: title)
  end

  def relabel(issue, *labels)
    issue.save_with_labels(Issues::Label.where(id: labels.map(&:id)))
    Issues::Broadcaster.issue_changed(issue)
  end

  def open?(controller)
    page.evaluate_script(
      "!!document.querySelector('[data-controller=#{controller}]:popover-open')"
    )
  end

  def expect_open(controller, expected)
    page.document.synchronize do
      next if open?(controller) == expected

      raise Capybara::ExpectationNotMet, "#{controller} open != #{expected}"
    end
  end

  def active_id = page.evaluate_script("document.activeElement.id")

  def refreshes = page.evaluate_script("window.refreshes")

  def expect_refreshes(count)
    page.document.synchronize(90) do
      next if refreshes == count

      raise Capybara::ExpectationNotMet, "#{refreshes} != #{count}"
    end
  end

  it "shows each change of its own Issue and ignores other Issues" do
    user = create(:user)
    project = create(:issues_project, user:)
    mom = create(:issue, user:, project:, title: "Mom")
    other = create(:issue, user:, project:, title: "Other page")
    stranger = create(:issue, title: "Stranger")
    bug = create(:issues_label, user:, name: "Bugz")
    issue = create(:issue, user:, project:, title: "Old", description: "Gone")
    open_issue(issue)
    branch = issue.branch_name

    change(issue, title: "<b>&")
    expect(page).to have_css(header, text: "<b>&")
    expect(page).to have_no_css("#{header} b")

    change(issue, description: "New **desc**")
    expect(page).to have_css("strong", text: "desc")
    expect(page).to have_no_text("Gone")

    change(issue, description: "")
    expect(page).to have_no_css("strong", text: "desc")

    change(issue, status: :in_review)
    expect(page).to have_css(aside, text: "In Review")

    change(issue, pr_url: "https://github.com/a/b/pull/77")
    expect(page).to have_css(aside, text: "#77")
    change(issue, pr_url: nil)
    expect(page).to have_no_css(aside, text: "#77")

    change(issue, parent: mom)
    expect(page).to have_css(aside, text: "Mom")
    change(issue, parent: nil)
    expect(page).to have_no_css(aside, text: "Mom")

    relabel(issue, bug)
    expect(page).to have_css(aside, text: "Bugz")
    expect(page).to have_css("#{aside} div.flex > h2 + button", count: 1)
    expect(page).to have_css("#{aside} div.flex + #issue_labels li")
    relabel(issue)
    expect(page).to have_no_css(aside, text: "Bugz")
    expect(page).to have_css("#issue_labels", text: "None")

    change(
      other, title: "Elsewhere", description: "Elsewhere words", status: :done
    )
    change(stranger, title: "Hostile", status: :done)
    change(issue, pr_url: "https://github.com/a/b/pull/78")
    expect(page).to have_css(aside, text: "#78")
    expect(page).to have_css(header, text: "<b>&")
    expect(page).to have_css(aside, text: "In Review")
    expect(page).to have_css(aside, text: issue.project.name)
    expect(page).to have_css(aside, text: branch)
    expect(page).to have_no_text("Elsewhere words")
    expect(page).to have_no_text("Elsewhere")
    expect(page).to have_no_text("Hostile")
    expect(refreshes).to eq(0)
  end

  it "keeps working controls in a panel that a Live update drew" do
    user = create(:user)
    project = create(:issues_project, user:)
    mom = create(:issue, user:, project:, title: "Mom")
    create(:issues_label, user:, name: "Bugz")
    issue = create(:issue, user:, project:, parent: mom)
    open_issue(issue)
    grant_clipboard
    change(issue, pr_url: "https://github.com/a/b/pull/5")
    expect(page).to have_css(aside, text: "#5")

    within(aside) { click_button("Change status") }
    within("[data-controller=status-menu]") { click_button("Done") }
    expect(page).to have_panel_status("Done")
    expect(page).to have_no_css("[aria-busy]")
    expect(page).to have_no_css("[data-flash-type]")
    expect(issue.reload.status).to eq("done")

    change(issue, pr_url: "https://github.com/a/b/pull/6")
    expect(page).to have_css(aside, text: "#6")
    expect(page).to have_css("#{aside} div.flex > h2 + button", count: 1)
    within(aside) { click_button("Change labels") }
    find("label", text: "Bugz").click
    expect(page).to have_css("#issue_labels li", text: "Bugz")
    expect(page).to have_css("#{aside} div.flex + #issue_labels li")
    expect(page).to have_css("#{aside} div.flex > h2 + button", count: 1)
    expect(issue.reload.labels.map(&:name)).to eq(["Bugz"])
    page.send_keys(:escape)

    within(aside) { click_button("Change parent") }
    expect(page).to have_css("[data-command-palette-target=chip]")
    page.send_keys(:escape)
    visit(issue_path(issue))
    wait_for_stimulus("held-updates")

    change(issue, pr_url: "https://github.com/a/b/pull/7")
    expect(page).to have_css(aside, text: "#7")
    find("aside button[data-copy-target=button]").click
    expect(page).to have_css("aside [data-copy-target=successIcon]")
    copied = playwright.evaluate("() => navigator.clipboard.readText()")
    expect(copied).to eq(issue.branch_name)

    within(aside) { click_button("Remove parent") }
    expect(page).to have_no_css(aside, text: "Mom")
    expect(page).to have_no_css("[data-flash-type=alert]")
    expect(issue.reload.parent_id).to be_nil

    change(issue, pr_url: "https://github.com/a/b/pull/8")
    expect(page).to have_css(aside, text: "#8")
  end

  it "keeps a Label that another writer added while a Label change is " \
    "in flight" do
    user = create(:user)
    bugz = create(:issues_label, user:, name: "Bugz")
    docs = create(:issues_label, user:, name: "Docs")
    issue = create(:issue, user:)
    open_issue(issue)
    fetched = Queue.new
    release = Queue.new
    pw.route(
      %r{/label_set\z},
      ->(route, _request) {
        response = route.fetch
        fetched << true
        release.pop
        route.fulfill(response:)
      }
    )
    click_button("Change labels")
    find("label", text: "Bugz").click
    fetched.pop

    relabel(issue, bugz, docs)
    page.send_keys(:escape)
    expect_open("label-menu", false)
    release << true

    expect(page).to have_css("#issue_labels li", text: "Docs")
    expect(page).to have_css("#issue_labels li", text: "Bugz")
    expect(page).to have_css("#issue_labels li", count: 2)
  end

  it "releases held updates when a Label response draws nothing in the " \
    "panel" do
    user = create(:user)
    create(:issues_label, user:, name: "Bugz")
    issue = create(:issue, user:)
    open_issue(issue)
    pw.route(
      %r{/label_set\z},
      ->(route, _request) {
        route.fulfill(
          status: 200,
          headers: {"content-type" => "text/vnd.turbo-stream.html"},
          body: "<turbo-stream action='remove' target='nowhere'>" \
            "</turbo-stream>"
        )
      }
    )
    click_button("Change labels")
    find("label", text: "Bugz").click
    change(issue, pr_url: "https://github.com/a/b/pull/9")
    expect(page).to have_no_css(aside, text: "#9")

    page.send_keys(:escape)

    expect(page).to have_css(aside, text: "#9")
  end

  it "holds the panel while the Status menu is open, then applies it" do
    issue = create(:issue, title: "Held")
    open_issue(issue)
    click_button("Change status")
    expect(page).to have_field("Filter statuses", focused: true)
    page.send_keys("rev")

    change(issue, pr_url: "https://github.com/a/b/pull/12", title: "T2")
    expect(page).to have_css(header, text: "T2")
    change(issue, pr_url: "https://github.com/a/b/pull/13")
    expect(page).to have_css(header, text: "T2")
    sync(issue, "T3")
    expect_open("status-menu", true)
    expect(find_field("Filter statuses").value).to eq("rev")
    expect(page).to have_field("Filter statuses", focused: true)
    within("[data-controller=status-menu]") do
      expect(page).to have_button("In Review")
      expect(page).to have_no_button("Done")
    end
    expect(page).to have_no_css(aside, text: "#12")
    expect(page).to have_no_css(aside, text: "#13")

    page.send_keys(:escape)
    expect(page).to have_css(aside, text: "#13")
    expect_open("status-menu", false)
    expect(active_id).to eq(Issues::StatusMenuComponent.trigger_id(issue))
    page.send_keys("s")
    expect(page).to have_field("Filter statuses", focused: true)
    page.send_keys(:escape)

    click_button("Change status")
    expect(page).to have_field("Filter statuses", focused: true)
    change(issue, pr_url: "https://github.com/a/b/pull/14")
    sync(issue, "T4")
    expect(page).to have_no_css(aside, text: "#14")
    find("h1, header").click
    expect_open("status-menu", false)
    expect(page).to have_css(aside, text: "#14")

    click_button("Change status")
    change(issue, pr_url: "https://github.com/a/b/pull/15")
    sync(issue, "T5")
    expect(page).to have_no_css(aside, text: "#15")
    within("[data-controller=status-menu]") { click_button("Done") }
    expect(page).to have_css(aside, text: "Done")
    expect(page).to have_css(aside, text: "#15")
    expect(issue.reload.status).to eq("done")

    change(issue, pr_url: "https://github.com/a/b/pull/16")
    expect(page).to have_css(aside, text: "#16")
  end

  it "holds the panel while the Label menu is open" do
    user = create(:user)
    %w[Bug Docs].each { create(:issues_label, user:, name: it) }
    parent = create(:issue, user:, title: "Mom")
    issue = create(:issue, user:, project: parent.project, parent:)
    open_issue(issue)
    click_button("Change labels")
    expect(page).to have_field("Filter labels", focused: true)
    page.send_keys("o")

    change(issue, pr_url: "https://github.com/a/b/pull/55")
    sync(issue, "T6")
    expect_open("label-menu", true)
    expect(page).to have_no_css(aside, text: "#55")

    find("label", text: "Docs").click
    expect(page).to have_css("#issue_labels li", text: "Docs")
    sync(issue, "T7")
    expect_open("label-menu", true)
    expect(find_field("Filter labels").value).to eq("o")
    find("label", text: "Docs").click
    expect(page).to have_no_css("#issue_labels li", text: "Docs")

    page.send_keys(:escape)
    expect_open("label-menu", false)
    expect(page).to have_css(aside, text: "#55")
    expect(page).to have_no_css("#issue_labels li", text: "Docs")

    wait_for_stimulus("keyboard-shortcuts")
    page.send_keys("l")
    expect(page).to have_field("Filter labels", focused: true)
    change(issue, pr_url: "https://github.com/a/b/pull/56")
    sync(issue, "T8")
    expect_open("label-menu", true)
    expect(page).to have_no_css(aside, text: "#56")
    page.send_keys(:escape)
    expect(page).to have_css(aside, text: "#56")
  end

  it "keeps an update held while a second menu opens from Status" do
    user = create(:user)
    create(:issues_label, user:, name: "Docs")
    issue = create(:issue, user:)
    open_issue(issue)
    click_button("Change status")
    expect(page).to have_field("Filter statuses", focused: true)
    change(issue, pr_url: "https://github.com/a/b/pull/12")
    sync(issue, "T8")

    find_button("Change labels").execute_script("this.focus()")
    page.send_keys(:space)
    expect(page).to have_field("Filter labels", focused: true)
    page.send_keys("o")
    sync(issue, "T9")

    expect_open("label-menu", true)
    expect(find_field("Filter labels").value).to eq("o")
    expect(page).to have_no_css(aside, text: "#12")
    page.send_keys(:escape)
    expect(page).to have_css(aside, text: "#12")
  end

  it "does not replay an applied update at the next menu close" do
    issue = create(:issue)
    open_issue(issue)
    click_button("Change status")
    expect(page).to have_field("Filter statuses", focused: true)
    change(issue, pr_url: "https://github.com/a/b/pull/12")
    sync(issue, "T10")
    page.send_keys(:escape)
    expect(page).to have_css(aside, text: "#12")
    change(issue, pr_url: "https://github.com/a/b/pull/13")
    expect(page).to have_css(aside, text: "#13")

    click_button("Change status")
    expect(page).to have_field("Filter statuses", focused: true)
    page.send_keys(:escape)
    sync(issue, "T11")

    expect(page).to have_css(aside, text: "#13")
    expect(page).to have_no_css(aside, text: "#12")
  end

  it "refreshes once after a reconnect and shows the missed change" do
    issue = create(:issue, title: "Before")
    open_issue(issue)
    expect(refreshes).to eq(0)

    drop_cable(issue.user)
    issue.update!(title: "Meanwhile")
    reopen_cable

    expect_refreshes(1)
    expect(page).to have_css(header, text: "Meanwhile")
    expect(refreshes).to eq(1)
  end
end
