require "rails_helper"

RSpec.describe Issues::CommentsController do
  def stream_page
    Capybara.string(response.body[%r{<template>(.*)</template>}m, 1])
  end

  describe "create" do
    it "redirects a signed-out visitor and saves nothing" do
      issue = create(:issue)

      post(issue_comments_path(issue), params: {comment: {body: "Hi"}})

      expect(response).to redirect_to(new_session_path)
      expect(Issues::Comment.count).to eq(0)
    end

    it "swaps the Timeline in place with the rendered Markdown" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)

      post(
        issue_comments_path(issue),
        params: {comment: {body: "**bold**"}},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(response.body).to include(
        '<turbo-stream action="replace" target="issue_timeline">'
      )
      comment = Issues::Comment.sole
      expect(comment.issue).to eq(issue)
      expect(comment.api_token_name).to be_nil
      expect(stream_page).to have_css("#issue_timeline strong", text: "bold")
      expect(issue.activity_entries).to be_empty
      append = timeline_appends(user).sole
      expect(append["target"]).to eq(Issues::TimelineComponent.list_id(issue))
      expect(append.card).to have_css(
        "li##{Issues::CommentComponent.item_id(comment)} strong",
        text: "bold"
      )
      expect(live_updates(user).size).to eq(1)
    end

    it "keeps the Comment and the response when the append fails" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      post(
        issue_comments_path(issue),
        params: {comment: {body: "Hi"}},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(
        '<turbo-stream action="replace" target="issue_timeline">'
      )
      expect(Issues::Comment.sole.body).to eq("Hi")
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: cable down")
    end

    it "redirects an html request back to the Issue" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)

      post(issue_comments_path(issue), params: {comment: {body: "Hi"}})

      expect(response).to redirect_to(issue_path(issue))
      expect(Issues::Comment.count).to eq(1)
    end

    it "saves a Comment of 25,000 characters" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)

      post(
        issue_comments_path(issue),
        params: {comment: {body: "a" * 25_000}}
      )

      expect(Issues::Comment.count).to eq(1)
    end

    it "refuses a blank body with 422 and the error at the form" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)

      post(
        issue_comments_path(issue),
        params: {comment: {body: " \n "}},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(
        '<turbo-stream action="replace" target="new_comment">'
      )
      expect(stream_page).to have_text("Body can't be blank")
      expect(Issues::Comment.count).to eq(0)
      expect(live_updates(user)).to be_empty
    end

    it "refuses an over-long body with the length message" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)

      post(
        issue_comments_path(issue),
        params: {comment: {body: "a" * 25_001}},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(stream_page).to have_text(
        "Body is too long (maximum is 25000 characters)"
      )
      expect(Issues::Comment.count).to eq(0)
    end

    it "shows the error on the Issue page for an html request" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)

      post(issue_comments_path(issue), params: {comment: {body: ""}})

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_text("Body can't be blank")
      expect(page).to have_css("h2", text: "Timeline")
    end

    it "answers 404 for another user's Issue and saves nothing" do
      login_as(create(:user))
      issue = create(:issue)

      post(issue_comments_path(issue), params: {comment: {body: "Hi"}})

      expect(response).to have_http_status(:not_found)
      expect(Issues::Comment.count).to eq(0)
      expect(live_updates(issue.user)).to be_empty
    end
  end

  describe "show" do
    it "renders the Comment inside its frame" do
      user = create(:user)
      comment = create(:issues_comment, issue: create(:issue, user:))
      login_as(user)

      get(
        issue_comment_path(comment.issue, comment),
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/html")
      expect(page).to have_css(
        "turbo-frame##{ActionView::RecordIdentifier.dom_id(comment)}"
      )
      expect(page).to have_text(comment.body)
    end

    it "answers 404 for another user's Comment" do
      login_as(create(:user))
      comment = create(:issues_comment)

      get(issue_comment_path(comment.issue, comment))

      expect(response).to have_http_status(:not_found)
    end

    it "answers 404 through an Issue the Comment is not on" do
      user = create(:user)
      comment = create(:issues_comment, issue: create(:issue, user:))
      elsewhere = create(:issue, user:)
      login_as(user)

      get(issue_comment_path(elsewhere, comment))

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "edit" do
    it "renders the form with the body in the Comment's frame" do
      user = create(:user)
      comment = create(
        :issues_comment, issue: create(:issue, user:), body: "Old"
      )
      login_as(user)

      get(edit_issue_comment_path(comment.issue, comment))

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/html")
      expect(response.body).not_to include("<html")
      expect(page).to have_css("turbo-frame form textarea", text: "Old")
      expect(page).to have_button("Save")
      expect(page).to have_link(
        "Cancel", href: issue_comment_path(comment.issue, comment)
      )
    end

    it "answers 404 for another user's Comment" do
      login_as(create(:user))
      comment = create(:issues_comment)

      get(edit_issue_comment_path(comment.issue, comment))

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "update" do
    it "saves the body and redirects to show with 303" do
      user = create(:user)
      comment = create(
        :issues_comment, issue: create(:issue, user:), body: "Old"
      )
      login_as(user)

      patch(
        issue_comment_path(comment.issue, comment),
        params: {comment: {body: "New"}}
      )

      expect(response).to redirect_to(
        issue_comment_path(comment.issue, comment)
      )
      expect(response).to have_http_status(:see_other)
      expect(comment.reload.body).to eq("New")
      expect(comment.issue.activity_entries).to be_empty
    end

    it "morphs the edited Comment on the owner's stream only" do
      user = create(:user)
      other = create(:user)
      past = 1.day.ago.change(nsec: 0)
      issue = create(:issue, user:, updated_at: past)
      comment = create(
        :issues_comment,
        issue:, body: "Old", created_at: past, updated_at: past
      )
      login_as(user)

      patch(
        issue_comment_path(issue, comment),
        params: {comment: {body: "New **body**"}}
      )

      update = live_updates(user).sole
      expect(update["action"]).to eq("replace")
      expect(update["method"]).to eq("morph")
      expect(update["target"]).to eq(Issues::CommentComponent.item_id(comment))
      expect(update.card).to have_css("strong", text: "body")
      expect(update.card).to have_text("edited")
      expect(live_updates(other)).to be_empty
      expect(issue.reload.updated_at).to eq(past)
    end

    it "sends no live update for an identical body" do
      user = create(:user)
      comment = create(
        :issues_comment, issue: create(:issue, user:), body: "Same"
      )
      login_as(user)

      patch(
        issue_comment_path(comment.issue, comment),
        params: {comment: {body: "Same"}}
      )

      expect(response).to have_http_status(:see_other)
      expect(live_updates(user)).to be_empty
    end

    it "sends no live update for a body that differs only by newlines" do
      user = create(:user)
      comment = create(
        :issues_comment, issue: create(:issue, user:), body: "a\nb"
      )
      login_as(user)

      patch(
        issue_comment_path(comment.issue, comment),
        params: {comment: {body: "a\r\nb"}}
      )

      expect(response).to have_http_status(:see_other)
      expect(live_updates(user)).to be_empty
    end

    it "saves and redirects when the live update fails" do
      user = create(:user)
      comment = create(
        :issues_comment, issue: create(:issue, user:), body: "Old"
      )
      login_as(user)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      patch(
        issue_comment_path(comment.issue, comment),
        params: {comment: {body: "New"}}
      )

      expect(response).to redirect_to(
        issue_comment_path(comment.issue, comment)
      )
      expect(response).to have_http_status(:see_other)
      expect(comment.reload.body).to eq("New")
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{comment.issue.id} broadcast failed: cable down")
    end

    it "refuses a blank body with the form and keeps the old body" do
      user = create(:user)
      comment = create(
        :issues_comment, issue: create(:issue, user:), body: "Old"
      )
      login_as(user)

      patch(
        issue_comment_path(comment.issue, comment),
        params: {comment: {body: " "}},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.media_type).to eq("text/html")
      expect(page).to have_text("Body can't be blank")
      expect(page).to have_css("form")
      expect(comment.reload.body).to eq("Old")
      expect(live_updates(user)).to be_empty
    end

    it "refuses a body over 25,000 characters and sends nothing" do
      user = create(:user)
      comment = create(
        :issues_comment, issue: create(:issue, user:), body: "Old"
      )
      login_as(user)

      patch(
        issue_comment_path(comment.issue, comment),
        params: {comment: {body: "a" * 25_001}},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(comment.reload.body).to eq("Old")
      expect(live_updates(user)).to be_empty
    end

    it "answers 404 for another user's Comment and changes nothing" do
      login_as(create(:user))
      comment = create(:issues_comment, body: "Old")

      patch(
        issue_comment_path(comment.issue, comment),
        params: {comment: {body: "New"}}
      )

      expect(response).to have_http_status(:not_found)
      expect(comment.reload.body).to eq("Old")
    end
  end

  describe "destroy" do
    it "swaps the Timeline without the Comment and keeps the others" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:)
      bystander = create(:issues_comment, issue:)
      login_as(user)

      delete(
        issue_comment_path(issue, comment), headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(
        '<turbo-stream action="replace" target="issue_timeline">'
      )
      item_id = Issues::CommentComponent.item_id(bystander)
      expect(stream_page).to have_css("##{item_id}")
      expect(stream_page).to have_css("#issue_timeline li", count: 1)
      expect(Issues::Comment.all).to eq([bystander])
      expect(issue.activity_entries).to be_empty
      expect(live_update_actions(user)).to eq(["remove"])
      expect(timeline_removals(user).sole["target"])
        .to eq(Issues::CommentComponent.item_id(comment))
    end

    it "leaves the Issue's updated_at and another user's stream alone" do
      user = create(:user)
      other = create(:user)
      past = 1.day.ago.change(nsec: 123_456_789).round(6)
      issue = create(:issue, user:, updated_at: past)
      comment = create(:issues_comment, issue:)
      login_as(user)

      delete(
        issue_comment_path(issue, comment), headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:ok)
      expect(issue.reload.updated_at).to eq(past)
      expect(issue.activity_entries).to be_empty
      expect(live_updates(other)).to be_empty
    end

    it "deletes and answers as before when the live update fails" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:)
      login_as(user)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      delete(
        issue_comment_path(issue, comment), headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(
        '<turbo-stream action="replace" target="issue_timeline">'
      )
      expect(Issues::Comment.exists?(comment.id)).to be(false)
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: cable down")
    end

    it "leaves the created entry when the last Comment goes" do
      user = create(:user)
      issue = create(:issue, user:)
      create(:issues_activity_entry, :created, issue:)
      comment = create(:issues_comment, issue:)
      login_as(user)

      delete(
        issue_comment_path(issue, comment), headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(
        '<turbo-stream action="replace" target="issue_timeline">'
      )
      expect(stream_page).to have_css("#issue_timeline li", count: 1)
      expect(stream_page).to have_text("Created the Issue")
      expect(stream_page).to have_no_text("No activity yet.")
      expect(Issues::Comment.count).to eq(0)
    end

    it "redirects an html request to the Issue with 303" do
      user = create(:user)
      comment = create(:issues_comment, issue: create(:issue, user:))
      login_as(user)

      delete(issue_comment_path(comment.issue, comment))

      expect(response).to redirect_to(issue_path(comment.issue))
      expect(response).to have_http_status(:see_other)
      expect(Issues::Comment.count).to eq(0)
      expect(timeline_removals(comment.issue.user).size).to eq(1)
    end

    it "answers 404 for another user's Comment and sends nothing" do
      user = create(:user)
      login_as(user)
      comment = create(:issues_comment)

      delete(issue_comment_path(comment.issue, comment))

      expect(response).to have_http_status(:not_found)
      expect(Issues::Comment.count).to eq(1)
      expect(live_updates(user)).to be_empty
      expect(live_updates(comment.issue.user)).to be_empty
    end

    it "answers 404 for a missing Comment and sends nothing" do
      user = create(:user)
      issue = create(:issue, user:)
      comment = create(:issues_comment, issue:)
      login_as(user)

      delete(issue_comment_path(issue, comment.id + 1))

      expect(response).to have_http_status(:not_found)
      expect(Issues::Comment.exists?(comment.id)).to be(true)
      expect(live_updates(user)).to be_empty
    end
  end
end
