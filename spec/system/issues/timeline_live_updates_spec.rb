require "rails_helper"

RSpec.describe "Timeline live updates", :js, :real_cable, type: :system do
  def open_issue(issue)
    pw.add_init_script(script: <<~JS)
      window.loads = 0
      document.addEventListener("turbo:load", () => { window.loads += 1 })
    JS
    login_as(issue.user)
    visit(issue_path(issue))
    wait_for_stimulus("status-menu")
    wait_for_stimulus("held-updates")
    expect(page).to have_css("turbo-cable-stream-source[connected]")
  end

  def header = "[id^=header_title_]"

  def sync(issue, title)
    issue.update!(title:)
    Issues::Broadcaster.issue_changed(issue)
    expect(page).to have_css(header, text: title)
  end

  def entry_id(entry) = ActionView::RecordIdentifier.dom_id(entry)

  def list_ids(issue)
    page.evaluate_script(<<~JS)
      [...document.getElementById("#{Issues::TimelineComponent.list_id(issue)}")
        .children].map((child) => child.id)
    JS
  end

  def change_status_elsewhere(issue, status)
    recorder = Issues::ActivityRecorder.new
    recorder.save(issue) { issue.update(status:) }
    Issues::Broadcaster.issue_changed(issue, entries: recorder.entries)
    recorder.entries
  end

  def comment_elsewhere(issue, body)
    comment = create(:issues_comment, issue:, body:)
    Issues::Broadcaster.comment_added(comment)
    comment
  end

  def refresh_page
    before = page.evaluate_script("window.loads")
    page.execute_script(
      "Turbo.visit(window.location.href, {action: 'replace'})"
    )
    page.document.synchronize(10) do
      next if page.evaluate_script("window.loads") > before

      raise Capybara::ExpectationNotMet, "no refresh"
    end
  end

  def draft
    page.evaluate_script(<<~JS)
      (() => {
        const field = document.getElementById("new_comment_body")
        return {
          value: field.value,
          focused: document.activeElement === field,
          start: field.selectionStart,
          end: field.selectionEnd
        }
      })()
    JS
  end

  def type_draft(text = "hello world", cursor: 5)
    find("#new_comment_body").click
    find("#new_comment_body").send_keys(text)
    page.execute_script(
      "document.getElementById('new_comment_body')" \
        ".setSelectionRange(#{cursor}, #{cursor})"
    )
  end

  it "shows the first Entry on an empty Timeline once, and ignores " \
    "another Issue" do
    user = create(:user)
    project = create(:issues_project, user:)
    issue = create(:issue, user:, project:)
    elsewhere = create(:issue, user:, project:)
    open_issue(issue)

    expect(page).to have_text("No activity yet.")
    expect(page).to have_no_css("##{Issues::TimelineComponent.list_id(issue)}")
    change_status_elsewhere(elsewhere, "done")
    comment_elsewhere(elsewhere, "Not for this page")
    change_status_elsewhere(issue, "ready")
    entry = issue.activity_entries.sole

    expect(page).to have_css("##{entry_id(entry)}")
    expect(page).to have_no_text("No activity yet.")
    expect(page).to have_no_text("Not for this page")
    comment = comment_elsewhere(issue, "From **another** tab")
    expect(page).to have_css("li strong", text: "another")
    expect(list_ids(issue)).to eq(
      [entry_id(entry), Issues::CommentComponent.item_id(comment)]
    )
  end

  it "shows a Comment as the first item of an empty Timeline" do
    issue = create(:issue)
    open_issue(issue)
    expect(page).to have_text("No activity yet.")

    comment = comment_elsewhere(issue, "First words")

    expect(page).to have_css(
      "##{Issues::CommentComponent.item_id(comment)}", text: "First words"
    )
    expect(page).to have_no_text("No activity yet.")
  end

  it "shows no empty text when the Timeline has items on load" do
    issue = create(:issue)
    create(:issues_comment, issue:, body: "Already here")
    open_issue(issue)

    expect(page).to have_text("Already here")
    expect(page).to have_no_text("No activity yet.")
  end

  it "keeps a draft through every kind of Live update and refresh" do
    issue = create(:issue)
    open_issue(issue)
    type_draft

    entries = change_status_elsewhere(issue, "in_progress")
    expect(page).to have_css("##{entry_id(entries.first)}")
    comment_elsewhere(issue, "Other tab")
    expect(page).to have_text("Other tab")
    issue.update!(title: "Renamed", description: "New **desc**")
    Issues::Broadcaster.issue_changed(issue)
    expect(page).to have_css("strong", text: "desc")
    expect(draft).to eq(
      {"value" => "hello world", "focused" => true, "start" => 5, "end" => 5}
    )

    refresh_page

    expect(draft).to eq(
      {"value" => "hello world", "focused" => true, "start" => 5, "end" => 5}
    )

    find("h2", text: "Timeline").click
    comment_elsewhere(issue, "Second note")
    expect(page).to have_text("Second note")
    expect(draft["value"]).to eq("hello world")
    expect(draft["focused"]).to be(false)
  end

  it "shows a status pick once and keeps the draft, in either order" do
    issue = create(:issue)
    open_issue(issue)
    type_draft

    click_button("Change status")
    within("[data-controller=status-menu]") { click_button("Ready") }

    expect(page).to have_css("#issue_timeline li", text: "Ready")
    entry = issue.activity_entries.sole
    expect(list_ids(issue)).to eq([entry_id(entry)])
    expect(draft["value"]).to eq("hello world")

    Issues::Broadcaster.issue_changed(issue, entries: [entry])
    expect(page).to have_css("#issue_timeline li", count: 1)
    later = change_status_elsewhere(issue, "done")
    refresh_page
    expect(list_ids(issue)).to eq(
      [entry_id(entry), entry_id(later.first)]
    )
    expect(draft["value"]).to eq("hello world")
  end

  it "shows an own Comment once, empties the form, and keeps a later draft" do
    issue = create(:issue)
    open_issue(issue)

    fill_in("Comment", with: "My **own** words")
    click_button("Comment")

    expect(page).to have_css("#issue_timeline li strong", text: "own")
    expect(page).to have_no_text("No activity yet.")
    expect(page).to have_field("Comment", with: "")
    sync(issue, "Synced")
    expect(page).to have_css("#issue_timeline li", count: 1)
    expect(Issues::Comment.count).to eq(1)

    type_draft("later draft", cursor: 3)
    refresh_page
    expect(draft).to eq(
      {"value" => "later draft", "focused" => true, "start" => 3, "end" => 3}
    )
  end

  it "shows the entry at once while the Status menu is open" do
    issue = create(:issue)
    open_issue(issue)
    click_button("Change status")
    expect(page).to have_field("Filter statuses", focused: true)
    page.send_keys("rev")

    entries = change_status_elsewhere(issue, "in_review")

    expect(page).to have_css("##{entry_id(entries.first)}")
    expect(page).to have_css("[data-controller=status-menu]:popover-open")
    expect(find_field("Filter statuses").value).to eq("rev")
  end

  it "keeps a live Comment and a live entry working like a loaded one" do
    user = create(:user)
    project = create(:issues_project, user:)
    issue = create(:issue, user:, project:)
    other = create(:issue, user:, project:, title: "The other one")
    open_issue(issue)
    comment = comment_elsewhere(issue, "<b>raw</b> **md**")
    item_id = Issues::CommentComponent.item_id(comment)
    expect(page).to have_css("##{item_id} strong", text: "md")
    expect(page).to have_no_css("##{item_id} b")
    source_html = find("##{item_id}")["innerHTML"]

    find("##{item_id}").hover
    within("##{item_id}") { click_button("Comment actions") }
    within("##{item_id}") { click_link("Edit comment") }
    expect(page).to have_css("##{item_id} textarea")
    within("##{item_id}") { click_link("Cancel") }
    expect(page).to have_no_css("##{item_id} textarea")

    visit(issue_path(issue))
    expect(find("##{item_id}")["innerHTML"]).to eq(source_html)

    open_issue(issue)
    link = create(:issues_link, source_issue: issue, target_issue: other)
    recorder = Issues::ActivityRecorder.new
    recorder.remove_link(link)
    Issues::Broadcaster.link_changed(issue, other, entries: recorder.entries)
    expect(page).to have_css("#issue_timeline a", text: other.identifier)
    click_link(other.identifier, match: :first)
    expect(page).to have_current_path(issue_path(other))

    visit(issue_path(issue))
    find("##{item_id}").hover
    within("##{item_id}") { click_button("Comment actions") }
    accept_confirm("Delete this comment?") do
      within("##{item_id}") { click_button("Delete comment") }
    end
    expect(page).to have_no_css("##{item_id}")
  end

  it "shows an own link change once" do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Current")
    other = create(:issue, user:, project:, title: "Searchable")
    open_issue(current)
    wait_for_stimulus("auto-submit-form")

    fill_in("Find an Issue to link", with: "sea")
    click_button("#{other.identifier} Searchable")

    expect(page).to have_css("#issue_timeline li", text: "Added a Blocks link")
    entries = current.activity_entries.to_a
    Issues::Broadcaster.link_changed(current, other, entries:)
    sync(current, "Synced")
    expect(page).to have_css("#issue_timeline li", count: 1)
    expect(list_ids(current)).to eq([entry_id(entries.sole)])
  end

  it "shows an own Comment once when its response arrives first" do
    issue = create(:issue)
    allow(Issues::Broadcaster).to receive(:comment_added)
    open_issue(issue)

    fill_in("Comment", with: "Response first")
    click_button("Comment")
    expect(page).to have_css("#issue_timeline li", text: "Response first")
    allow(Issues::Broadcaster).to receive(:comment_added).and_call_original
    Issues::Broadcaster.comment_added(Issues::Comment.sole)
    sync(issue, "Synced")

    expect(list_ids(issue))
      .to eq([Issues::CommentComponent.item_id(Issues::Comment.sole)])
    expect(page).to have_field("Comment", with: "")
  end

  it "shows an own Comment once when its broadcast arrives first" do
    issue = create(:issue)
    release = Queue.new
    allow(Issues::Broadcaster).to receive(:comment_added)
      .and_wrap_original do |original, comment|
        original.call(comment)
        release.pop(timeout: 10)
      end
    open_issue(issue)

    fill_in("Comment", with: "Broadcast first")
    click_button("Comment")
    expect(page).to have_css("#issue_timeline li", text: "Broadcast first")
    expect(page).to have_field("Comment", with: "Broadcast first")
    release << true

    expect(page).to have_field("Comment", with: "")
    expect(list_ids(issue))
      .to eq([Issues::CommentComponent.item_id(Issues::Comment.sole)])
  end

  it "shows an own link removal once" do
    user = create(:user)
    project = create(:issues_project, user:)
    current = create(:issue, user:, project:)
    other = create(:issue, user:, project:)
    create(:issues_link, source_issue: current, target_issue: other)
    open_issue(current)

    click_button("Remove link to #{other.identifier}")
    expect(page).to have_css("#issue_timeline li", text: "Removed")
    sync(current, "Synced")

    expect(list_ids(current))
      .to eq([entry_id(current.activity_entries.sole)])
  end

  it "keeps a draft through the refresh after a reconnect" do
    issue = create(:issue, title: "Before")
    open_issue(issue)
    type_draft

    ActionCable.server.remote_connections.where(current_user: issue.user)
      .disconnect(reconnect: true)
    expect(page).to have_no_css("turbo-cable-stream-source[connected]")
    issue.update!(title: "Meanwhile")

    expect(page)
      .to have_css(header, text: "Meanwhile", wait: 90)
    expect(draft).to eq(
      {"value" => "hello world", "focused" => true, "start" => 5, "end" => 5}
    )
  end

  it "clears a Comment error on a page refresh and keeps the draft" do
    issue = create(:issue)
    open_issue(issue)
    click_button("Comment")
    expect(page).to have_text("Body can't be blank")

    type_draft
    refresh_page

    expect(page).to have_no_text("Body can't be blank")
    expect(draft).to eq(
      {"value" => "hello world", "focused" => true, "start" => 5, "end" => 5}
    )
  end

  it "keeps the Preview tab open through a page refresh" do
    issue = create(:issue)
    open_issue(issue)
    type_draft
    click_button("Preview")
    expect(page).to have_css("#new_comment_body_preview", visible: :visible)

    refresh_page

    expect(page).to have_css("#new_comment_body_preview", visible: :visible)
    expect(page).to have_css("#new_comment_body_write", visible: :hidden)
    expect(page).to have_css(
      "#new_comment_body_preview_tab[aria-selected=true]"
    )
  end
end
