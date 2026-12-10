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

    it "changes the parent and writes a changed entry" do
      parent, child = family
      fresh = create(:issue, :sibling_of, sibling: parent)
      child.update!(parent:)

      patch(issue_parent_path(child), params: {parent_id: fresh.id})

      expect(child.reload.parent).to eq(fresh)
      expect(entries(child)).to eq(
        [["parent_changed", parent.identifier, fresh.identifier]]
      )
    end

    it "changes nothing and writes no entry for the current parent" do
      parent, child = family
      child.update!(parent:)

      patch(issue_parent_path(child), params: {parent_id: parent.id})

      expect(response).to redirect_to(issue_path(child))
      expect(child.reload.parent).to eq(parent)
      expect(Issues::ActivityEntry.count).to eq(0)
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

    it "writes no entry when the issue has no parent" do
      _, child = family

      delete(issue_parent_path(child))

      expect(response).to redirect_to(issue_path(child))
      expect(Issues::ActivityEntry.count).to eq(0)
    end
  end
end
