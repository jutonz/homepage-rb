require "rails_helper"

RSpec.describe "Issue Label menu", type: :system do
  def open_page(issue)
    login_as(issue.user)
    visit(issue_path(issue))
    wait_for_stimulus("label-menu")
    wait_for_stimulus("keyboard-shortcuts")
  end

  def open_menu
    click_button("Change labels")
    expect(page).to have_field("Filter labels", focused: true)
  end

  def menu_open?
    page.evaluate_script(
      "!!document.querySelector('[data-controller=label-menu]:popover-open')"
    )
  end

  def pills
    page.all("#issue_labels li").map { it.text.squish }
  end

  def shown_rows
    page.all("[data-label-menu-target=option]", visible: :visible)
      .map { it["data-label"] }
  end

  def active_value
    page.evaluate_script("document.activeElement.value")
  end

  def tab_to_trigger
    60.times do
      break if page.evaluate_script("document.activeElement.ariaLabel") ==
        "Change labels"

      page.send_keys(:tab)
    end
  end

  def checked?(name)
    find("label", text: name, exact_text: true).find("input").checked?
  end

  it "toggles Labels in place by mouse, keeping the menu open", :js do
    issue = create(:issue)
    %w[Bug Docs].each { create(:issues_label, user: issue.user, name: it) }
    open_page(issue)
    expect(page).to have_css("#issue_labels", text: "None")
    open_menu

    find("label", text: "Docs").click
    expect(page).to have_css("#issue_labels li", count: 1)
    expect(pills).to eq(["Docs"])
    expect(page).to have_no_css("#issue_labels", text: "None")
    expect(menu_open?).to be(true)
    find("label", text: "Bug").click
    expect(page).to have_css("#issue_labels li", count: 2)
    expect(pills).to eq(%w[Bug Docs])
    expect(menu_open?).to be(true)
    expect(checked?("Bug")).to be(true)
    expect(Issues::ActivityEntry.count).to eq(0)

    find("label", text: "Docs").click
    expect(page).to have_css("#issue_labels li", count: 1)
    expect(pills).to eq(["Bug"])
    find("label", text: "Bug").click
    expect(page).to have_css("#issue_labels", text: "None")
    expect(menu_open?).to be(true)
    expect(issue.reload.labels).to be_empty
    expect(Issues::Label.where(user: issue.user).count).to eq(2)

    find("label", text: "Docs").click
    expect(page).to have_css("#issue_labels li", count: 1)
    visit(issue_path(issue))
    expect(pills).to eq(["Docs"])
    expect(issue.reload.labels.map(&:name)).to eq(["Docs"])
  end

  it "changes Labels by keyboard from the filter and the rows", :js do
    issue = create(:issue, :with_labels)
    create(:issues_label, user: issue.user, name: "Docs")
    open_page(issue)
    tab_to_trigger
    expect(page).to have_button("Change labels", focused: true)
    page.send_keys(:enter)
    expect(page).to have_field("Filter labels", focused: true)
    page.send_keys(:escape)
    expect(page).to have_button("Change labels", focused: true)
    page.send_keys(:space)
    expect(page).to have_field("Filter labels", focused: true)

    page.send_keys("2", "1")
    expect(find_field("Filter labels").value).to eq("21")
    expect(page).to have_no_css(
      "[data-label-menu-target=option]", visible: :visible
    )
    expect(page).to have_text("No Labels match.")
    page.send_keys(:enter)
    expect(pills).to eq(%w[Bug Chore])
    expect(Issues::Label.count).to eq(3)
    find_field("Filter labels").fill_in(with: "")
    expect(page).to have_no_text("No Labels match.")
    expect(shown_rows).to eq(%w[Bug Chore Docs])

    page.send_keys(:down)
    expect(active_value).to eq(Issues::Label.find_by!(name: "Bug").id.to_s)
    page.send_keys(:up)
    expect(active_value).to eq(Issues::Label.find_by!(name: "Docs").id.to_s)
    page.send_keys(:down)
    expect(active_value)
      .to eq(Issues::Label.find_by!(name: "Bug").id.to_s)
    page.send_keys(:space)
    expect(page).to have_css("#issue_labels li", count: 1)
    expect(pills).to eq(["Chore"])
    expect(menu_open?).to be(true)
    expect(active_value).to eq(Issues::Label.find_by!(name: "Bug").id.to_s)
    expect(checked?("Bug")).to be(false)

    find_field("Filter labels").fill_in(with: "do")
    page.send_keys(:enter)
    expect(page).to have_css("#issue_labels li", count: 2)
    expect(pills).to eq(%w[Chore Docs])
    expect(menu_open?).to be(true)
    expect(issue.reload.labels.map(&:name).sort).to eq(%w[Chore Docs])

    page.send_keys(:escape)
    expect(menu_open?).to be(false)
    expect(page).to have_button("Change labels", focused: true)
    open_menu
    expect(find_field("Filter labels").value).to eq("")
    expect(shown_rows).to eq(%w[Bug Chore Docs])
  end

  it "filters by name ignoring case and keeps the Status menu working", :js do
    issue = create(:issue)
    %w[Bug Docs].each { create(:issues_label, user: issue.user, name: it) }
    open_page(issue)
    open_menu

    find_field("Filter labels").fill_in(with: "do")
    expect(shown_rows).to eq(["Docs"])
    find_field("Filter labels").fill_in(with: "DO")
    expect(shown_rows).to eq(["Docs"])
    find_field("Filter labels").fill_in(with: "zzz")
    expect(page).to have_no_css(
      "[data-label-menu-target=option]", visible: :visible
    )
    expect(page).to have_text("No Labels match.")
    expect(page).to have_no_text("No Labels yet.")
    page.send_keys(:enter)
    expect(issue.reload.labels).to be_empty
    expect(Issues::Label.count).to eq(2)
    find_field("Filter labels").fill_in(with: "")
    expect(shown_rows).to eq(%w[Bug Docs])

    find("label", text: "Bug").click
    expect(page).to have_css("#issue_labels li", count: 1)
    page.send_keys(:escape)
    expect(page).to have_no_field("Filter labels")
    click_button("Change status")
    expect(page).to have_field("Filter statuses", focused: true)
    page.send_keys(:escape)
    expect(page).to have_no_field("Filter statuses")
    page.send_keys("s")
    expect(page).to have_field("Filter statuses", focused: true)
  end

  def label_id(name)
    Issues::Label.find_by!(name:).id.to_s
  end

  it "moves through the rows one at a time with the arrow keys", :js do
    issue = create(:issue, :with_unattached_labels)
    open_page(issue)
    open_menu

    page.send_keys(:up)
    expect(active_value).to eq(label_id("Docs"))
    page.send_keys(:down)
    expect(active_value).to eq(label_id("Bug"))
    page.send_keys(:down)
    expect(active_value).to eq(label_id("Chore"))
    page.send_keys(:up)
    expect(active_value).to eq(label_id("Bug"))
  end

  it "matches part of a name anywhere in it", :js do
    issue = create(:issue, :with_unattached_labels)
    open_page(issue)
    open_menu

    find_field("Filter labels").fill_in(with: "oc")

    expect(shown_rows).to eq(["Docs"])
  end

  it "checks the first shown row when the user presses Enter", :js do
    issue = create(:issue, :with_unattached_labels)
    open_page(issue)
    open_menu

    find_field("Filter labels").fill_in(with: "o")
    expect(shown_rows).to eq(%w[Chore Docs])
    page.send_keys(:enter)

    expect(page).to have_css("#issue_labels li", count: 1)
    expect(pills).to eq(["Chore"])
    expect(checked?("Chore")).to be(true)
    expect(checked?("Docs")).to be(false)
  end

  it "submits once per change, not on Enter or a filter change", :js do
    issue = create(:issue, :with_unattached_labels)
    open_page(issue)
    open_menu
    page.execute_script(
      "window.submits = 0;" \
      "document.addEventListener('turbo:submit-start', () => window.submits++)"
    )

    find_field("Filter labels").fill_in(with: "o")
    page.send_keys(:down, :down)
    expect(active_value).to eq(label_id("Docs"))
    page.send_keys(:enter)
    page.send_keys(:space)

    expect(page).to have_css("#issue_labels li", count: 1)
    expect(pills).to eq(["Docs"])
    expect(checked?("Chore")).to be(false)
    expect(page.evaluate_script("window.submits")).to eq(1)
  end

  it "shows the empty state with a link when the user has no Labels", :js do
    issue = create(:issue)
    open_page(issue)

    click_button("Change labels")

    expect(page).to have_text("No Labels yet.")
    expect(page).to have_link("Create a Label", href: new_label_path)
    expect(page).to have_no_text("No Labels match.")
    find_field("Filter labels").fill_in(with: "x")
    expect(page).to have_no_text("No Labels match.")
  end

  it "keeps a 50 character name on one line in the row", :js do
    issue = create(:issue)
    create(:issues_label, user: issue.user, name: "W" * 50)
    open_page(issue)

    open_menu

    row = find("[data-label-menu-target=option]")
    span = row.find("span")
    expect(span.evaluate_script("this.scrollWidth > this.clientWidth"))
      .to be(true)
    expect(span.evaluate_script("getComputedStyle(this).whiteSpace"))
      .to eq("nowrap")
    expect(row.evaluate_script("this.scrollWidth <= this.clientWidth"))
      .to be(true)
  end
end
