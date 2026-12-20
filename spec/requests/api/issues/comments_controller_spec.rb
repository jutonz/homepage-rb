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
      append = timeline_appends(user).sole
      expect(append["target"]).to eq(Issues::TimelineComponent.list_id(issue))
      expect(append.card).to have_css(
        "li##{Issues::CommentComponent.item_id(comment)}", text: "via CLI"
      )
      expect(live_updates(user).size).to eq(1)
    end

    it "keeps the Comment and the 201 when the append fails" do
      user = create(:user)
      issue = create(:issue, user:)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      post(
        "/api/issues/#{issue.identifier}/comments",
        params: {comment: {body: "Hi"}},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:created)
      expect(json_response).to eql({"comment" => shape(Issues::Comment.sole)})
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: cable down")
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
      expect(live_updates(user)).to be_empty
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

  describe "update" do
    def patch_comment(issue, id, body:, headers:)
      patch(
        "/api/issues/#{issue.identifier}/comments/#{id}",
        params: {comment: {body:}},
        headers:
      )
    end

    it "replaces only the body and answers the Comment entry" do
      user = create(:user)
      past = 1.day.ago.change(nsec: 123_456_789).round(6)
      issue = create(:issue, user:, updated_at: past)
      comment = create(
        :issues_comment,
        issue:, created_at: past, updated_at: past, api_token_name: "claude"
      )
      sibling = create(:issues_comment, issue:, body: "Sibling")
      other = create(:user)
      entries = issue.activity_entries.count

      patch_comment(
        issue, comment.id,
        body: "Äpfel ✓\r\n# h", headers: api_headers_for(user, name: "CLI")
      )

      comment.reload
      expect(response).to have_http_status(:ok)
      expect(json_response).to eql({"comment" => shape(comment)})
      expect(comment.body).to eq("Äpfel ✓\n# h")
      expect(comment.edited?).to be(true)
      expect(json_response["comment"]["via"]).to eql("claude")
      expect(sibling.reload.body).to eq("Sibling")
      expect(issue.reload.updated_at).to eq(past)
      expect(issue.activity_entries.count).to eq(entries)
      update = live_updates(user).sole
      expect(update["action"]).to eq("replace")
      expect(update["method"]).to eq("morph")
      expect(update["target"]).to eq(Issues::CommentComponent.item_id(comment))
      expect(update.card).to have_css("li", text: "Äpfel ✓")
      expect(update.card).to have_text("edited")
      expect(update.card).to have_text("via claude")
      expect(live_updates(other)).to be_empty
    end

    it "keeps a null via under a session cookie" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:)
      login_as(user)

      patch(
        "/api/issues/#{issue.identifier}/comments/#{comment.id}",
        params: {comment: {body: "New"}}
      )

      expect(response).to have_http_status(:ok)
      expect(json_response["comment"]["via"]).to be_nil
      expect(comment.reload.body).to eq("New")
      expect(comment_updates(user, comment).sole.card).to have_text("New")
    end

    it "keeps a null via when a token edits" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:, api_token_name: nil)

      patch_comment(
        issue, comment.id, body: "New", headers: api_headers_for(user)
      )

      expect(json_response["comment"]["via"]).to be_nil
    end

    it "stores a body of 25,000 characters unchanged" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:)

      patch_comment(
        issue, comment.id,
        body: "a" * 25_000, headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:ok)
      expect(comment.reload.body).to eq("a" * 25_000)
    end

    it "answers 422 for a body of 25,001 characters and keeps the old body" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:, body: "Old")

      patch_comment(
        issue, comment.id,
        body: "a" * 25_001, headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql(
        {"errors" => ["Body is too long (maximum is 25000 characters)"]}
      )
      expect(comment.reload.body).to eq("Old")
      expect(live_updates(user)).to be_empty
    end

    it "answers 422 for an empty body and keeps the old body" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:, body: "Old")

      patch_comment(
        issue, comment.id, body: "", headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql({"errors" => ["Body can't be blank"]})
      expect(comment.reload.body).to eq("Old")
      expect(live_updates(user)).to be_empty
    end

    it "answers 422 for a whitespace body and keeps the old body" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:, body: "Old")

      patch_comment(
        issue, comment.id, body: " \n", headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql({"errors" => ["Body can't be blank"]})
      expect(comment.reload.body).to eq("Old")
    end

    it "answers 200 and shows no edit for an identical body" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:, body: "Same")

      patch_comment(
        issue, comment.id, body: "Same", headers: api_headers_for(user)
      )

      comment.reload
      expect(response).to have_http_status(:ok)
      expect(json_response).to eql({"comment" => shape(comment)})
      expect(comment.edited?).to be(false)
      expect(live_updates(user)).to be_empty
    end

    it "sends no live update for a body that differs only by newlines" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:, body: "a\nb")

      patch_comment(
        issue, comment.id, body: "a\r\nb", headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:ok)
      expect(comment.reload.edited?).to be(false)
      expect(live_updates(user)).to be_empty
    end

    it "answers 200 and saves when the live update fails" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:, body: "Old")
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      patch_comment(
        issue, comment.id, body: "New", headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:ok)
      expect(json_response["comment"]["body"]).to eq("New")
      expect(comment.reload.body).to eq("New")
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: cable down")
    end

    it "edits a Comment on a done Issue" do
      user = create(:user)
      issue = create(:issue, user:, status: :done)
      comment = create(:issues_comment, issue:)

      patch_comment(
        issue, comment.id, body: "New", headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:ok)
      expect(comment.reload.body).to eq("New")
    end

    it "edits a Comment on a cancelled Issue" do
      user = create(:user)
      issue = create(:issue, user:, status: :cancelled)
      comment = create(:issues_comment, issue:)

      patch_comment(
        issue, comment.id, body: "New", headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:ok)
      expect(comment.reload.body).to eq("New")
    end

    it "answers 404 for a Comment id that does not exist" do
      user = create(:user)
      issue = create(:issue, user:)
      create(:issues_comment, issue:)

      patch_comment(
        issue, Issues::Comment.maximum(:id) + 1,
        body: "New", headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Comment not found"})
    end

    it "answers 404 for a Comment id beyond the bigint range" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:, body: "Old")

      patch_comment(
        issue, "99999999999999999999",
        body: "New", headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Comment not found"})
      expect(comment.reload.body).to eq("Old")
    end

    it "answers 404 for a Comment of another Issue and keeps it" do
      user = create(:user)
      issue = create(:issue, user:)
      sibling = create(:issue, :sibling_of, sibling: issue)
      mine = create(:issues_comment, issue:, body: "Mine")
      theirs = create(:issues_comment, issue: sibling, body: "Sibling")

      patch_comment(
        issue, theirs.id, body: "New", headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Comment not found"})
      expect([theirs.reload.body, mine.reload.body]).to eq(
        ["Sibling", "Mine"]
      )
    end

    it "answers 404 Comment not found for another user's Comment" do
      user = create(:user)
      issue = create(:issue, user:)
      other = create(:issues_comment, body: "Theirs")

      patch_comment(
        issue, other.id, body: "New", headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Comment not found"})
      expect(other.reload.body).to eq("Theirs")
    end

    it "answers 404 Issue not found for another user's Issue" do
      user = create(:user)
      other = create(:issues_comment, body: "Theirs")

      patch_comment(
        other.issue, other.id, body: "New", headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Issue not found"})
      expect(other.reload.body).to eq("Theirs")
    end

    it "answers 404 for a malformed Comment id and edits nothing" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:, body: "Old")
      headers = api_headers_for(user)

      replies = ["abc", "0", "-42", "#{comment.id}abc", "#{comment.id}%2F9"]
        .map do |id|
          patch_comment(issue, id, body: "New", headers:)
          [response.status, json_response]
        end

      expect(replies).to eq([[404, {"error" => "Comment not found"}]] * 5)
      expect(comment.reload.body).to eq("Old")
    end

    it "answers 404 for an Issue identifier that does not resolve" do
      user = create(:user)
      headers = api_headers_for(user)

      replies = ["NOPE-9", "garbage"].map do |identifier|
        patch(
          "/api/issues/#{identifier}/comments/1",
          params: {comment: {body: "New"}}, headers:
        )
        [response.status, json_response]
      end

      expect(replies).to eq([[404, {"error" => "Issue not found"}]] * 2)
    end

    it "names the Issue when the Issue and the Comment are both wrong" do
      patch(
        "/api/issues/NOPE-9/comments/999999",
        params: {comment: {body: "New"}},
        headers: api_headers_for(create(:user))
      )

      expect(json_response).to eql({"error" => "Issue not found"})
    end

    it "answers 404 for a missing Comment before it checks the body" do
      user = create(:user)
      issue = create(:issue, user:)

      patch(
        "/api/issues/#{issue.identifier}/comments/999999",
        params: {}.to_json,
        headers: api_headers_for(user).merge(
          "Content-Type" => "application/json"
        )
      )

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Comment not found"})
    end

    it "answers 400 for a request with no comment body" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:, body: "Old")
      headers = api_headers_for(user).merge(
        "Content-Type" => "application/json"
      )
      path = "/api/issues/#{issue.identifier}/comments/#{comment.id}"

      statuses = [
        {}, {text: "x"}, {comment: {x: 1}}, {comment: "s"}
      ].map do |payload|
        patch(path, params: payload.to_json, headers:)
        response.status
      end
      patch(path, params: {body: "x"}, headers: api_headers_for(user))
      statuses << response.status

      expect(statuses).to eq([400, 400, 400, 400, 400])
      expect(comment.reload.body).to eq("Old")
    end

    it "wraps a bare JSON body into a Comment, as create does" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:)

      patch(
        "/api/issues/#{issue.identifier}/comments/#{comment.id}",
        params: {body: "Bare"}.to_json,
        headers: api_headers_for(user).merge(
          "Content-Type" => "application/json"
        )
      )

      expect(response).to have_http_status(:ok)
      expect(comment.reload.body).to eq("Bare")
    end

    it "answers 401 with no credential and keeps the Comment" do
      comment = create(:issues_comment, body: "Old")

      patch(
        "/api/issues/#{comment.issue.identifier}/comments/#{comment.id}",
        params: {comment: {body: "New"}}
      )

      expect(response).to have_http_status(:unauthorized)
      expect(comment.reload.body).to eq("Old")
    end

    it "answers 401 for a token that does not exist" do
      comment = create(:issues_comment, body: "Old")

      patch(
        "/api/issues/#{comment.issue.identifier}/comments/#{comment.id}",
        params: {comment: {body: "New"}},
        headers: {"Authorization" => "Bearer nope"}
      )

      expect(response).to have_http_status(:unauthorized)
      expect(comment.reload.body).to eq("Old")
    end
  end

  describe "destroy" do
    def delete_comment(issue, id, headers:)
      delete(
        "/api/issues/#{issue.identifier}/comments/#{id}",
        headers:
      )
    end

    it "deletes the Comment and answers its entry" do
      user = create(:user)
      past = 1.day.ago.change(nsec: 123_456_789).round(6)
      issue = create(:issue, user:, updated_at: past)
      comment = create(
        :issues_comment, issue:, api_token_name: "claude", body: "Doomed"
      )
      sibling = create(:issues_comment, issue:, body: "Sibling")
      bystander = create(:issues_comment, body: "Bystander")
      entries = issue.activity_entries.count
      expected = shape(comment)

      delete_comment(issue, comment.id, headers: api_headers_for(user))

      expect(response).to have_http_status(:ok)
      expect(json_response).to eql({"comment" => expected})
      expect(json_response["comment"]["via"]).to eql("claude")
      expect(Issues::Comment.exists?(comment.id)).to be(false)
      expect(sibling.reload.body).to eq("Sibling")
      expect(bystander.reload.body).to eq("Bystander")
      expect(issue.reload.updated_at).to eq(past)
      expect(issue.activity_entries.count).to eq(entries)
      expect(live_update_actions(user)).to eq(["remove"])
      expect(timeline_removals(user).sole["target"])
        .to eq(Issues::CommentComponent.item_id(comment))
      expect(live_updates(bystander.issue.user)).to be_empty
    end

    it "deletes and answers as before when the live update fails" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      delete_comment(issue, comment.id, headers: api_headers_for(user))

      expect(response).to have_http_status(:ok)
      expect(json_response["comment"]["id"]).to eq(comment.id)
      expect(Issues::Comment.exists?(comment.id)).to be(false)
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: cable down")
    end

    it "gives a null via for a Comment made in the web app" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:, api_token_name: nil)

      delete_comment(issue, comment.id, headers: api_headers_for(user))

      expect(response).to have_http_status(:ok)
      expect(json_response["comment"]["via"]).to be_nil
      expect(Issues::Comment.exists?(comment.id)).to be(false)
    end

    it "deletes a Comment under a session cookie" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:)
      login_as(user)

      delete("/api/issues/#{issue.identifier}/comments/#{comment.id}")

      expect(response).to have_http_status(:ok)
      expect(Issues::Comment.exists?(comment.id)).to be(false)
    end

    it "deletes a Comment on a done Issue" do
      user = create(:user)
      issue = create(:issue, user:, status: :done)
      comment = create(:issues_comment, issue:)

      delete_comment(issue, comment.id, headers: api_headers_for(user))

      expect(response).to have_http_status(:ok)
      expect(Issues::Comment.exists?(comment.id)).to be(false)
    end

    it "deletes a Comment on a cancelled Issue" do
      user = create(:user)
      issue = create(:issue, user:, status: :cancelled)
      comment = create(:issues_comment, issue:)

      delete_comment(issue, comment.id, headers: api_headers_for(user))

      expect(response).to have_http_status(:ok)
      expect(Issues::Comment.exists?(comment.id)).to be(false)
    end

    it "drops the Comment from the index and the Timeline" do
      user = create(:user)
      issue = create(:issue, user:)
      t = Time.zone.parse("2026-12-08 12:00")
      first = create(:issues_comment, issue:, body: "Keep one", created_at: t)
      doomed = create(
        :issues_comment, issue:, body: "Doomed body", created_at: t + 1.minute
      )
      last = create(
        :issues_comment, issue:, body: "Keep two", created_at: t + 2.minutes
      )
      headers = api_headers_for(user)

      delete_comment(issue, doomed.id, headers:)
      get("/api/issues/#{issue.identifier}/comments", headers:)
      listed = json_response["comments"].map { it["id"] }
      login_as(user)
      get("/issues/#{issue.id}")

      expect(listed).to eq([first.id, last.id])
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Keep one", "Keep two")
      expect(response.body).not_to include("Doomed body")
    end

    it "answers 404 for a repeat delete" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:)
      headers = api_headers_for(user)

      delete_comment(issue, comment.id, headers:)
      first = response.status
      delete_comment(issue, comment.id, headers:)

      expect(first).to eq(200)
      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Comment not found"})
    end

    it "answers 404 for an unknown Comment id and deletes nothing" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:)
      headers = api_headers_for(user)

      replies = [comment.id + 1, "99999999999999999999"].map do |id|
        delete_comment(issue, id, headers:)
        [response.status, json_response]
      end

      expect(replies).to eq([[404, {"error" => "Comment not found"}]] * 2)
      expect(Issues::Comment.exists?(comment.id)).to be(true)
      expect(live_updates(user)).to be_empty
    end

    it "answers 404 for a malformed Comment id and deletes nothing" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:)
      id = comment.id
      headers = api_headers_for(user)
      ids = [
        "0", "-1", "abc", "#{id}abc", "#{id}.5", "#{id}.json", "0#{id}",
        "#{id}%2F9"
      ]

      replies = ids.map do |bad|
        delete_comment(issue, bad, headers:)
        [response.status, json_response]
      end

      expect(replies).to eq([[404, {"error" => "Comment not found"}]] * 8)
      expect(Issues::Comment.exists?(id)).to be(true)
      expect(live_updates(user)).to be_empty
    end

    it "answers 404 for a Comment of another Issue and keeps both" do
      user = create(:user)
      issue = create(:issue, user:)
      sibling = create(:issue, :sibling_of, sibling: issue)
      mine = create(:issues_comment, issue:)
      theirs = create(:issues_comment, issue: sibling)

      delete_comment(issue, theirs.id, headers: api_headers_for(user))

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Comment not found"})
      expect(Issues::Comment.where(id: [mine.id, theirs.id]).count).to eq(2)
      expect(live_updates(user)).to be_empty
    end

    it "answers 404 Comment not found for another user's Comment" do
      user = create(:user)
      issue = create(:issue, user:)
      other = create(:issues_comment)

      delete_comment(issue, other.id, headers: api_headers_for(user))

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Comment not found"})
      expect(Issues::Comment.exists?(other.id)).to be(true)
      expect(live_updates(user)).to be_empty
      expect(live_updates(other.issue.user)).to be_empty
    end

    it "answers 404 Issue not found for a bad identifier" do
      user = create(:user)
      other = create(:issues_comment)
      headers = api_headers_for(user)

      delete("/api/issues/NOPE-9/comments/1", headers:)
      unknown = [response.status, json_response]
      delete_comment(other.issue, other.id, headers:)
      foreign = [response.status, json_response]
      delete("/api/issues/NOPE-9/comments/999999", headers:)
      both = [response.status, json_response]

      expect([unknown, foreign, both])
        .to eq([[404, {"error" => "Issue not found"}]] * 3)
      expect(Issues::Comment.exists?(other.id)).to be(true)
      expect(live_updates(user)).to be_empty
      expect(live_updates(other.issue.user)).to be_empty
    end

    it "answers 401 with no credential and keeps the Comment" do
      comment = create(:issues_comment)

      delete(
        "/api/issues/#{comment.issue.identifier}/comments/#{comment.id}"
      )

      expect(response).to have_http_status(:unauthorized)
      expect(Issues::Comment.exists?(comment.id)).to be(true)
    end

    it "answers 401 for a token that does not exist" do
      comment = create(:issues_comment)

      delete(
        "/api/issues/#{comment.issue.identifier}/comments/#{comment.id}",
        headers: {"Authorization" => "Bearer nope"}
      )

      expect(response).to have_http_status(:unauthorized)
      expect(Issues::Comment.exists?(comment.id)).to be(true)
    end

    it "follows destroy? and not update?" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:)
      allow_any_instance_of(Issues::CommentPolicy)
        .to receive_messages(destroy?: false, update?: true)

      delete_comment(issue, comment.id, headers: api_headers_for(user))

      expect(response).not_to have_http_status(:ok)
      expect(Issues::Comment.exists?(comment.id)).to be(true)
    end
  end

  describe "route constraint" do
    it "answers 404 when a dotted Comment id edits" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:, body: "Old")
      headers = api_headers_for(user)

      replies = [".5", ".json"].map do |suffix|
        patch(
          "/api/issues/#{issue.identifier}/comments/#{comment.id}#{suffix}",
          params: {comment: {body: "New"}}, headers:
        )
        [response.status, json_response]
      end

      expect(replies).to eq([[404, {"error" => "Comment not found"}]] * 2)
      expect(comment.reload.body).to eq("Old")
    end

    it "still answers the index with a .json suffix" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:)

      get(
        "/api/issues/#{issue.identifier}/comments.json",
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:ok)
      expect(json_response["comments"].map { it["id"] }).to eq([comment.id])
    end
  end
end
