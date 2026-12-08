require "rails_helper"

RSpec.describe Issues::ActivityRecorder do
  def entries(issue)
    issue.activity_entries.order(:id).map do
      [it.kind, it.from_value, it.to_value]
    end
  end

  describe "#save" do
    it "writes a status entry with the labels as they read" do
      issue = create(:issue, status: :ready)
      issue.status = :in_progress

      result = described_class.new.save(issue) { issue.save }

      expect(result).to be(true)
      expect(entries(issue)).to eq(
        [["status_changed", "Ready", "In Progress"]]
      )
    end

    it "writes status before PR URL when a save changes both" do
      issue = create(:issue)
      issue.assign_attributes(status: :done, pr_url: "https://x.test/1")

      described_class.new.save(issue) { issue.save }

      expect(entries(issue)).to eq([
        ["status_changed", "Backlog", "Done"],
        ["pr_url_changed", nil, "https://x.test/1"]
      ])
    end

    it "records an old and a new PR URL, and a cleared one" do
      issue = create(:issue, pr_url: "https://x.test/1")
      recorder = described_class.new

      issue.pr_url = "https://x.test/2"
      recorder.save(issue) { issue.save }
      issue.pr_url = ""
      recorder.save(issue) { issue.save }

      expect(entries(issue)).to eq([
        ["pr_url_changed", "https://x.test/1", "https://x.test/2"],
        ["pr_url_changed", "https://x.test/2", nil]
      ])
    end

    it "writes nothing for a title-only save" do
      issue = create(:issue)
      issue.title = "New title"

      result = described_class.new.save(issue) { issue.save }

      expect(result).to be(true)
      expect(issue.reload.title).to eq("New title")
      expect(entries(issue)).to eq([])
    end

    it "writes nothing when the save fails, and returns false" do
      issue = create(:issue, status: :ready)
      issue.assign_attributes(status: :done, title: "")

      result = described_class.new.save(issue) { issue.save }

      expect(result).to be(false)
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "copies the token name onto each entry" do
      issue = create(:issue)
      token = build_stubbed(:api_token, name: "CLI")
      issue.status = :ready

      described_class.new(token:).save(issue) { issue.save }

      expect(issue.activity_entries.sole.api_token_name).to eq("CLI")
    end

    it "leaves the name empty without a token" do
      issue = create(:issue)
      issue.status = :ready

      described_class.new.save(issue) { issue.save }

      expect(issue.activity_entries.sole.api_token_name).to be_nil
    end

    it "rolls the change back when an entry write fails" do
      issue = create(:issue, status: :ready)
      issue.status = :done
      allow(Issues::ActivityEntry).to receive(:create!)
        .and_raise(ActiveRecord::RecordInvalid)

      expect {
        described_class.new.save(issue) { issue.save }
      }.to raise_error(ActiveRecord::RecordInvalid)

      expect(Issue.find(issue.id).status).to eq("ready")
    end
  end

  describe "#add_link" do
    it "writes a Blocks entry and a Blocked by entry for a blocks link" do
      user = create(:user)
      source, target = create_pair(:issue, user:)
      link = build(
        :issues_link, source_issue: source, target_issue: target
      )

      result = described_class.new.add_link(link)

      expect(result).to be(true)
      expect(source.activity_entries.sole).to have_attributes(
        kind: "link_added",
        link_reading: "Blocks",
        other_issue_id: target.id,
        other_issue_identifier: target.identifier
      )
      expect(target.activity_entries.sole).to have_attributes(
        kind: "link_added",
        link_reading: "Blocked by",
        other_issue_id: source.id,
        other_issue_identifier: source.identifier
      )
    end

    it "writes Related on both sides for a related link" do
      source, target = create_pair(:issue, user: create(:user))
      link = build(
        :issues_link, :related, source_issue: source, target_issue: target
      )

      described_class.new.add_link(link)

      readings = [source, target].map { it.activity_entries.sole.link_reading }
      expect(readings).to eq(%w[Related Related])
    end

    it "copies the token name onto both entries" do
      source, target = create_pair(:issue, user: create(:user))
      token = build_stubbed(:api_token, name: "CLI")
      link = build(:issues_link, source_issue: source, target_issue: target)

      described_class.new(token:).add_link(link)

      names = Issues::ActivityEntry.pluck(:api_token_name)
      expect(names).to eq(%w[CLI CLI])
    end

    it "writes nothing and returns false for a link that fails" do
      issue = create(:issue)
      link = build(:issues_link, source_issue: issue, target_issue: issue)

      result = described_class.new.add_link(link)

      expect(result).to be(false)
      expect(Issues::ActivityEntry.count).to eq(0)
      expect(Issues::Link.count).to eq(0)
    end

    it "keeps no link when an entry write fails" do
      source, target = create_pair(:issue, user: create(:user))
      link = build(:issues_link, source_issue: source, target_issue: target)
      allow(Issues::ActivityEntry).to receive(:create!)
        .and_raise(ActiveRecord::RecordInvalid)

      expect { described_class.new.add_link(link) }
        .to raise_error(ActiveRecord::RecordInvalid)

      expect(Issues::Link.count).to eq(0)
    end
  end

  describe "#remove_link" do
    it "destroys the link and writes removed entries on both Issues" do
      source, target = create_pair(:issue, user: create(:user))
      link = create(
        :issues_link, source_issue: source, target_issue: target
      )

      described_class.new.remove_link(link)

      expect(Issues::Link.count).to eq(0)
      expect(source.activity_entries.sole).to have_attributes(
        kind: "link_removed",
        link_reading: "Blocks",
        other_issue_identifier: target.identifier
      )
      expect(target.activity_entries.sole).to have_attributes(
        kind: "link_removed",
        link_reading: "Blocked by",
        other_issue_identifier: source.identifier
      )
    end

    it "keeps the link when an entry write fails" do
      source, target = create_pair(:issue, user: create(:user))
      link = create(
        :issues_link, source_issue: source, target_issue: target
      )
      allow(Issues::ActivityEntry).to receive(:create!)
        .and_raise(ActiveRecord::RecordInvalid)

      expect { described_class.new.remove_link(link) }
        .to raise_error(ActiveRecord::RecordInvalid)

      expect(Issues::Link.count).to eq(1)
    end
  end
end
