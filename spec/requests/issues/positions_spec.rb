require "rails_helper"

RSpec.describe Issues::PositionsController do
  def order(project)
    project.issues.order(:position).to_a
  end

  def seed
    project = create(:issues_project, :with_issues)
    [project.user, project, order(project)]
  end

  describe "update" do
    it "places the issue before a target above it" do
      user, project, (a, b, c) = seed
      login_as(user)

      patch(issue_position_path(c), params: {target_id: b.id, side: "before"})

      expect(response).to have_http_status(:no_content)
      expect(order(project)).to eq([a, c, b])
    end

    it "places the issue after a target below it" do
      user, project, (a, b, c) = seed
      login_as(user)

      patch(issue_position_path(a), params: {target_id: b.id, side: "after"})

      expect(response).to have_http_status(:no_content)
      expect(order(project)).to eq([b, a, c])
    end

    it "places the issue next to a target that is not adjacent" do
      user, project, (a, b, c) = seed
      login_as(user)

      patch(issue_position_path(a), params: {target_id: c.id, side: "after"})

      expect(order(project)).to eq([b, c, a])
    end

    it "keeps the status and the other project untouched" do
      user, project, (a, b, c) = seed
      other = create(:issues_project, user:)
      bystander = create(:issue, user:, project: other)
      b.update!(status: :done)
      login_as(user)

      patch(issue_position_path(a), params: {target_id: b.id, side: "after"})

      expect(response).to have_http_status(:no_content)
      expect(a.reload.status).to eq("backlog")
      expect(b.reload.status).to eq("done")
      expect(bystander.reload.position).to eq(0)
      expect(order(project)).to eq([b, a, c])
    end

    it "redirects a signed-out visitor to sign in and changes nothing" do
      _user, project, (a, b, c) = seed

      patch(issue_position_path(a), params: {target_id: b.id, side: "after"})

      expect(response).to redirect_to(new_session_path)
      expect(order(project)).to eq([a, b, c])
    end

    it "answers 422 for a target in another project of mine" do
      user, project, (a, b, c) = seed
      other = create(:issues_project, user:)
      target = create(:issue, user:, project: other)
      login_as(user)

      patch(
        issue_position_path(a),
        params: {target_id: target.id, side: "after"}
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(order(project)).to eq([a, b, c])
      expect(target.reload.position).to eq(0)
    end

    it "answers 404 for another user's issue" do
      user, project, (a, b, c) = seed
      theirs = create(:issue)
      login_as(user)

      patch(
        issue_position_path(theirs),
        params: {target_id: b.id, side: "after"}
      )

      expect(response).to have_http_status(:not_found)
      expect(order(project)).to eq([a, b, c])
      expect(theirs.reload.position).to eq(0)
    end

    it "answers 404 for another user's target" do
      user, project, (a, b, c) = seed
      theirs = create(:issue)
      login_as(user)

      patch(
        issue_position_path(a),
        params: {target_id: theirs.id, side: "after"}
      )

      expect(response).to have_http_status(:not_found)
      expect(order(project)).to eq([a, b, c])
    end

    it "answers 422 for a side that is not before or after" do
      user, project, (a, b, c) = seed
      login_as(user)

      patch(issue_position_path(a), params: {target_id: b.id, side: "beside"})

      expect(response).to have_http_status(:unprocessable_content)
      expect(order(project)).to eq([a, b, c])
    end

    it "answers 422 for the issue itself as target" do
      user, project, (a, b, c) = seed
      login_as(user)

      patch(issue_position_path(a), params: {target_id: a.id, side: "after"})

      expect(response).to have_http_status(:unprocessable_content)
      expect(order(project)).to eq([a, b, c])
    end

    it "answers 400 for a missing side" do
      user, project, (a, b, c) = seed
      login_as(user)

      patch(issue_position_path(a), params: {target_id: b.id})

      expect(response).to have_http_status(:bad_request)
      expect(order(project)).to eq([a, b, c])
    end

    it "answers 400 for a missing target" do
      user, project, (a, b, c) = seed
      login_as(user)

      patch(issue_position_path(a), params: {side: "after"})

      expect(response).to have_http_status(:bad_request)
      expect(order(project)).to eq([a, b, c])
    end

    it "answers 400 for a side that is an array" do
      user, project, (a, b, c) = seed
      login_as(user)

      patch(
        issue_position_path(a), params: {target_id: b.id, side: %w[after]}
      )

      expect(response).to have_http_status(:bad_request)
      expect(order(project)).to eq([a, b, c])
    end

    it "answers 400 for a JSON null side" do
      user, project, (a, b, c) = seed
      login_as(user)

      patch(
        issue_position_path(a),
        params: {target_id: b.id, side: nil}.to_json,
        headers: {"CONTENT_TYPE" => "application/json"}
      )

      expect(response).to have_http_status(:bad_request)
      expect(order(project)).to eq([a, b, c])
    end

    it "answers 404 for an issue that does not exist" do
      user, _project, (_, b, _) = seed
      login_as(user)

      patch(issue_position_path(0), params: {target_id: b.id, side: "after"})

      expect(response).to have_http_status(:not_found)
    end
  end
end
