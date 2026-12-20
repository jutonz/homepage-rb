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

  def item(comment) = "##{Issues::CommentComponent.item_id(comment)}"

  def comment_at(issue, time, body:)
    create(
      :issues_comment, issue:, body:, created_at: time, updated_at: time
    )
  end

  def edit_elsewhere(comment, body)
    comment.update!(body:)
    Issues::Broadcaster.comment_edited(comment)
  end

  def open_edit(comment)
    find(item(comment)).hover
    within(item(comment)) { click_button("Comment actions") }
    within(item(comment)) { click_link("Edit comment") }
    expect(page).to have_css("#{item(comment)} textarea")
  end

  def edit_field(comment)
    page.evaluate_script(<<~JS)
      (() => {
        const field = document.getElementById("comment_#{comment.id}_body")
        return {
          value: field.value,
          focused: document.activeElement === field,
          start: field.selectionStart,
          kept: field.dataset.kept === "yes"
        }
      })()
    JS
  end

  def mark_edit_field(comment, cursor: 2)
    find("#comment_#{comment.id}_body").send_keys(" unsaved")
    page.execute_script(<<~JS)
      const field = document.getElementById("comment_#{comment.id}_body")
      field.dataset.kept = "yes"
      field.setSelectionRange(#{cursor}, #{cursor})
    JS
  end

  def tooltip(comment)
    find("#{item(comment)} time[data-controller~='local-time']")[:title]
  end

  def delete_elsewhere(comment)
    comment.destroy!
    Issues::Broadcaster.comment_deleted(comment)
  end

  def delete_in_this_tab(comment)
    find(item(comment)).hover
    within(item(comment)) { click_button("Comment actions") }
    accept_confirm("Delete this comment?") do
      within(item(comment)) { click_button("Delete comment") }
    end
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

    expect(page).to have_no_css("##{Issues::TimelineComponent.list_id(issue)}")
    change_status_elsewhere(elsewhere, "done")
    comment_elsewhere(elsewhere, "Not for this page")
    change_status_elsewhere(issue, "ready")
    entry = issue.activity_entries.sole

    expect(page).to have_css("##{entry_id(entry)}")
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

    comment = comment_elsewhere(issue, "First words")

    expect(page).to have_css(item(comment), text: "First words")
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
    expect(page).to have_css("#{item(comment)} strong", text: "md")
    expect(page).to have_no_css("#{item(comment)} b")
    source_html = find(item(comment))["innerHTML"]

    find(item(comment)).hover
    within(item(comment)) { click_button("Comment actions") }
    within(item(comment)) { click_link("Edit comment") }
    expect(page).to have_css("#{item(comment)} textarea")
    within(item(comment)) { click_link("Cancel") }
    expect(page).to have_no_css("#{item(comment)} textarea")

    visit(issue_path(issue))
    expect(find(item(comment))["innerHTML"]).to eq(source_html)

    open_issue(issue)
    link = create(:issues_link, source_issue: issue, target_issue: other)
    recorder = Issues::ActivityRecorder.new
    recorder.remove_link(link)
    Issues::Broadcaster.link_changed(issue, other, entries: recorder.entries)
    expect(page).to have_css("#issue_timeline a", text: other.identifier)
    click_link(other.identifier, match: :first)
    expect(page).to have_current_path(issue_path(other))

    visit(issue_path(issue))
    find(item(comment)).hover
    within(item(comment)) { click_button("Comment actions") }
    accept_confirm("Delete this comment?") do
      within(item(comment)) { click_button("Delete comment") }
    end
    expect(page).to have_no_css(item(comment))
  end

  it "shows an own link change once" do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Current")
    other = create(:issue, user:, project:, title: "Searchable")
    open_issue(current)

    link_through_palette("sea", "Searchable")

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

    accept_confirm { click_button("Remove link to #{other.identifier}") }
    expect(page).to have_css("#issue_timeline li", text: "Removed")
    sync(current, "Synced")

    expect(list_ids(current))
      .to eq([entry_id(current.activity_entries.sole)])
  end

  it "removes a deleted Comment live and keeps the rest as loaded" do
    issue = create(:issue)
    created = create(:issues_activity_entry, :created, issue:)
    before = create(:issues_comment, issue:, body: "Before edit")
    edited = create(:issues_comment, issue:, body: "Being edited")
    open_issue(issue)
    after = comment_elsewhere(issue, "After edit")
    expect(page).to have_css(item(after))
    open_edit(edited)
    edit_field = "#{item(edited)} textarea"
    find(edit_field).send_keys(" unsaved")
    type_draft

    delete_elsewhere(before)

    expect(page).to have_no_css(item(before))
    expect(find(edit_field).value).to eq("Being edited unsaved")
    expect(draft).to eq(
      {"value" => "hello world", "focused" => true, "start" => 5, "end" => 5}
    )

    delete_elsewhere(after)

    expect(page).to have_no_css(item(after))
    expect(find(edit_field).value).to eq("Being edited unsaved")
    expect(draft).to eq(
      {"value" => "hello world", "focused" => true, "start" => 5, "end" => 5}
    )
    expect(list_ids(issue))
      .to eq([entry_id(created), Issues::CommentComponent.item_id(edited)])

    delete_elsewhere(edited)

    expect(page).to have_no_css(item(edited))
    expect(page).to have_no_css(edit_field)
    expect(list_ids(issue)).to eq([entry_id(created)])
    expect(draft["value"]).to eq("hello world")
    missed = create(:issues_comment, issue:, body: "Never appended")

    delete_elsewhere(missed)
    proof = comment_elsewhere(issue, "Proof of life")

    expect(page).to have_css(item(proof), text: "Proof of life")
    live = list_ids(issue)
    refresh_page
    expect(list_ids(issue)).to eq(live)
  end

  it "keeps a deleted Comment off the Timeline when its edit arrives late" do
    issue = create(:issue)
    comment = create(:issues_comment, issue:, body: "Original body")
    stale = Issues::Comment.find(comment.id)
    open_issue(issue)

    delete_elsewhere(comment)
    expect(page).to have_no_css(item(comment))
    edit_elsewhere(stale, "Late edit body")
    proof = comment_elsewhere(issue, "Proof of life")

    expect(page).to have_css(item(proof), text: "Proof of life")
    expect(page).to have_no_css(item(comment))
    expect(page).to have_no_text("Late edit body")
  end

  it "hides the Timeline list when its last item is removed live" do
    issue = create(:issue)
    comment = create(:issues_comment, issue:)
    open_issue(issue)
    list = "##{Issues::TimelineComponent.list_id(issue)}"
    expect(page).to have_css(list)

    delete_elsewhere(comment)

    expect(page).to have_no_css(list)
    expect(page).to have_css(list, visible: :all)
  end

  it "shows a Comment deleted in this tab as gone, in either order" do
    issue = create(:issue)
    first = create(:issues_comment, issue:, body: "First goes")
    second = create(:issues_comment, issue:, body: "Second goes")
    third = create(:issues_comment, issue:, body: "Third goes")
    open_issue(issue)

    delete_in_this_tab(first)
    expect(page).to have_no_css(item(first))
    Issues::Broadcaster.comment_deleted(first)
    delete_elsewhere(second)
    expect(page).to have_no_css(item(second))
    delete_in_this_tab(third)

    expect(page).to have_no_css(item(third))
    expect(list_ids(issue)).to be_empty
  end

  it "keeps a draft through the refresh after a reconnect" do
    issue = create(:issue, title: "Before")
    open_issue(issue)
    type_draft

    drop_cable(issue.user)
    issue.update!(title: "Meanwhile")
    reopen_cable

    expect(page).to have_css(header, text: "Meanwhile")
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

  it "morphs an edited Comment in place, once, like a fresh load" do
    driven_by(:playwright_tokyo)
    issue = create(:issue)
    first = comment_at(issue, 4.minutes.ago, body: "First")
    entry = create(
      :issues_activity_entry, :created, issue:, created_at: 3.minutes.ago
    )
    middle = comment_at(issue, 2.minutes.ago, body: "Middle")
    last = create(
      :issues_comment,
      issue:, body: "Last", created_at: 1.minute.ago,
      updated_at: 30.seconds.ago
    )
    open_issue(issue)
    order = list_ids(issue)
    expect(order).to eq(
      [
        Issues::CommentComponent.item_id(first), entry_id(entry),
        Issues::CommentComponent.item_id(middle),
        Issues::CommentComponent.item_id(last)
      ]
    )
    type_draft
    zone_title = tooltip(first)

    edit_elsewhere(first, "<b>raw</b> **md**")
    expect(page).to have_css("#{item(first)} strong", text: "md")
    edit_elsewhere(middle, "Middle two")
    expect(page).to have_css(item(middle), text: "Middle two")
    edit_elsewhere(last, "Last two")
    expect(page).to have_css(item(last), text: "Last two")
    edit_elsewhere(last, "Last three")
    expect(page).to have_css(item(last), text: "Last three")

    expect(page).to have_no_css("#{item(first)} b")
    expect(page).to have_css(item(first), text: "edited", count: 1)
    expect(page).to have_css("#issue_timeline li", count: 4)
    expect(list_ids(issue)).to eq(order)
    expect(tooltip(first)).to eq(zone_title)
    expect(zone_title).to include("GMT+9")
    expect(draft).to eq(
      {"value" => "hello world", "focused" => true, "start" => 5, "end" => 5}
    )
    live = [first, middle, last].map { find(item(it))["innerHTML"] }
    visit(issue_path(issue))
    fresh = [first, middle, last].map { find(item(it))["innerHTML"] }
    expect(live).to eq(fresh)
  end

  it "morphs a live-appended Comment and one whose frame was navigated" do
    issue = create(:issue)
    open_issue(issue)
    appended = comment_elsewhere(issue, "Appended")
    expect(page).to have_css(item(appended), text: "Appended")
    open_edit(appended)
    within(item(appended)) { click_link("Cancel") }
    expect(page).to have_no_css("#{item(appended)} textarea")
    find("#new_comment_body").click

    edit_elsewhere(appended, "Appended **two**")

    expect(page).to have_css("#{item(appended)} strong", text: "two")
    expect(page).to have_css(item(appended), text: "edited", count: 1)
    expect(draft).to eq(
      {"value" => "", "focused" => true, "start" => 0, "end" => 0}
    )
    find("#new_comment_body").send_keys("hello")
    click_button("Preview")
    expect(page).to have_css("#new_comment_body_preview", visible: :visible)
    edit_elsewhere(appended, "Appended **three**")
    expect(page).to have_css("#{item(appended)} strong", text: "three")
    expect(page).to have_css("#new_comment_body_preview", visible: :visible)
    expect(page).to have_css("#new_comment_body_write", visible: :hidden)
    expect(page).to have_css(
      "#new_comment_body_preview_tab[aria-selected=true]"
    )
    expect(page.evaluate_script("window.loads")).to eq(1)
    open_edit(appended)
    expect(find("#comment_#{appended.id}_body").value)
      .to eq("Appended **three**")
  end

  it "keeps an open Edit form, then Cancel and Save follow the rules" do
    issue = create(:issue)
    mine = create(:issues_comment, issue:, body: "Mine one")
    other = create(:issues_comment, issue:, body: "Other one")
    open_issue(issue)
    open_edit(mine)
    mark_edit_field(mine)

    edit_elsewhere(other, "Other **two**")
    expect(page).to have_css("#{item(other)} strong", text: "two")
    edit_elsewhere(mine, "Mine **remote**")
    edit_elsewhere(other, "Other **three**")
    expect(page).to have_css("#{item(other)} strong", text: "three")

    expect(edit_field(mine)).to eq(
      {
        "value" => "Mine one unsaved", "focused" => true, "start" => 2,
        "kept" => true
      }
    )
    expect(page).to have_no_css("#{item(mine)} strong", text: "remote")
    refresh_page
    expect(edit_field(mine)["value"]).to eq("Mine one unsaved")
    expect(edit_field(mine)["kept"]).to be(true)

    within(item(mine)) { click_link("Cancel") }
    expect(page).to have_css("#{item(mine)} strong", text: "remote")
    expect(page).to have_css(item(mine), text: "edited", count: 1)

    open_edit(mine)
    find("#comment_#{mine.id}_body").fill_in(with: "Mine saved")
    edit_elsewhere(mine, "Mine sneaky")
    within(item(mine)) { click_button("Save") }
    expect(page).to have_css(item(mine), text: "Mine saved", count: 1)
    expect(page).to have_no_css("#{item(mine)} textarea")
    expect(mine.reload.body).to eq("Mine saved")
    expect(page).to have_css("#issue_timeline li", count: 2)
  end

  it "shows an own web edit once when its broadcast arrives first" do
    issue = create(:issue)
    comment = create(:issues_comment, issue:, body: "Before")
    release = Queue.new
    allow(Issues::Broadcaster).to receive(:comment_edited)
      .and_wrap_original do |original, edited|
        original.call(edited)
        release.pop(timeout: 10)
      end
    open_issue(issue)
    open_edit(comment)

    find("#comment_#{comment.id}_body").fill_in(with: "After")
    within(item(comment)) { click_button("Save") }
    expect(page).to have_css("#{item(comment)} textarea")
    release << true

    expect(page).to have_css(item(comment), text: "After", count: 1)
    expect(page).to have_no_css("#{item(comment)} textarea")
    expect(page).to have_css(item(comment), text: "edited")
    expect(page).to have_css("#issue_timeline li", count: 1)
  end

  it "shows an own web edit once when its response arrives first" do
    issue = create(:issue)
    comment = create(:issues_comment, issue:, body: "Before")
    allow(Issues::Broadcaster).to receive(:comment_edited)
    open_issue(issue)
    open_edit(comment)

    find("#comment_#{comment.id}_body").fill_in(with: "After **bold**")
    within(item(comment)) { click_button("Save") }
    expect(page).to have_css("#{item(comment)} strong", text: "bold")
    expect(page).to have_no_css("#{item(comment)} textarea")
    allow(Issues::Broadcaster).to receive(:comment_edited).and_call_original
    edit_elsewhere(comment, "After **bold** two")

    expect(page).to have_css(item(comment), text: "bold two")
    expect(page).to have_css(item(comment), text: "edited", count: 1)
    expect(page).to have_css("#issue_timeline li", count: 1)
  end

  it "keeps the actions menu open through an edit of its Comment" do
    issue = create(:issue)
    comment = create(:issues_comment, issue:, body: "Menu")
    open_issue(issue)
    find(item(comment)).hover
    within(item(comment)) { click_button("Comment actions") }
    expect(page).to have_css("#{item(comment)} :popover-open", visible: :all)

    edit_elsewhere(comment, "Menu **two**")

    expect(page).to have_css("#{item(comment)} strong", text: "two")
    expect(page).to have_css("#{item(comment)} :popover-open", visible: :all)
  end

  it "ignores a Comment the page lacks, then shows it after a refresh" do
    issue = create(:issue)
    kept = create(:issues_comment, issue:, body: "Kept")
    other = create(
      :issues_comment,
      issue: create(:issue, user: issue.user), body: "Elsewhere one"
    )
    open_issue(issue)
    hidden = comment_at(issue, 1.minute.ago, body: "Hidden one")

    edit_elsewhere(hidden, "Hidden two")
    edit_elsewhere(other, "Elsewhere two")
    edit_elsewhere(kept, "Kept **three**")

    expect(page).to have_css("#{item(kept)} strong", text: "three")
    expect(page).to have_no_text("Hidden")
    expect(page).to have_no_text("Elsewhere")
    expect(page).to have_no_css(item(other))
    expect(page).to have_css("#issue_timeline li", count: 1)
    expect(page.evaluate_script("window.loads")).to eq(1)
    refresh_page
    expect(page).to have_css(item(hidden), text: "Hidden two")
  end

  it "keeps the local time tooltip through a page refresh" do
    driven_by(:playwright_tokyo)
    issue = create(:issue)
    comment = create(:issues_comment, issue:, body: "Timed")
    open_issue(issue)
    zone_title = tooltip(comment)

    refresh_page

    expect(tooltip(comment)).to eq(zone_title)
    expect(zone_title).to include("GMT+9")
  end
end
