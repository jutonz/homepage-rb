require "rails_helper"

RSpec.describe Issues::LinkForm do
  def build_form(**attributes)
    described_class.new(
      recorder: Issues::ActivityRecorder.new, **attributes
    )
  end

  def type_message
    "Type must be blocks, blocked_by, related, duplicate_of or duplicated_by"
  end

  describe "validations" do
    it "refuses a missing type" do
      user = build_stubbed(:user)
      issue, other = build_stubbed_pair(:issue, user:)
      form = build_form(issue:, type: nil, other_issue: other)

      expect(form).not_to be_valid
      expect(form.errors.full_messages).to eq(
        [type_message]
      )
    end

    it "refuses a missing other issue" do
      user = build_stubbed(:user)
      issue, = build_stubbed_pair(:issue, user:)
      form = build_form(issue:, type: "blocks", other_issue: nil)

      expect(form).not_to be_valid
      expect(form.errors.full_messages).to eq(["Issue not found"])
    end
  end

  describe "#save" do
    it "stores blocks with the page issue as source" do
      user = create(:user)
      issue, other = create_pair(:issue, user:)
      form = build_form(issue:, type: "blocks", other_issue: other)

      saved = form.save

      link = Issues::Link.sole
      expect(saved).to be(true)
      expect(link.source_issue).to eq(issue)
      expect(link.target_issue).to eq(other)
      expect(link.link_type).to eq("blocks")
    end

    it "records the link through the recorder, with the token name" do
      user = create(:user)
      issue, other = create_pair(:issue, user:)
      token = build_stubbed(:api_token, name: "CLI")
      form = described_class.new(
        issue:,
        type: "blocks",
        other_issue: other,
        recorder: Issues::ActivityRecorder.new(token:)
      )

      form.save

      expect(issue.activity_entries.sole).to have_attributes(
        kind: "link_added",
        link_reading: "Blocks",
        api_token_name: "CLI"
      )
      expect(other.activity_entries.sole.link_reading).to eq("Blocked by")
    end

    it "records nothing for a link that is refused" do
      user = create(:user)
      issue = create(:issue, user:)
      form = build_form(issue:, type: "blocks", other_issue: issue)

      saved = form.save

      expect(saved).to be(false)
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "stores blocked_by with the page issue as target" do
      user = create(:user)
      issue, other = create_pair(:issue, user:)
      form = build_form(
        issue:, type: "blocked_by", other_issue: other
      )

      saved = form.save

      link = Issues::Link.sole
      expect(saved).to be(true)
      expect(link.source_issue).to eq(other)
      expect(link.target_issue).to eq(issue)
      expect(link.link_type).to eq("blocks")
    end

    it "stores related with the page issue as source" do
      user = create(:user)
      issue, other = create_pair(:issue, user:)
      form = build_form(issue:, type: "related", other_issue: other)

      saved = form.save

      link = Issues::Link.sole
      expect(saved).to be(true)
      expect(link.source_issue).to eq(issue)
      expect(link.target_issue).to eq(other)
      expect(link.link_type).to eq("related")
    end

    it "stores nothing for an invalid form" do
      user = build_stubbed(:user)
      issue, other = build_stubbed_pair(:issue, user:)
      form = build_form(issue:, type: "bogus", other_issue: other)

      saved = form.save

      expect(saved).to be(false)
      expect(form.errors.full_messages).to eq(
        [type_message]
      )
      expect(Issues::Link.count).to eq(0)
    end

    it "copies a link error on the issue to the issue key" do
      user = build_stubbed(:user)
      issue, = build_stubbed_pair(:issue, user:)
      form = build_form(
        issue:, type: "related", other_issue: issue
      )

      saved = form.save

      expect(saved).to be(false)
      expect(form.errors.where(:issue).map(&:message)).to eq(
        ["cannot link to itself"]
      )
      expect(form.errors.full_messages).to eq(
        ["Issue cannot link to itself"]
      )
    end

    it "refuses a duplicate in either order" do
      user = create(:user)
      issue, other = create_pair(:issue, user:)
      create(:issues_link, source_issue: issue, target_issue: other)
      forms = [
        build_form(issue:, type: "blocks", other_issue: other),
        build_form(issue: other, type: "blocks", other_issue: issue)
      ]

      results = forms.map(&:save)

      expect(results).to eq([false, false])
      expect(forms.map { it.errors.full_messages }).to all(
        eq(["Issue already has a link of this type"])
      )
      expect(Issues::Link.count).to eq(1)
    end

    it "refuses an issue of another user" do
      user = build_stubbed(:user)
      issue, = build_stubbed_pair(:issue, user:)
      other = build_stubbed(:issue)
      form = build_form(issue:, type: "blocks", other_issue: other)

      saved = form.save

      expect(saved).to be(false)
      expect(form.errors.full_messages).to eq(
        ["Issue must belong to the same user"]
      )
    end

    it "copies a link type error to the type key" do
      user = build_stubbed(:user)
      issue, other = build_stubbed_pair(:issue, user:)
      bogus = build(:issues_link, link_type: "bogus")
      allow(Issues::Link).to receive(:new).and_return(bogus)
      form = build_form(issue:, type: "blocks", other_issue: other)

      saved = form.save

      expect(saved).to be(false)
      expect(form.errors.where(:type).map(&:message)).to eq(
        ["is not included in the list"]
      )
      expect(form.errors.where(:issue)).to be_empty
    end
  end

  describe "#save for a Duplicate link" do
    it "stores duplicate_of with the page issue as the duplicate" do
      user = create(:user)
      issue, other = create_pair(:issue, user:)
      form = build_form(issue:, type: "duplicate_of", other_issue: other)

      saved = form.save

      link = Issues::Link.sole
      expect(saved).to be(true)
      expect(link.source_issue).to eq(issue)
      expect(link.target_issue).to eq(other)
      expect(link.link_type).to eq("duplicate")
    end

    it "stores duplicated_by with the other issue as the duplicate" do
      user = create(:user)
      issue, other = create_pair(:issue, user:)
      form = build_form(issue:, type: "duplicated_by", other_issue: other)

      saved = form.save

      link = Issues::Link.sole
      expect(saved).to be(true)
      expect(link.source_issue).to eq(other)
      expect(link.target_issue).to eq(issue)
      expect(link.link_type).to eq("duplicate")
    end

    it "cancels the open source of a duplicate_of link, not the original" do
      %w[backlog ready in_progress in_review].each do |status|
        user = create(:user)
        duplicate, original = create_list(:issue, 2, user:, status:)
        form = build_form(
          issue: duplicate, type: "duplicate_of", other_issue: original
        )

        saved = form.save

        expect(saved).to be(true)
        expect(duplicate.reload.status).to eq("cancelled")
        expect(original.reload.status).to eq(status)
      end
    end

    it "puts the cancelled duplicate first in its Project" do
      user = create(:user)
      project = create(:issues_project, user:)
      duplicate, original, top = create_list(:issue, 3, user:, project:)
      form = build_form(
        issue: duplicate, type: "duplicate_of", other_issue: original
      )

      form.save

      expect(project.issues.order(:position)).to eq(
        [duplicate, top, original]
      )
      expect(duplicate.reload.status).to eq("cancelled")
      expect(original.reload.status).to eq("backlog")
      entries = Issues::ActivityEntry.where(issue: duplicate)
      expect(entries.where(kind: "status_changed").size).to eq(1)
    end

    it "cancels the open other issue of a duplicated_by link" do
      %w[backlog ready in_progress in_review].each do |status|
        user = create(:user)
        original, duplicate = create_list(:issue, 2, user:, status:)
        form = build_form(
          issue: original, type: "duplicated_by", other_issue: duplicate
        )

        saved = form.save

        expect(saved).to be(true)
        expect(duplicate.reload.status).to eq("cancelled")
        expect(original.reload.status).to eq(status)
      end
    end

    it "keeps a closed duplicate and records no status change" do
      user = create(:user)
      done = create(:issue, user:, status: "done")
      cancelled = create(:issue, user:, status: "cancelled")
      original = create(:issue, user:)
      forms = [done, cancelled].map do
        build_form(issue: it, type: "duplicate_of", other_issue: original)
      end

      results = forms.map(&:save)

      expect(results).to eq([true, true])
      expect([done, cancelled].map { it.reload.status }).to eq(
        %w[done cancelled]
      )
      expect(Issues::Link.count).to eq(2)
      expect(Issues::ActivityEntry.where(kind: "link_added").count).to eq(4)
      expect(Issues::ActivityEntry.where(kind: "status_changed")).to be_empty
    end

    it "records the link and the status change, with the token name" do
      user = create(:user)
      duplicate, original = create_pair(:issue, user:, status: "in_progress")
      token = build_stubbed(:api_token, name: "CLI")
      form = described_class.new(
        issue: duplicate,
        type: "duplicate_of",
        other_issue: original,
        recorder: Issues::ActivityRecorder.new(token:)
      )

      form.save

      entries = duplicate.activity_entries.order(:id)
      expect(entries.map(&:kind)).to eq(%w[link_added status_changed])
      expect(entries.first.link_reading).to eq("Duplicate of")
      expect(entries.last).to have_attributes(
        from_value: "In Progress", to_value: "Cancelled", api_token_name: "CLI"
      )
      expect(original.activity_entries.sole).to have_attributes(
        kind: "link_added",
        link_reading: "Duplicated by",
        api_token_name: "CLI"
      )
    end

    it "changes nothing for a refused link" do
      user = create(:user)
      a, b = create_pair(:issue, user:, status: "ready")
      create(:issues_link, :duplicate, source_issue: b, target_issue: a)
      from_a = build_form(issue: a, type: "duplicate_of", other_issue: b)
      from_b = build_form(issue: b, type: "duplicate_of", other_issue: a)
      loop_form = build_form(issue: a, type: "duplicate_of", other_issue: a)

      results = [from_a.save, from_b.save, loop_form.save]

      expect(results).to eq([false, false, false])
      expect(from_a.errors.full_messages).to eq(
        ["Issue already has a link of this type"]
      )
      expect(loop_form.errors.full_messages).to eq(
        ["Issue cannot link to itself"]
      )
      expect([a, b].map { it.reload.status }).to eq(%w[ready ready])
      expect(Issues::ActivityEntry.count).to eq(0)
      expect(Issues::Link.count).to eq(1)
    end

    it "keeps no link when the status change fails" do
      user = create(:user)
      issue, other = create_pair(:issue, user:, status: "ready")
      allow(issue).to receive(:save_with_number).and_return(false)
      form = build_form(issue:, type: "duplicate_of", other_issue: other)

      expect { form.save }.to raise_error(ActiveRecord::RecordInvalid)

      expect(Issues::Link.count).to eq(0)
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "accepts a pair that already has a Blocks and a Related link" do
      user = create(:user)
      issue, other = create_pair(:issue, user:)
      create(:issues_link, source_issue: issue, target_issue: other)
      create(:issues_link, :related, source_issue: issue, target_issue: other)
      form = build_form(issue:, type: "duplicate_of", other_issue: other)

      saved = form.save

      expect(saved).to be(true)
      expect(Issues::Link.count).to eq(3)
    end

    it "does not change a status for a Blocks or Related link" do
      user = create(:user)
      a, b, c, d = create_list(:issue, 4, user:, status: "in_progress")
      forms = [
        build_form(issue: a, type: "blocks", other_issue: b),
        build_form(issue: c, type: "related", other_issue: d)
      ]

      results = forms.map(&:save)

      expect(results).to eq([true, true])
      expect([a, b, c, d].map { it.reload.status }).to all(eq("in_progress"))
      expect(Issues::ActivityEntry.where(kind: "status_changed")).to be_empty
      expect(Issues::ActivityEntry.where(kind: "link_added").count).to eq(4)
    end
  end

  describe "#existing_link" do
    it "finds a Duplicate row only from the exactly oriented side" do
      user = create(:user)
      issue, other = create_pair(:issue, user:)
      stored = create(
        :issues_link, :duplicate, source_issue: issue, target_issue: other
      )
      duplicate_of = build_form(
        issue:, type: "duplicate_of", other_issue: other
      )
      duplicated_by = build_form(
        issue: other, type: "duplicated_by", other_issue: issue
      )
      wrong_side = [
        build_form(issue: other, type: "duplicate_of", other_issue: issue),
        build_form(issue:, type: "duplicated_by", other_issue: other)
      ]

      found = [duplicate_of, duplicated_by, *wrong_side].map(&:existing_link)

      expect(found).to eq([stored, stored, nil, nil])
    end

    it "finds the exactly oriented Blocks row" do
      user = create(:user)
      issue, other = create_pair(:issue, user:)
      stored = create(:issues_link, source_issue: issue, target_issue: other)
      create(
        :issues_link,
        source_issue: other,
        target_issue: create(:issue, user: other.user)
      )
      blocks = build_form(issue:, type: "blocks", other_issue: other)
      blocked_by = build_form(
        issue: other, type: "blocked_by", other_issue: issue
      )
      wrong_side = build_form(
        issue: other, type: "blocks", other_issue: issue
      )

      found = [blocks, blocked_by, wrong_side].map(&:existing_link)

      expect(found).to eq([stored, stored, nil])
    end

    it "finds a Related row in either order" do
      user = create(:user)
      issue, other = create_pair(:issue, user:)
      stored = create(
        :issues_link, :related, source_issue: issue, target_issue: other
      )
      from_source = build_form(
        issue:, type: "related", other_issue: other
      )
      from_target = build_form(
        issue: other, type: "related", other_issue: issue
      )

      found = [from_source, from_target].map(&:existing_link)

      expect(found).to eq([stored, stored])
    end

    it "does not match a Blocks row for a Related request" do
      user = create(:user)
      issue, other = create_pair(:issue, user:)
      create(:issues_link, source_issue: issue, target_issue: other)
      form = build_form(issue:, type: "related", other_issue: other)

      expect(form.existing_link).to be_nil
    end

    it "is nil for an invalid form" do
      user = create(:user)
      issue, other = create_pair(:issue, user:)
      create(:issues_link, source_issue: issue, target_issue: other)
      form = build_form(issue:, type: "bogus", other_issue: other)

      expect(form.existing_link).to be_nil
    end
  end
end
