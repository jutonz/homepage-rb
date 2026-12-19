require "rails_helper"
require "rake"

RSpec.describe "after_party:backfill_issue_created_entries" do
  it "writes a created entry for each Issue, reports it and records the run" do
    stamp = Time.zone.parse("2026-01-02 03:04:05.678901")
    old = create(:issue, created_at: stamp)
    busy = create(:issue)
    create(:issues_activity_entry, issue: busy)
    project = create(:issues_project)
    done = build(:issue, user: project.user, project:)
    Issues::ActivityRecorder.new(token: build_stubbed(:api_token, name: "CLI"))
      .create(done) { done.save_with_number }
    Rails.application.load_tasks
    task = Rake::Task["after_party:backfill_issue_created_entries"]

    expect { task.invoke }.to output(
      /Running deploy task 'backfill_issue_created_entries'.*Wrote 2 /m
    ).to_stdout

    created = Issues::ActivityEntry.kind_created
    expect(created.where(issue: old).sole).to have_attributes(
      created_at: old.reload.created_at, api_token_name: nil
    )
    expect(created.where(issue: busy).count).to eq(1)
    expect(created.where(issue: done).sole.api_token_name).to eq("CLI")
    expect(created.count).to eq(3)
    expect(AfterParty::TaskRecord.pluck(:version)).to include("20261219000000")
  end
end
