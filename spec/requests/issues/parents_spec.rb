require "rails_helper"

RSpec.describe Issues::ParentsController do
  def family
    parent = create(:issue, project_key: "WEB")
    child = create(:issue, :sibling_of, sibling: parent)
    login_as(parent.user)
    [parent, child]
  end

  def alert
    page.find("[data-flash-type='alert']").text.squish
  end

  describe "update" do
    it "answers 204 and saves the parent for a Turbo request" do
      parent, child = family

      patch(
        issue_parent_path(child),
        params: {parent_id: parent.id},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:no_content)
      expect(response.body).to be_empty
      expect(child.reload.parent).to eq(parent)
      expect(panel_update(parent.user)["target"])
        .to eq(Issues::PropertiesPanelComponent.container_id(child))
    end

    it "answers 422 with an alert stream for a missing parent" do
      _, child = family
      theirs = create(:issue)

      patch(
        issue_parent_path(child),
        params: {parent_id: theirs.id},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(alert_stream).to eq(
        ["append", "flash-stack-alert", "Parent not found"]
      )
      expect(child.reload.parent_id).to be_nil
    end

    it "answers 422 with an alert stream for an invalid parent" do
      parent, child = family
      other = create(:issue, user: parent.user)

      patch(
        issue_parent_path(child),
        params: {parent_id: other.id},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(alert_stream.last)
        .to include("Parent must be in the same Project")
      expect(child.reload.parent_id).to be_nil
    end

    it "redirects a signed-out visitor and keeps the parent" do
      parent = create(:issue)
      child = create(:issue, :sibling_of, sibling: parent)
      other = create(:issue, :sibling_of, sibling: parent)
      child.update!(parent:)

      patch(issue_parent_path(child), params: {parent_id: other.id})

      expect(response).to redirect_to(new_session_path)
      expect(child.reload.parent_id).to eq(parent.id)
    end

    it "sets the parent and writes one entry on the sub-issue" do
      parent, child = family
      bystander = create(:issue, :sibling_of, sibling: parent)

      patch(issue_parent_path(child), params: {parent_id: parent.id})

      expect(response).to redirect_to(issue_path(child))
      expect(response).to have_http_status(:see_other)
      expect(flash).to be_empty
      expect(child.reload.parent).to eq(parent)
      expect(entries(child)).to eq([["parent_changed", nil, parent.identifier]])
      expect(parent.activity_entries).to be_empty
      expect(bystander.reload.parent_id).to be_nil
    end

    it "sets a Done Issue as parent and keeps its status" do
      done, child = family
      done.update!(status: :done)

      patch(issue_parent_path(child), params: {parent_id: done.id})

      expect(flash).to be_empty
      expect(child.reload.parent).to eq(done)
      expect(done.reload.status).to eq("done")
    end

    it "sets a Cancelled Issue as parent and keeps its status" do
      parent, child = family
      gone = create(:issue, :sibling_of, sibling: parent, status: :cancelled)

      patch(issue_parent_path(child), params: {parent_id: gone.id})

      expect(flash).to be_empty
      expect(child.reload.parent).to eq(gone)
      expect(gone.reload.status).to eq("cancelled")
    end

    it "sends a Live update for the Issue page after a set" do
      parent, child = family

      patch(issue_parent_path(child), params: {parent_id: parent.id})

      updates = live_updates(parent.user)
      expect(updates.map { it["action"] }).to eq(
        %w[
          place_card replace replace update update_card replace update
          append update
        ]
      )
      expect(panel_update(parent.user)["target"])
        .to eq(Issues::PropertiesPanelComponent.container_id(child))
      expect(panel_update(parent.user).card).to have_text(parent.title)
      expect(sub_issues_updates(parent.user, parent).sole.card)
        .to have_css("li#sub_issue_row_issue_#{child.id}")
      card = update_cards(parent.user).sole
      expect(card["target"])
        .to eq(Issues::IssueCardComponent.target_id(parent))
      expect(card.card).to have_css("[data-role=sub-issue-progress]")
      append = timeline_appends(parent.user).sole
      expect(append["target"])
        .to eq(Issues::TimelineComponent.list_id(child))
      expect(append.card).to have_css(
        "li#activity_entry_#{child.activity_entries.sole.id}",
        text: parent.identifier
      )
    end

    it "updates both Parents when the Sub-issue moves between them" do
      parent, child = family
      fresh = create(:issue, :sibling_of, sibling: parent)
      child.update!(parent:)

      patch(issue_parent_path(child), params: {parent_id: fresh.id})

      targets = update_cards(parent.user).map { it["target"] }
      expect(targets).to contain_exactly(
        Issues::IssueCardComponent.target_id(parent),
        Issues::IssueCardComponent.target_id(fresh)
      )
    end

    it "sends a panel that shows the new parent and not the old one" do
      parent, child = family
      fresh = create(:issue, :sibling_of, sibling: parent)
      child.update!(parent:)

      patch(issue_parent_path(child), params: {parent_id: fresh.id})

      panel = panel_update(parent.user).card
      expect(panel).to have_text(fresh.identifier)
      expect(panel).to have_no_text(parent.identifier)
    end

    it "sends no Live update when the parent is refused" do
      parent, child = family
      child.update!(parent:)

      patch(issue_parent_path(parent), params: {parent_id: child.id})

      expect(response).to redirect_to(issue_path(parent))
      expect(parent.reload.parent_id).to be_nil
      expect(live_updates(parent.user)).to be_empty
    end

    it "sends no Live update for a parent the user cannot see" do
      _, child = family
      theirs = create(:issue)

      patch(issue_parent_path(child), params: {parent_id: theirs.id})

      expect(child.reload.parent_id).to be_nil
      expect(live_updates(child.user)).to be_empty
    end

    it "saves the parent and redirects when the broadcast raises" do
      parent, child = family
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      patch(issue_parent_path(child), params: {parent_id: parent.id})

      expect(response).to redirect_to(issue_path(child))
      expect(flash[:alert]).to be_nil
      expect(child.reload.parent).to eq(parent)
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{child.id} broadcast failed: cable down")
    end

    it "changes the parent and writes a changed entry" do
      parent, child = family
      fresh = create(:issue, :sibling_of, sibling: parent)
      child.update!(parent:)

      patch(issue_parent_path(child), params: {parent_id: fresh.id})

      expect(child.reload.parent).to eq(fresh)
      expect(entries(child)).to eq(
        [["parent_changed", parent.identifier, fresh.identifier]]
      )
      append = timeline_appends(parent.user).sole
      expect(append["target"])
        .to eq(Issues::TimelineComponent.list_id(child))
      expect(append.card).to have_css(
        "li#activity_entry_#{child.activity_entries.sole.id}",
        text: fresh.identifier
      )
    end

    it "changes nothing and writes no entry for the current parent" do
      parent, child = family
      child.update!(parent:)

      patch(issue_parent_path(child), params: {parent_id: parent.id})

      expect(response).to redirect_to(issue_path(child))
      expect(child.reload.parent).to eq(parent)
      expect(Issues::ActivityEntry.count).to eq(0)
      expect(live_update_actions(child.user))
        .to eq([*LiveUpdates::ALL_ACTIONS, "update_card", "update"])
      expect(timeline_appends(child.user)).to be_empty
    end

    it "refuses a parent in another project with an alert" do
      parent, child = family
      other = create(:issue, user: parent.user)

      patch(issue_parent_path(child), params: {parent_id: other.id})

      expect(response).to redirect_to(issue_path(child))
      follow_redirect!
      expect(alert).to include("Parent must be in the same Project")
      expect(child.reload.parent_id).to be_nil
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "refuses a loop with an alert and keeps the old parent" do
      parent, child = family
      child.update!(parent:)

      patch(issue_parent_path(parent), params: {parent_id: child.id})

      expect(response).to redirect_to(issue_path(parent))
      follow_redirect!
      expect(alert).to include(
        "Parent cannot be this Issue or one of its Sub-issues"
      )
      expect(parent.reload.parent_id).to be_nil
      expect(child.reload.parent).to eq(parent)
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "refuses another user's issue with an alert" do
      _, child = family
      theirs = create(:issue)

      patch(issue_parent_path(child), params: {parent_id: theirs.id})

      expect(response).to redirect_to(issue_path(child))
      follow_redirect!
      expect(alert).to eq("Parent not found")
      expect(child.reload.parent_id).to be_nil
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "refuses a request that names no parent with an alert" do
      _, child = family

      patch(issue_parent_path(child))

      expect(response).to redirect_to(issue_path(child))
      follow_redirect!
      expect(alert).to eq("Parent not found")
      expect(child.reload.parent_id).to be_nil
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "answers 404 for another user's issue" do
      create(:user).then { login_as(it) }
      theirs, other = create_pair(:issue)

      patch(issue_parent_path(theirs), params: {parent_id: other.id})

      expect(response).to have_http_status(:not_found)
      expect(theirs.reload.parent_id).to be_nil
    end
  end

  describe "destroy" do
    it "answers 204 and clears the parent for a Turbo request" do
      parent, child = family
      child.update!(parent:)

      delete(issue_parent_path(child), headers: turbo_stream_headers)

      expect(response).to have_http_status(:no_content)
      expect(response.body).to be_empty
      expect(child.reload.parent_id).to be_nil
      expect(panel_update(parent.user).card).to have_no_text(parent.title)
    end

    it "redirects a signed-out visitor and keeps the parent" do
      parent = create(:issue)
      child = create(:issue, :sibling_of, sibling: parent)
      child.update!(parent:)

      delete(issue_parent_path(child))

      expect(response).to redirect_to(new_session_path)
      expect(child.reload.parent_id).to eq(parent.id)
    end

    it "removes the parent and writes a removed entry naming it" do
      parent, child = family
      child.update!(parent:)
      other_child = create(:issue, :sibling_of, sibling: parent, parent:)

      delete(issue_parent_path(child))

      expect(response).to redirect_to(issue_path(child))
      expect(response).to have_http_status(:see_other)
      expect(child.reload.parent_id).to be_nil
      expect(entries(child)).to eq([["parent_changed", parent.identifier, nil]])
      expect(other_child.reload.parent).to eq(parent)
    end

    it "sends a Live update that clears the parent in the panel" do
      parent, child = family
      child.update!(parent:)

      delete(issue_parent_path(child))

      updates = live_updates(parent.user)
      expect(updates.map { it["action"] }).to eq(
        %w[
          place_card replace replace update update_card replace update
          append update
        ]
      )
      expect(sub_issues_updates(parent.user, parent).sole.card)
        .to have_no_css("li")
      expect(panel_update(parent.user)["target"])
        .to eq(Issues::PropertiesPanelComponent.container_id(child))
      expect(panel_update(parent.user).card).to have_no_text(parent.title)
      expect(panel_update(parent.user).card).to have_button("Add parent")
      expect(timeline_appends(parent.user).sole.card).to have_css(
        "li#activity_entry_#{child.activity_entries.sole.id}"
      )
      card = update_cards(parent.user).sole
      expect(card["target"])
        .to eq(Issues::IssueCardComponent.target_id(parent))
      expect(card.card).to have_no_css(
        "[data-role=sub-issue-progress]", visible: :all
      )
    end

    it "writes no entry when the issue has no parent" do
      _, child = family

      delete(issue_parent_path(child))

      expect(response).to redirect_to(issue_path(child))
      expect(Issues::ActivityEntry.count).to eq(0)
    end
  end
end
