require "rails_helper"

RSpec.describe Issues::ActivityRecorder do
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

    describe "a parent change" do
      it "writes a set entry with the new identifier on the sub-issue" do
        issue = create(:issue)
        parent = create(:issue, :sibling_of, sibling: issue)
        bystander = create(:issue, :sibling_of, sibling: issue)
        issue.parent = parent

        result = described_class.new.save(issue) { issue.save_with_number }

        expect(result).to be(true)
        expect(entries(issue)).to eq(
          [["parent_changed", nil, parent.identifier]]
        )
        expect(issue.activity_entries.sole.other_issue_id).to be_nil
        expect(parent.activity_entries).to be_empty
        expect(bystander.activity_entries).to be_empty
      end

      it "writes a changed entry with both identifiers" do
        issue = create(:issue)
        old = create(:issue, :sibling_of, sibling: issue)
        fresh = create(:issue, :sibling_of, sibling: issue)
        issue.update!(parent: old)

        issue.parent = fresh
        described_class.new.save(issue) { issue.save_with_number }

        expect(entries(issue)).to eq(
          [["parent_changed", old.identifier, fresh.identifier]]
        )
        expect([old, fresh].flat_map(&:activity_entries)).to be_empty
      end

      it "writes a removed entry naming the old identifier" do
        issue = create(:issue)
        old = create(:issue, :sibling_of, sibling: issue)
        issue.update!(parent: old)

        issue.parent = nil
        described_class.new.save(issue) { issue.save_with_number }

        expect(entries(issue)).to eq(
          [["parent_changed", old.identifier, nil]]
        )
        expect(old.activity_entries).to be_empty
      end

      it "writes nothing when the parent stays the same" do
        issue = create(:issue)
        parent = create(:issue, :sibling_of, sibling: issue)
        issue.update!(parent:)

        issue.parent = parent
        result = described_class.new.save(issue) { issue.save_with_number }

        expect(result).to be(true)
        expect(entries(issue)).to eq([])
      end

      it "writes nothing and returns false when the parent is refused" do
        issue = create(:issue)
        issue.parent = create(:issue)

        result = described_class.new.save(issue) { issue.save_with_number }

        expect(result).to be(false)
        expect(Issues::ActivityEntry.count).to eq(0)
        expect(issue.reload.parent_id).to be_nil
      end

      it "writes parent after status and PR URL when all change" do
        issue = create(:issue)
        parent = create(:issue, :sibling_of, sibling: issue)
        issue.assign_attributes(
          status: :done, pr_url: "https://x.test/1", parent:
        )

        described_class.new.save(issue) { issue.save_with_number }

        expect(entries(issue).map(&:first)).to eq(
          %w[status_changed pr_url_changed parent_changed]
        )
      end

      it "keeps the identifier as written after the parent is deleted" do
        issue = create(:issue)
        parent = create(:issue, :sibling_of, sibling: issue)
        issue.parent = parent
        described_class.new.save(issue) { issue.save_with_number }
        identifier = parent.identifier

        parent.destroy!

        expect(entries(issue)).to eq([["parent_changed", nil, identifier]])
      end

      it "keeps the identifier after the project key changes" do
        issue = create(:issue)
        parent = create(:issue, :sibling_of, sibling: issue)
        issue.parent = parent
        described_class.new.save(issue) { issue.save_with_number }
        identifier = parent.identifier

        parent.project.update!(key: "FRESH")

        expect(parent.reload.identifier).not_to eq(identifier)
        expect(entries(issue)).to eq([["parent_changed", nil, identifier]])
      end
    end
  end

  describe "#create" do
    it "writes one created entry at the Issue's creation time" do
      project = create(:issues_project)
      issue = build(:issue, user: project.user, project:)

      result = described_class.new.create(issue) { issue.save_with_number }

      entry = issue.activity_entries.sole
      expect(result).to be(true)
      expect(entry).to have_attributes(
        kind: "created",
        from_value: nil,
        to_value: nil,
        api_token_name: nil,
        created_at: issue.created_at
      )
      expect(entry.reload.created_at).to eq(issue.reload.created_at)
      expect(entry.created_at.nsec % 1000).to eq(0)
    end

    it "copies the token name onto the created entry" do
      project = create(:issues_project)
      issue = build(:issue, user: project.user, project:)
      token = build_stubbed(:api_token, name: "CLI")

      described_class.new(token:).create(issue) { issue.save_with_number }

      expect(issue.activity_entries.sole.api_token_name).to eq("CLI")
    end

    it "records no starting values for a status, a parent or a PR URL" do
      parent = create(:issue)
      issue = build(
        :issue,
        user: parent.user,
        project: parent.project,
        parent:,
        status: :ready,
        pr_url: "https://x.test/1"
      )

      described_class.new.create(issue) { issue.save_with_number }

      expect(entries(issue)).to eq([["created", nil, nil]])
    end

    it "keeps the entry on the recorder's list" do
      project = create(:issues_project)
      issue = build(:issue, user: project.user, project:)
      recorder = described_class.new

      recorder.create(issue) { issue.save_with_number }

      expect(recorder.entries).to eq(issue.activity_entries.to_a)
    end

    it "writes no Issue and no entry when the save fails" do
      project = create(:issues_project)
      bystander = create(:issue, user: project.user, project:)
      issue = build(:issue, user: project.user, project:, title: "")

      result = described_class.new.create(issue) { issue.save_with_number }

      expect(result).to be(false)
      expect(Issues::ActivityEntry.count).to eq(0)
      expect(Issue.all).to eq([bystander])
    end

    it "rolls the Issue back when the entry write raises" do
      project = create(:issues_project)
      issue = build(:issue, user: project.user, project:)
      allow(Issues::ActivityEntry).to receive(:create!)
        .and_raise(ActiveRecord::RecordInvalid)

      expect {
        described_class.new.create(issue) { issue.save_with_number }
      }.to raise_error(ActiveRecord::RecordInvalid)

      expect(Issue.count).to eq(0)
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "deletes the created entry with the Issue" do
      project = create(:issues_project)
      issue = build(:issue, user: project.user, project:)
      bystander = create(:issues_activity_entry, :created)
      described_class.new.create(issue) { issue.save_with_number }

      issue.destroy!

      expect(Issues::ActivityEntry.all).to eq([bystander])
    end
  end

  describe "#backfill_created" do
    it "writes one created entry for each Issue that has none" do
      stamp = Time.zone.parse("2026-01-02 03:04:05.678901")
      bare = create(:issue, created_at: stamp)
      busy = create(:issue)
      create(:issues_activity_entry, issue: busy)
      create(:issues_activity_entry, :link_added, issue: busy)
      other = busy.activity_entries.find_by!(kind: "link_added").other_issue

      count = described_class.new.backfill_created

      expect(count).to eq(3)
      expect(created_entries(other).count).to eq(1)
      expect(created_entries(bare).sole).to have_attributes(
        created_at: bare.reload.created_at,
        api_token_name: nil,
        from_value: nil,
        to_value: nil
      )
      expect(created_entries(bare).sole.created_at.usec).to eq(678901)
      expect(created_entries(busy).sole.created_at)
        .to eq(busy.reload.created_at)
      expect(busy.activity_entries.count).to eq(3)
    end

    it "writes nothing on a second run" do
      issue = create(:issue)
      recorder = described_class.new

      first = recorder.backfill_created
      second = recorder.backfill_created

      expect(first).to eq(1)
      expect(second).to eq(0)
      expect(created_entries(issue).count).to eq(1)
    end

    it "leaves an Issue with a created entry from a create path alone" do
      project = create(:issues_project)
      issue = build(:issue, user: project.user, project:)
      token = build_stubbed(:api_token, name: "CLI")
      described_class.new(token:).create(issue) { issue.save_with_number }
      old = create(:issue)

      count = described_class.new.backfill_created

      expect(count).to eq(1)
      expect(created_entries(issue).sole.api_token_name).to eq("CLI")
      expect(created_entries(old).count).to eq(1)
    end

    it "returns zero when there are no Issues" do
      expect(described_class.new.backfill_created).to eq(0)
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

    it "writes the Duplicate readings for a duplicate link" do
      source, target = create_pair(:issue, user: create(:user))
      link = build(
        :issues_link, :duplicate, source_issue: source, target_issue: target
      )

      described_class.new.add_link(link)

      readings = [source, target].map { it.activity_entries.sole.link_reading }
      expect(readings).to eq(["Duplicate of", "Duplicated by"])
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

    it "writes the Duplicate readings when a Duplicate link is removed" do
      source, target = create_pair(:issue, user: create(:user))
      link = create(
        :issues_link, :duplicate, source_issue: source, target_issue: target
      )

      described_class.new.remove_link(link)

      readings = [source, target].map { it.activity_entries.sole.link_reading }
      expect(readings).to eq(["Duplicate of", "Duplicated by"])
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

  describe "#entries" do
    it "lists the entries of a save in the order it recorded them" do
      issue = create(:issue)
      issue.assign_attributes(status: :done, pr_url: "https://x.test/1")
      recorder = described_class.new

      recorder.save(issue) { issue.save }

      expect(recorder.entries).to eq(issue.activity_entries.order(:id).to_a)
      expect(recorder.entries.map(&:kind))
        .to eq(%w[status_changed pr_url_changed])
    end

    it "lists the entries of every call on one recorder" do
      issue = create(:issue)
      recorder = described_class.new

      issue.status = :done
      recorder.save(issue) { issue.save }
      issue.pr_url = "https://x.test/1"
      recorder.save(issue) { issue.save }

      expect(recorder.entries.map(&:kind))
        .to eq(%w[status_changed pr_url_changed])
    end

    it "is empty for a save that records nothing" do
      issue = create(:issue)
      issue.title = "New title"
      recorder = described_class.new

      recorder.save(issue) { issue.save }

      expect(recorder.entries).to eq([])
    end

    it "is empty before any call" do
      expect(described_class.new.entries).to eq([])
    end

    it "lists both sides of an added link" do
      source, target = create_pair(:issue, user: create(:user))
      link = build(:issues_link, source_issue: source, target_issue: target)
      recorder = described_class.new

      recorder.add_link(link)

      expect(recorder.entries).to eq(
        [source.activity_entries.sole, target.activity_entries.sole]
      )
    end

    it "lists both sides of a removed link" do
      source, target = create_pair(:issue, user: create(:user))
      link = create(:issues_link, source_issue: source, target_issue: target)
      recorder = described_class.new

      recorder.remove_link(link)

      expect(recorder.entries).to eq(
        [source.activity_entries.sole, target.activity_entries.sole]
      )
    end

    it "is empty when a link is refused" do
      source, target = create_pair(:issue, user: create(:user))
      create(:issues_link, source_issue: source, target_issue: target)
      link = build(:issues_link, source_issue: source, target_issue: target)
      recorder = described_class.new

      result = recorder.add_link(link)

      expect(result).to be(false)
      expect(recorder.entries).to eq([])
    end

    it "does not let the caller change the list" do
      issue = create(:issue)
      issue.status = :done
      recorder = described_class.new
      recorder.save(issue) { issue.save }

      recorder.entries.clear

      expect(recorder.entries.size).to eq(1)
    end
  end

  def created_entries(issue)
    Issues::ActivityEntry.kind_created.where(issue:)
  end
end
