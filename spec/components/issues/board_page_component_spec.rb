require "rails_helper"

RSpec.describe Issues::BoardPageComponent, type: :component do
  def build_page(project:, issues:, cursor: nil, **rest)
    described_class.new(
      project:, status: "done", issues:, cursor:, blockers: {},
      sub_issues: {}, **rest
    )
  end

  def stream_template
    Capybara.string(rendered_content[%r{<template>(.*)</template>}m, 1])
  end

  it "wraps one append stream in the frame of the column's loader" do
    project = build_stubbed(:issues_project)

    render_inline(build_page(project:, issues: []))

    frame = page.find("turbo-frame", match: :first, visible: :all)
    expect(frame["id"])
      .to eq(Issues::BoardColumnLoaderComponent.frame_id(project, "done"))
    stream = frame.find("turbo-stream", visible: :all)
    expect(stream["action"]).to eq("append_board_page")
    expect(stream["target"])
      .to eq(Issues::BoardComponent.column_id(project, "done"))
    expect(stream["board"]).to eq(Issues::BoardComponent.target_id(project))
  end

  it "renders each Issue as a Card with its panels" do
    project = build_stubbed(:issues_project, key: "P1")
    issues = build_stubbed_list(
      :issue, 2, project:, status: :done, labels: []
    )
    blocker = build_stubbed(:issue, project:, labels: [])
    child = build_stubbed(:issue, project:, labels: [], parent_id: issues[1].id)

    render_inline(
      build_page(
        project:, issues:, blockers: {issues[0].id => [blocker]},
        sub_issues: {issues[1].id => [child]}
      )
    )

    cards = stream_template.all("[data-role=issue]", visible: :all)
    expect(cards.map { it["data-issue-id"] })
      .to eq(issues.map { it.id.to_s })
    expect(stream_template).to have_css(
      "[data-role=blockers-panel]", count: 1, visible: :all
    )
    expect(stream_template).to have_css(
      "[data-role=sub-issues-panel]", count: 1, visible: :all
    )
  end

  it "renders the loader for the next page when a cursor is given" do
    project = build_stubbed(:issues_project)
    issue = build_stubbed(:issue, project:, status: :done, labels: [])

    render_inline(build_page(project:, issues: [issue], cursor: 99))

    loader = stream_template.find("turbo-frame[loading=lazy]", visible: :all)
    expect(loader["src"]).to eq(
      project_board_column_path(project, "done", after: 99)
    )
  end

  it "renders no loader when no cursor is given" do
    project = build_stubbed(:issues_project)
    issue = build_stubbed(:issue, project:, status: :done, labels: [])

    render_inline(build_page(project:, issues: [issue]))

    expect(stream_template).to have_css("[data-role=issue]", count: 1)
    expect(stream_template).not_to have_css("turbo-frame", visible: :all)
  end
end
