require "rails_helper"

RSpec.describe Issues::BoardColumnLoaderComponent, type: :component do
  it "renders a lazy frame that requests the page after the cursor" do
    project = build_stubbed(:issues_project)

    render_inline(described_class.new(project:, status: "done", cursor: 49))

    frame = page.find("turbo-frame", visible: :all)
    expect(frame["id"]).to eq(described_class.frame_id(project, "done"))
    expect(frame["id"]).to eq(
      "#{Issues::BoardComponent.column_id(project, "done")}_more"
    )
    expect(frame["loading"]).to eq("lazy")
    expect(frame["src"]).to eq(
      project_board_column_path(project, "done", after: 49)
    )
  end

  it "wires the frame to the Board controller" do
    project = build_stubbed(:issues_project)

    render_inline(described_class.new(project:, status: "done", cursor: 49))

    frame = page.find("turbo-frame", visible: :all)
    expect(frame["data-action"].split).to eq(
      %w[
        turbo:before-fetch-request->issue-board#pageRequest
        turbo:fetch-request-error->issue-board#pageFailed
        turbo:frame-missing->issue-board#pageFailed
      ]
    )
  end

  it "holds a hidden failure message with a Retry link" do
    project = build_stubbed(:issues_project)

    render_inline(described_class.new(project:, status: "done", cursor: 49))

    failure = page.find("[data-role=page-failure]", visible: :all)
    expect(failure["role"]).to eq("status")
    expect(failure["hidden"]).not_to be_nil
    expect(page).not_to have_text("Loading")
    expect(failure.text(:all).squish).to eq(
      "Couldn't load more Issues Retry"
    )
    retry_link = failure.find("a", visible: :all)
    expect(retry_link["href"]).to eq(
      project_board_column_path(project, "done", after: 49)
    )
    expect(retry_link["data-action"]).to eq("issue-board#retryPage:prevent")
  end
end
