require "rails_helper"

RSpec.describe Issues::LinksController do
  def link_params(type, other)
    {link: {type:, issue_id: other&.id}}
  end

  def stream_page
    Capybara.string(response.body[%r{<template>(.*)</template>}m, 1])
  end

  def headings
    page.all("#issue_links h3").map { it.text.squish }
  end

  def rows
    page.all("#issue_links li").map { it.text.squish }
  end

  describe "create" do
    it "redirects a signed-out visitor and creates nothing" do
      a, b = create_pair(:issue)

      post(issue_links_path(a), params: link_params("blocks", b))

      expect(response).to redirect_to(new_session_path)
      expect(Issues::Link.count).to eq(0)
    end

    it "swaps the section in place with no notice" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      login_as(user)

      post(
        issue_links_path(a),
        params: link_params("blocks", b), headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(response.body).to include(
        '<turbo-stream action="replace" target="issue_links">'
      )
      expect(flash).to be_empty
      expect(response.body).not_to include("successfully")
      expect(stream_page).to have_css("h3", text: "Blocks")
      expect(stream_page.all("li").map { it.text.squish }).to eq(
        ["#{b.identifier} #{b.title} Backlog ×"]
      )
      expect(Issues::Link.sole.source_issue).to eq(a)
    end

    it "redirects an html request back to the issue page" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      login_as(user)

      post(issue_links_path(a), params: link_params("related", b))

      expect(response).to redirect_to(issue_path(a))
      expect(response).to have_http_status(:see_other)
      expect(flash).to be_empty
      expect(Issues::Link.sole.link_type).to eq("related")
    end

    it "shows the new link on both issue pages" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      login_as(user)

      post(issue_links_path(a), params: link_params("blocks", b))
      get(issue_path(a))
      from_a = [headings, rows]
      get(issue_path(b))
      from_b = [headings, rows]

      expect(from_a).to eq(
        [["Blocks"], ["#{b.identifier} #{b.title} Backlog ×"]]
      )
      expect(from_b).to eq(
        [["Blocked by"], ["#{a.identifier} #{a.title} Backlog ×"]]
      )
    end

    it "adds blocked_by from the blocked issue's page" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      login_as(user)

      post(issue_links_path(b), params: link_params("blocked_by", a))
      get(issue_path(a))
      from_a = headings
      get(issue_path(b))
      from_b = headings

      expect(from_a).to eq(["Blocks"])
      expect(from_b).to eq(["Blocked by"])
      expect(Issues::Link.sole.source_issue).to eq(a)
    end

    it "shows a Related link on both pages" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      login_as(user)

      post(issue_links_path(a), params: link_params("related", b))
      get(issue_path(a))
      from_a = headings
      get(issue_path(b))
      from_b = headings

      expect([from_a, from_b]).to eq([["Related"], ["Related"]])
    end

    it "shows a Duplicate link on both pages" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      login_as(user)

      post(issue_links_path(a), params: link_params("duplicate_of", b))
      get(issue_path(a))
      from_a = [headings, rows]
      get(issue_path(b))
      from_b = [headings, rows]

      expect(from_a).to eq(
        [["Duplicate of"], ["#{b.identifier} #{b.title} Backlog ×"]]
      )
      expect(from_b).to eq(
        [["Duplicated by"], ["#{a.identifier} #{a.title} Cancelled ×"]]
      )
      expect(Issues::Link.sole).to have_attributes(
        source_issue: a, target_issue: b, link_type: "duplicate"
      )
    end

    it "puts a duplicate that the link cancels first in its Project" do
      user = create(:user)
      project = create(:issues_project, user:)
      a, b = create_pair(:issue, user:, project:)
      login_as(user)

      post(issue_links_path(a), params: link_params("duplicate_of", b))

      expect(project.issues.order(:position).first).to eq(a)
      expect(a.reload.status).to eq("cancelled")
    end

    it "adds duplicated_by from the original's page" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      login_as(user)

      post(issue_links_path(b), params: link_params("duplicated_by", a))

      expect(Issues::Link.sole).to have_attributes(
        source_issue: a, target_issue: b, link_type: "duplicate"
      )
    end

    it "shows Cancelled in the streamed panel after a Duplicate add" do
      user = create(:user)
      a, b = create_pair(:issue, user:, status: "in_progress")
      login_as(user)

      post(
        issue_links_path(a),
        params: link_params("duplicate_of", b), headers: turbo_stream_headers
      )

      panel = Capybara.string(response.body[
        %r{target="issue_properties"><template>(.*?)</template>}m, 1
      ])
      expect(panel).to have_css("#issue_properties", text: "Cancelled")
      expect(stream_page).to have_css("h3", text: "Duplicate of")
      expect([a, b].map { it.reload.status }).to eq(
        %w[cancelled in_progress]
      )
    end

    it "keeps the page and the links when a duplicate is refused" do
      user = create(:user)
      a, b, _ = create_list(:issue, 3, user:)
      create(:issues_link, source_issue: a, target_issue: b)
      login_as(user)

      post(
        issue_links_path(a),
        params: link_params("blocks", b), headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.media_type).to eq("text/html")
      expect(page).to have_css(
        "[data-flash-type='alert']",
        text: "Issue already has a link of this type"
      )
      expect(page).to have_css("h1", text: a.identifier)
      expect(page).to have_css(
        "aside[aria-label='Properties panel'] [data-role=branch-name]",
        text: a.branch_name
      )
      expect(rows).to eq(["#{b.identifier} #{b.title} Backlog ×"])
      expect(Issues::Link.count).to eq(1)
    end

    it "adds another link after a refused one" do
      user = create(:user)
      a, b, c = create_list(:issue, 3, user:)
      create(:issues_link, source_issue: a, target_issue: b)
      login_as(user)

      post(issue_links_path(a), params: link_params("blocks", b))
      post(issue_links_path(a), params: link_params("blocks", c))

      expect(response).to redirect_to(issue_path(a))
      expect(Issues::Link.count).to eq(2)
    end

    it "keeps the issue keyboard shortcuts when an add is refused" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      create(:issues_link, source_issue: a, target_issue: b)
      login_as(user)

      post(
        issue_links_path(a),
        params: link_params("blocks", b),
        headers: {"Accept" => "text/html"}
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_css(
        "[data-controller='keyboard-shortcuts']", visible: :all
      )
    end

    it "answers a refused add for a client that accepts only streams" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      create(:issues_link, source_issue: a, target_issue: b)
      login_as(user)

      post(
        issue_links_path(a),
        params: link_params("blocks", b),
        headers: {"Accept" => "text/vnd.turbo-stream.html"}
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_css(
        "[data-flash-type='alert']",
        text: "Issue already has a link of this type"
      )
    end

    it "does not show a refused add's alert on the next request" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      create(:issues_link, source_issue: a, target_issue: b)
      login_as(user)

      post(issue_links_path(a), params: link_params("blocks", b))
      refused = page.has_css?("[data-flash-type='alert']")
      get(issue_path(a))

      expect(refused).to be(true)
      expect(page).not_to have_css("[data-flash-type='alert']")
      expect(page).to have_css("h1", text: a.identifier)
    end

    it "refuses another user's issue as not found" do
      user = create(:user)
      a = create(:issue, user:)
      theirs = create(:issue)
      login_as(user)

      post(issue_links_path(a), params: link_params("blocks", theirs))

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("Issue not found")
      expect(Issues::Link.count).to eq(0)
    end

    it "refuses an absent issue as not found" do
      user = create(:user)
      a = create(:issue, user:)
      login_as(user)

      post(issue_links_path(a), params: {link: {type: "blocks"}})

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("Issue not found")
      expect(Issues::Link.count).to eq(0)
    end

    it "refuses an unknown type" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      login_as(user)

      post(issue_links_path(a), params: link_params("bogus", b))

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content(
        "Type must be blocks, blocked_by, related, duplicate_of or " \
          "duplicated_by"
      )
      expect(Issues::Link.count).to eq(0)
    end

    it "answers 404 for another user's issue and creates nothing" do
      user = create(:user)
      mine = create(:issue, user:)
      theirs = create(:issue)
      login_as(user)

      post(issue_links_path(theirs), params: link_params("blocks", mine))

      expect(response).to have_http_status(:not_found)
      expect(Issues::Link.count).to eq(0)
    end
  end

  describe "destroy" do
    it "redirects a signed-out visitor and deletes nothing" do
      link = create(:issues_link)

      delete(issue_link_path(link.source_issue, link))

      expect(response).to redirect_to(new_session_path)
      expect(Issues::Link.count).to eq(1)
    end

    it "removes the link from the source side with a stream" do
      user = create(:user)
      a, b, c = create_list(:issue, 3, user:)
      link = create(:issues_link, source_issue: a, target_issue: b)
      bystander = create(:issues_link, source_issue: a, target_issue: c)
      login_as(user)

      delete(issue_link_path(a, link), headers: turbo_stream_headers)

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(response.body).to include(
        '<turbo-stream action="replace" target="issue_links">'
      )
      expect(stream_page).to have_css("li", text: c.identifier)
      expect(stream_page).not_to have_css("li", text: b.identifier)
      expect(Issues::Link.all).to contain_exactly(bystander)
    end

    it "removes a Duplicate link, keeps both statuses and replaces the panel" do
      user = create(:user)
      a, b = create_pair(:issue, user:, status: "in_progress")
      link = create(
        :issues_link, :duplicate, source_issue: a, target_issue: b
      )
      login_as(user)

      delete(issue_link_path(b, link), headers: turbo_stream_headers)

      expect(response.body).to include(
        '<turbo-stream action="replace" target="issue_properties">'
      )
      expect(Issues::Link.count).to eq(0)
      expect([a, b].map { it.reload.status }).to eq(%w[in_progress in_progress])
    end

    it "removes the last link of a group and its heading" do
      user = create(:user)
      a, b, c = create_list(:issue, 3, user:)
      link = create(:issues_link, source_issue: a, target_issue: b)
      create(:issues_link, :related, source_issue: a, target_issue: c)
      login_as(user)

      delete(issue_link_path(a, link), headers: turbo_stream_headers)

      expect(stream_page).to have_css("h3", text: "Related")
      expect(stream_page).not_to have_css("h3", text: "Blocks")
    end

    it "removes the link from the target side" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      link = create(:issues_link, source_issue: a, target_issue: b)
      login_as(user)

      delete(issue_link_path(b, link), headers: turbo_stream_headers)
      get(issue_path(a))

      expect(response).to have_http_status(:ok)
      expect(rows).to eq([])
      expect(page).to have_css("#issue_links h2", text: "Links")
      expect(Issues::Link.count).to eq(0)
    end

    it "redirects an html request back to the issue page" do
      user = create(:user)
      link = create(:issues_link, source_issue: create(:issue, user:))
      login_as(user)

      delete(issue_link_path(link.source_issue, link))

      expect(response).to redirect_to(issue_path(link.source_issue))
      expect(response).to have_http_status(:see_other)
      expect(Issues::Link.count).to eq(0)
    end

    it "answers 404 through an issue the link does not touch" do
      user = create(:user)
      a, b, c = create_list(:issue, 3, user:)
      link = create(:issues_link, source_issue: a, target_issue: b)
      login_as(user)

      delete(issue_link_path(c, link), headers: turbo_stream_headers)

      expect(response).to have_http_status(:not_found)
      expect(Issues::Link.count).to eq(1)
    end

    it "answers 404 for another user's issue and link" do
      user = create(:user)
      link = create(:issues_link)
      login_as(user)

      delete(issue_link_path(link.source_issue, link))

      expect(response).to have_http_status(:not_found)
      expect(Issues::Link.count).to eq(1)
    end
  end

  describe "live updates" do
    def places(user)
      live_updates(user).select { it["action"] == "place_card" }
    end

    def blocker_updates(user)
      live_updates(user).select { it["action"] == "update_card" }
    end

    it "updates the open Boards when a Blocks link is added" do
      user = create(:user)
      project = create(:issues_project, user:)
      a, b = create_pair(:issue, user:, project:)
      login_as(user)

      post(issue_links_path(a), params: link_params("blocks", b))

      expect(places(user).map { it.card.first("a")[:id] }).to contain_exactly(
        Issues::IssueCardComponent.target_id(a),
        Issues::IssueCardComponent.target_id(b)
      )
      placed = places(user).find do
        it.card.has_css?("##{Issues::IssueCardComponent.target_id(b)}")
      end
      expect(placed.card).to have_css("[data-role=blocked-indicator]")
      appends = timeline_appends(user)
      expect(appends.map { it["target"] }).to eq(
        [
          Issues::TimelineComponent.list_id(a),
          Issues::TimelineComponent.list_id(b)
        ]
      )
      expect(appends.map { it.card.find("li")[:id] }).to eq(
        [a, b].map { "activity_entry_#{it.activity_entries.sole.id}" }
      )
    end

    it "shows the Blocked indicator that a blocked_by add makes" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker, waits = create_pair(:issue, user:, project:)
      login_as(user)

      post(issue_links_path(waits), params: link_params("blocked_by", blocker))

      expect(places(user).size).to eq(2)
      expect(placed_update(user, waits).card)
        .to have_css("[data-role=blocked-indicator]")
    end

    it "leaves a closed Issue in its column when a Duplicate is added" do
      user = create(:user)
      project = create(:issues_project, user:)
      closed = create(:issue, user:, project:, status: :done)
      original = create(:issue, user:, project:)
      login_as(user)

      post(
        issue_links_path(closed),
        params: link_params("duplicate_of", original)
      )

      expect(placed_update(user, closed)["target"])
        .to eq(Issues::BoardComponent.column_id(project, "done"))
      expect(closed.reload.status).to eq("done")
    end

    it "updates the Cards that a Duplicate add left unblocked" do
      user = create(:user)
      project = create(:issues_project, user:)
      a, b, waits = create_list(:issue, 3, user:, project:)
      create(:issues_link, source_issue: a, target_issue: waits)
      login_as(user)

      post(issue_links_path(a), params: link_params("duplicate_of", b))

      expect(places(user).size).to eq(2)
      expect(blocker_updates(user).map { it["target"] }).to eq(
        [Issues::IssueCardComponent.target_id(waits)]
      )
      expect(a.reload.status).to eq("cancelled")
    end

    it "updates the open Boards when a link is removed" do
      user = create(:user)
      project = create(:issues_project, user:)
      a, b = create_pair(:issue, user:, project:)
      link = create(:issues_link, source_issue: a, target_issue: b)
      login_as(user)

      delete(issue_link_path(b, link))

      expect(places(user).size).to eq(2)
      placed = places(user).find do
        it.card.has_css?("##{Issues::IssueCardComponent.target_id(b)}")
      end
      expect(placed.card).to have_no_css("[data-role=blocked-indicator]")
      expect(Issues::Link.count).to eq(0)
      expect(timeline_appends(user).map { it["target"] }).to eq(
        [
          Issues::TimelineComponent.list_id(a),
          Issues::TimelineComponent.list_id(b)
        ]
      )
    end

    it "updates the link rows of both Issues when a link is added" do
      user = create(:user)
      project = create(:issues_project, user:)
      a, b = create_pair(:issue, user:, project:)
      login_as(user)

      post(issue_links_path(b), params: link_params("blocked_by", a))

      expect(link_rows_updates(user, a).sole.card)
        .to have_css("li", text: b.identifier)
      expect(link_rows_updates(user, a).sole.card)
        .to have_css("h3", text: "Blocks")
      expect(link_rows_updates(user, b).sole.card)
        .to have_css("li", text: a.identifier)
    end

    it "updates the link rows of both Issues on removal from the source" do
      user = create(:user)
      project = create(:issues_project, user:)
      a, b = create_pair(:issue, user:, project:)
      link = create(:issues_link, source_issue: a, target_issue: b)
      login_as(user)

      delete(issue_link_path(a, link))

      expect(link_rows_updates(user, a).sole.card).to have_no_css("li")
      expect(link_rows_updates(user, b).sole.card).to have_no_css("li")
    end

    it "updates the link rows of both Issues on removal from the target" do
      user = create(:user)
      project = create(:issues_project, user:)
      a, b = create_pair(:issue, user:, project:)
      link = create(:issues_link, source_issue: a, target_issue: b)
      login_as(user)

      delete(issue_link_path(b, link))

      expect(link_rows_updates(user, a).sole.card).to have_no_css("li")
      expect(link_rows_updates(user, b).sole.card).to have_no_css("li")
    end

    it "sends nothing when an add is refused" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      create(:issues_link, source_issue: a, target_issue: b)
      login_as(user)

      post(issue_links_path(a), params: link_params("blocks", b))

      expect(response).to have_http_status(:unprocessable_content)
      expect(live_updates(user)).to be_empty
      expect(Issues::Link.count).to eq(1)
    end

    it "keeps the new link and redirects when the broadcast raises" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      login_as(user)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      post(issue_links_path(a), params: link_params("blocks", b))

      expect(response).to redirect_to(issue_path(a))
      expect(Issues::Link.sole.target_issue).to eq(b)
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{a.id} broadcast failed: cable down")
    end

    it "keeps the new link and redirects when an append fails" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      login_as(user)
      allow(Turbo::StreamsChannel).to receive(:broadcast_append_to)
        .and_raise(RuntimeError, "cable down")
      allow(Rails.logger).to receive(:warn)

      post(issue_links_path(a), params: link_params("blocks", b))

      expect(response).to redirect_to(issue_path(a))
      expect(Issues::Link.sole.target_issue).to eq(b)
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{a.id} broadcast failed: cable down")
    end

    it "keeps the removal and redirects when the broadcast raises" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      link = create(:issues_link, source_issue: a, target_issue: b)
      login_as(user)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      delete(issue_link_path(a, link))

      expect(response).to redirect_to(issue_path(a))
      expect(Issues::Link.count).to eq(0)
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{a.id} broadcast failed: cable down")
    end
  end

  describe "activity entries" do
    def timeline_page
      html = response.body[
        %r{target="issue_timeline"><template>(.*?)</template>}m, 1
      ]
      Capybara.string(html)
    end

    def sentences(issue)
      issue.activity_entries.order(:id).map do
        [it.kind, it.link_reading, it.other_issue_identifier]
      end
    end

    it "writes an entry on both Issues when a Blocks link is added" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      login_as(user)

      post(issue_links_path(a), params: link_params("blocks", b))

      expect(sentences(a)).to eq(
        [["link_added", "Blocks", b.identifier]]
      )
      expect(sentences(b)).to eq(
        [["link_added", "Blocked by", a.identifier]]
      )
      expect(a.activity_entries.sole.api_token_name).to be_nil
    end

    it "writes the same entries when a Blocked by link is added" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      login_as(user)

      post(issue_links_path(b), params: link_params("blocked_by", a))

      expect(sentences(a)).to eq([["link_added", "Blocks", b.identifier]])
      expect(sentences(b)).to eq(
        [["link_added", "Blocked by", a.identifier]]
      )
    end

    it "writes Related on both Issues, and nothing for a bystander" do
      user = create(:user)
      a, b, c = create_list(:issue, 3, user:)
      login_as(user)

      post(issue_links_path(a), params: link_params("related", b))

      expect(sentences(a)).to eq([["link_added", "Related", b.identifier]])
      expect(sentences(b)).to eq([["link_added", "Related", a.identifier]])
      expect(c.activity_entries).to be_empty
    end

    it "writes the Duplicate readings and the status change" do
      user = create(:user)
      a, b = create_pair(:issue, user:, status: "ready")
      login_as(user)

      post(issue_links_path(a), params: link_params("duplicate_of", b))

      expect(sentences(a)).to eq([
        ["link_added", "Duplicate of", b.identifier],
        ["status_changed", nil, nil]
      ])
      expect(sentences(b)).to eq(
        [["link_added", "Duplicated by", a.identifier]]
      )
    end

    it "writes removed entries with the Duplicate readings" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      link = create(
        :issues_link, :duplicate, source_issue: a, target_issue: b
      )
      login_as(user)

      delete(issue_link_path(a, link))

      expect(sentences(a)).to eq(
        [["link_removed", "Duplicate of", b.identifier]]
      )
      expect(sentences(b)).to eq(
        [["link_removed", "Duplicated by", a.identifier]]
      )
    end

    it "writes nothing for a refused link" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      create(:issues_link, source_issue: a, target_issue: b)
      login_as(user)

      post(issue_links_path(a), params: link_params("blocks", b))

      expect(response).to have_http_status(:unprocessable_content)
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "writes removed entries on both Issues when a link is removed" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      link = create(:issues_link, source_issue: a, target_issue: b)
      login_as(user)

      delete(issue_link_path(a, link))

      expect(Issues::Link.count).to eq(0)
      expect(sentences(a)).to eq(
        [["link_removed", "Blocks", b.identifier]]
      )
      expect(sentences(b)).to eq(
        [["link_removed", "Blocked by", a.identifier]]
      )
    end

    it "refreshes the Timeline with the new entry in the stream" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      login_as(user)

      post(
        issue_links_path(a),
        params: link_params("blocks", b), headers: turbo_stream_headers
      )

      expect(response.body).to include(
        '<turbo-stream action="replace" target="issue_links">',
        '<turbo-stream action="replace" target="issue_properties">',
        '<turbo-stream action="replace" target="issue_timeline">'
      )
      expect(timeline_page).to have_text(
        "Added a Blocks link to #{b.identifier}"
      )
    end

    it "refreshes the Timeline after a removal" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      link = create(:issues_link, source_issue: a, target_issue: b)
      login_as(user)

      delete(issue_link_path(a, link), headers: turbo_stream_headers)

      expect(response.body).to include(
        '<turbo-stream action="replace" target="issue_timeline">'
      )
      expect(timeline_page).to have_text(
        "Removed a Blocks link to #{b.identifier}"
      )
    end
  end
end
