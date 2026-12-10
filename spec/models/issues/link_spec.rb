require "rails_helper"

# == Schema Information
#
# Table name: issues_links
# Database name: primary
#
#  id              :bigint           not null, primary key
#  link_type       :enum             not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  source_issue_id :bigint           not null
#  target_issue_id :bigint           not null
#
# Indexes
#
#  index_issues_links_on_pair_and_link_type  (LEAST(source_issue_id, target_issue_id), GREATEST(source_issue_id, target_issue_id), link_type) UNIQUE
#  index_issues_links_on_source_issue_id     (source_issue_id)
#  index_issues_links_on_target_issue_id     (target_issue_id)
#
# Foreign Keys
#
#  fk_rails_...  (source_issue_id => issues.id) ON DELETE => cascade
#  fk_rails_...  (target_issue_id => issues.id) ON DELETE => cascade
#
RSpec.describe Issues::Link do
  it do
    is_expected.to belong_to(:source_issue).class_name("Issue")
  end

  it do
    is_expected.to belong_to(:target_issue).class_name("Issue")
  end

  it {
    is_expected.to define_enum_for(:link_type)
      .with_values(
        blocks: "Blocks", related: "Related", duplicate: "Duplicate"
      )
      .backed_by_column_of_type(:enum)
      .with_prefix(:link_type)
      .validating
  }

  describe "validations" do
    it "refuses a link from an issue to itself" do
      issue = build_stubbed(:issue)
      link = build(:issues_link, source_issue: issue, target_issue: issue)

      link.validate

      expect(link.errors.full_messages).to eq(
        ["Target issue cannot link to itself"]
      )
    end

    it "refuses issues of two users" do
      source = build_stubbed(:issue)
      link = build(
        :issues_link, source_issue: source, target_issue: build_stubbed(:issue)
      )

      link.validate

      expect(link.errors.full_messages).to eq(
        ["Target issue must belong to the same user"]
      )
    end

    it "accepts issues of one user" do
      source = build_stubbed(:issue)
      link = build(
        :issues_link,
        source_issue: source,
        target_issue: build_stubbed(:issue, user: source.user)
      )

      link.validate

      expect(link.errors).to be_empty
    end

    it "accepts issues of two projects" do
      link = build(:issues_link)

      expect(link.source_issue.project).not_to eq(link.target_issue.project)
      expect(link).to be_valid
    end

    it "refuses a second link of a type in either order" do
      first = create(:issues_link)
      same = build(
        :issues_link,
        source_issue: first.source_issue,
        target_issue: first.target_issue
      )
      reversed = build(
        :issues_link,
        source_issue: first.target_issue,
        target_issue: first.source_issue
      )

      expect(first).to be_valid
      [same, reversed].each do |link|
        expect(link).not_to be_valid
        expect(link.errors.full_messages).to eq(
          ["Target issue already has a link of this type"]
        )
      end
    end

    it "refuses a reversed Related link" do
      first = create(:issues_link, :related)
      reversed = build(
        :issues_link,
        :related,
        source_issue: first.target_issue,
        target_issue: first.source_issue
      )

      expect(reversed).not_to be_valid
      expect(reversed.errors.full_messages).to eq(
        ["Target issue already has a link of this type"]
      )
    end

    it "refuses a reversed Duplicate link" do
      first = create(:issues_link, :duplicate)
      reversed = build(
        :issues_link,
        :duplicate,
        source_issue: first.target_issue,
        target_issue: first.source_issue
      )

      expect(reversed).not_to be_valid
      expect(reversed.errors.full_messages).to eq(
        ["Target issue already has a link of this type"]
      )
    end

    it "accepts the other type for the same pair" do
      blocks = create(:issues_link)
      related = build(
        :issues_link,
        :related,
        source_issue: blocks.source_issue,
        target_issue: blocks.target_issue
      )

      expect(related).to be_valid
    end

    it "accepts a link that shares one issue with another link" do
      first = create(:issues_link)
      other = create(:issue, user: first.source_issue.user)
      link = build(
        :issues_link,
        source_issue: first.source_issue,
        target_issue: other
      )

      expect(link).to be_valid
    end

    it "accepts a Blocks loop through three issues" do
      user = create(:user)
      a, b, c = create_list(:issue, 3, user:)
      create(:issues_link, source_issue: a, target_issue: b)
      create(:issues_link, source_issue: b, target_issue: c)
      closing = build(:issues_link, source_issue: c, target_issue: a)

      expect(closing).to be_valid
    end

    it "does not count itself as a duplicate when saved again" do
      link = create(:issues_link)

      expect(link.update(updated_at: 1.minute.from_now)).to be(true)
    end

    it "reports a missing issue without raising" do
      issue = build_stubbed(:issue)
      no_source = build(:issues_link, source_issue: nil, target_issue: issue)
      no_target = build(:issues_link, source_issue: issue, target_issue: nil)
      neither = build(:issues_link, source_issue: nil, target_issue: nil)

      [no_source, no_target, neither].each(&:validate)

      expect(no_source.errors.full_messages).to eq(
        ["Source issue must exist"]
      )
      expect(no_target.errors.full_messages).to eq(
        ["Target issue must exist"]
      )
      expect(neither.errors.full_messages).to eq(
        ["Source issue must exist", "Target issue must exist"]
      )
    end

    it "reports an unknown type instead of raising" do
      source = build_stubbed(:issue)
      link = build(
        :issues_link,
        source_issue: source,
        target_issue: build_stubbed(:issue, user: source.user),
        link_type: "bogus"
      )

      link.validate

      expect(link.errors.full_messages).to eq(
        ["Link type is not included in the list"]
      )
    end
  end

  describe "#spelling_for" do
    it "reads each link type from the side of the issue" do
      source, target = build_stubbed_pair(:issue)
      links = %i[blocks related duplicate].map do
        build_stubbed(
          :issues_link, source_issue: source, target_issue: target,
          link_type: it
        )
      end

      from_source = links.map { it.spelling_for(source) }
      from_target = links.map { it.spelling_for(target) }

      expect(from_source).to eq(%w[blocks related duplicate_of])
      expect(from_target).to eq(%w[blocked_by related duplicated_by])
    end

    it "raises for a link type with no spelling" do
      link = build_stubbed(:issues_link, link_type: "bogus")

      expect { link.spelling_for(link.source_issue) }.to raise_error(KeyError)
    end
  end

  describe "READINGS" do
    it "names the five spellings in group order" do
      expect(described_class::READINGS.to_a).to eq(
        [
          ["blocks", "Blocks"],
          ["blocked_by", "Blocked by"],
          ["related", "Related"],
          ["duplicate_of", "Duplicate of"],
          ["duplicated_by", "Duplicated by"]
        ]
      )
    end
  end

  describe "the pair index" do
    it "refuses a reversed Duplicate row that skips validation" do
      first = create(:issues_link, :duplicate)
      reversed = build(
        :issues_link,
        :duplicate,
        source_issue: first.target_issue,
        target_issue: first.source_issue
      )

      expect {
        reversed.save!(validate: false)
      }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "refuses a reversed Blocks row that skips validation" do
      first = create(:issues_link)
      reversed = build(
        :issues_link,
        source_issue: first.target_issue,
        target_issue: first.source_issue
      )

      expect {
        reversed.save!(validate: false)
      }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  describe ".touching" do
    it "finds links from either side and no others" do
      user = create(:user)
      a, b, c, d = create_list(:issue, 4, user:)
      outgoing = create(:issues_link, source_issue: a, target_issue: b)
      incoming = create(:issues_link, source_issue: c, target_issue: a)
      create(:issues_link, source_issue: b, target_issue: d)

      found = described_class.touching(a)

      expect(found).to contain_exactly(outgoing, incoming)
    end
  end

  describe "deleting an issue" do
    it "removes its links from both sides and keeps others" do
      user = create(:user)
      a, b, c, d = create_list(:issue, 4, user:)
      create(:issues_link, source_issue: a, target_issue: b)
      create(:issues_link, source_issue: c, target_issue: a)
      bystander = create(:issues_link, source_issue: b, target_issue: d)

      a.destroy!

      expect(described_class.all).to contain_exactly(bystander)
    end
  end
end
