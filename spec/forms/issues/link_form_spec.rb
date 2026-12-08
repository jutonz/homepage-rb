require "rails_helper"

RSpec.describe Issues::LinkForm do
  def build_form(**attributes)
    described_class.new(
      recorder: Issues::ActivityRecorder.new, **attributes
    )
  end

  describe "validations" do
    it "refuses a missing type" do
      user = build_stubbed(:user)
      issue, other = build_stubbed_pair(:issue, user:)
      form = build_form(issue:, type: nil, other_issue: other)

      expect(form).not_to be_valid
      expect(form.errors.full_messages).to eq(
        ["Type must be blocks, blocked_by or related"]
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
        ["Type must be blocks, blocked_by or related"]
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

  describe "#existing_link" do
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
