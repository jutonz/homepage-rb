require "rails_helper"

RSpec.describe Issues::BoardColumnsController do
  def seed(count, status: "done", start: 0)
    user = create(:user)
    project = create(:issues_project, user:)
    insert_issues(project, count, status:, start:)
    [user, project]
  end

  def card_titles
    stream_page.all("[data-role=issue]", visible: :all)
      .map { it.text(:all).squish.sub(/\AP\d*-?\d+ /, "") }
  end

  def stream_page
    Capybara.string(
      response.body[%r{<template>(.*)</template>}m, 1].to_s
    )
  end

  def stream
    page.find("turbo-stream", visible: :all)
  end

  describe "show" do
    it "renders the next page after a position in a frame and a stream" do
      user, project = seed(120)
      login_as(user)

      get(project_board_column_path(project, "done", after: 49))

      column_id = Issues::BoardComponent.column_id(project, "done")
      expect(response).to be_successful
      expect(response.body).not_to include("<html")
      frame = page.find("turbo-frame", match: :first, visible: :all)
      expect(frame["id"]).to eq("#{column_id}_more")
      expect(stream["action"]).to eq("append_board_page")
      expect(stream["target"]).to eq(column_id)
      expect(stream["board"])
        .to eq(Issues::BoardComponent.target_id(project))
      expect(card_titles).to eq((50...100).map { "D#{it}" })
    end

    it "renders the loader for the next page when more Issues remain" do
      user, project = seed(120)
      login_as(user)

      get(project_board_column_path(project, "done", after: 49))

      loader = stream_page.find(
        "turbo-frame[loading=lazy]", visible: :all
      )
      last = Issue.find_by!(title: "D99")
      expect(loader["src"]).to eq(
        project_board_column_path(project, "done", after: last.position)
      )
      expect(loader["id"]).to eq(
        Issues::BoardColumnLoaderComponent.frame_id(project, "done")
      )
    end

    it "renders no loader on the last page" do
      user, project = seed(120)
      login_as(user)

      get(project_board_column_path(project, "done", after: 99))

      expect(card_titles).to eq((100...120).map { "D#{it}" })
      expect(stream_page).not_to have_css("turbo-frame", visible: :all)
    end

    it "starts at the top of the column when no cursor is given" do
      user, project = seed(60)
      login_as(user)

      get(project_board_column_path(project, "done"))

      expect(card_titles).to eq((0...50).map { "D#{it}" })
    end

    it "pages after the position of the Card that after_id names" do
      user, project = seed(120)
      last = project.issues.find_by!(title: "D49")
      Issue.where(id: last.id).update_all(position: 500)
      login_as(user)

      get(
        project_board_column_path(
          project, "done", after: 49, after_id: last.id
        )
      )

      expect(response).to be_successful
      expect(card_titles).to eq([])
      expect(stream_page).not_to have_css("turbo-frame", visible: :all)
    end

    it "reads the cursor through the last Card when positions drifted" do
      user, project = seed(60, start: 1)
      d49 = project.issues.find_by!(title: "D49")
      project.issues.where(status: "done").update_all("position = position + 1")
      login_as(user)

      get(
        project_board_column_path(
          project, "done", after: d49.position - 1, after_id: d49.id
        )
      )

      expect(card_titles).to eq((50...60).map { "D#{it}" })
    end

    it "falls back to after when the Card of after_id is gone" do
      user, project = seed(60)
      gone = project.issues.find_by!(title: "D49")
      gone.destroy!
      login_as(user)

      get(
        project_board_column_path(
          project, "done", after: 49, after_id: gone.id
        )
      )

      expect(card_titles).to eq((50...60).map { "D#{it}" })
    end

    it "ignores an after_id from another Project and uses after" do
      user, project = seed(60)
      other = create(:issues_project, user:)
      stray = create(:issue, user:, project: other)
      login_as(user)

      get(
        project_board_column_path(
          project, "done", after: 49, after_id: stray.id
        )
      )

      expect(card_titles).to eq((50...60).map { "D#{it}" })
    end

    it "gives each Parent its Sub-issues panel and ring" do
      user, project = seed(3)
      parent = project.issues.find_by!(title: "D1")
      create_list(:issue, 2, user:, project:, parent:)
      login_as(user)

      get(project_board_column_path(project, "done"))

      expect(stream_page).to have_css(
        "#sub_issues_panel_issue_#{parent.id}", visible: :all
      )
      expect(stream_page).to have_css(
        "[data-role=sub-issue-progress]", count: 1, visible: :all
      )
    end

    it "counts every child of a Parent on the page" do
      user, project = seed(2)
      parent = project.issues.find_by!(title: "D0")
      create_list(:issue, 3, user:, project:, parent:, status: :done)
      login_as(user)

      get(project_board_column_path(project, "done"))

      panel = stream_page.find(
        "#sub_issues_panel_issue_#{parent.id}", visible: :all
      )
      expect(panel.all("li a", visible: :all).size).to eq(3)
    end

    it "gives not found for an open status" do
      user, project = seed(3)
      login_as(user)

      get(project_board_column_path(project, "backlog"))

      expect(response).to have_http_status(:not_found)
    end

    it "gives not found for an unknown status" do
      user, project = seed(3)
      login_as(user)

      get(project_board_column_path(project, "bogus"))

      expect(response).to have_http_status(:not_found)
    end

    it "gives not found for another user's Project" do
      _owner, project = seed(3)
      login_as(create(:user))

      get(project_board_column_path(project, "done"))

      expect(response).to have_http_status(:not_found)
    end

    it "serves only the Issues of the user's own Project" do
      user, project = seed(3)
      theirs = create(:issues_project, user:)
      insert_issues(theirs, 3, status: "done", prefix: "T")
      login_as(user)

      get(project_board_column_path(project, "done"))

      expect(card_titles).to eq(%w[D0 D1 D2])
    end

    it "redirects a signed-out visitor to sign in" do
      _user, project = seed(3)

      get(project_board_column_path(project, "done"))

      expect(response).to redirect_to(new_session_path)
    end
  end
end
