require "rails_helper"

RSpec.describe Api::Issues::CommentsController do
  def shape(comment)
    {
      "id" => comment.id,
      "body" => comment.body,
      "created_at" => comment.created_at.as_json,
      "updated_at" => comment.updated_at.as_json,
      "via" => comment.api_token_name
    }
  end

  describe "index" do
    it "lists Comments oldest first, with no Activity entries" do
      user = create(:user)
      issue = create(:issue, user:)
      t = Time.zone.parse("2026-12-08 12:00")
      late = create(:issues_comment, issue:, created_at: t + 1.minute)
      early = create(
        :issues_comment, issue:, created_at: t, api_token_name: "CLI"
      )
      create(:issues_activity_entry, issue:)
      create(:issues_comment)

      get(
        "/api/issues/#{issue.identifier}/comments",
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:ok)
      expect(json_response).to eql(
        {"comments" => [shape(early), shape(late)]}
      )
    end

    it "gives an empty list for an Issue with no Comments" do
      user = create(:user)
      issue = create(:issue, user:)

      get(
        "/api/issues/#{issue.identifier}/comments",
        headers: api_headers_for(user)
      )

      expect(json_response).to eql({"comments" => []})
    end

    it "answers 404 for another user's Issue" do
      user = create(:user)
      other = create(:issue)
      create(:issues_comment, issue: other)

      get(
        "/api/issues/#{other.identifier}/comments",
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Issue not found"})
    end

    it "answers 404 for an unknown Issue" do
      get(
        "/api/issues/NOPE-9/comments",
        headers: api_headers_for(create(:user))
      )

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Issue not found"})
    end

    it "answers 401 with no credential" do
      issue = create(:issue)

      get("/api/issues/#{issue.identifier}/comments")

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "create" do
    it "stores the Comment with the token name and answers 201" do
      user = create(:user)
      issue = create(:issue, user:)

      post(
        "/api/issues/#{issue.identifier}/comments",
        params: {comment: {body: "Hello\r\nthere"}},
        headers: api_headers_for(user, name: "CLI")
      )

      comment = Issues::Comment.sole
      expect(response).to have_http_status(:created)
      expect(json_response).to eql({"comment" => shape(comment)})
      expect(json_response["comment"]["via"]).to eql("CLI")
      expect(comment.body).to eq("Hello\nthere")
      expect(comment.issue).to eq(issue)
      expect(issue.activity_entries).to be_empty
    end

    it "stores a body of 25,000 characters unchanged" do
      user = create(:user)
      issue = create(:issue, user:)

      post(
        "/api/issues/#{issue.identifier}/comments",
        params: {comment: {body: "a" * 25_000}},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:created)
      expect(issue.comments.pluck(:body)).to eq(["a" * 25_000])
    end

    it "gives a null via under a session cookie" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)

      post(
        "/api/issues/#{issue.identifier}/comments",
        params: {comment: {body: "Hi"}}
      )

      expect(response).to have_http_status(:created)
      expect(json_response["comment"]["via"]).to be_nil
    end

    it "answers 422 for a blank body and saves nothing" do
      user = create(:user)
      issue = create(:issue, user:)

      post(
        "/api/issues/#{issue.identifier}/comments",
        params: {comment: {body: " \n"}},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql({"errors" => ["Body can't be blank"]})
      expect(Issues::Comment.count).to eq(0)
    end

    it "answers 422 for an over-long body and saves nothing" do
      user = create(:user)
      issue = create(:issue, user:)

      post(
        "/api/issues/#{issue.identifier}/comments",
        params: {comment: {body: "a" * 25_001}},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql(
        {"errors" => ["Body is too long (maximum is 25000 characters)"]}
      )
      expect(Issues::Comment.count).to eq(0)
    end

    it "answers 404 for another user's Issue and saves nothing" do
      other = create(:issue)

      post(
        "/api/issues/#{other.identifier}/comments",
        params: {comment: {body: "Hi"}},
        headers: api_headers_for(create(:user))
      )

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Issue not found"})
      expect(Issues::Comment.count).to eq(0)
    end

    it "answers 401 with no credential and saves nothing" do
      issue = create(:issue)

      post(
        "/api/issues/#{issue.identifier}/comments",
        params: {comment: {body: "Hi"}}
      )

      expect(response).to have_http_status(:unauthorized)
      expect(Issues::Comment.count).to eq(0)
    end
  end
end
