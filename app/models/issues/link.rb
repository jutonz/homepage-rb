# typed: strict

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
module Issues
  class Link < ApplicationRecord
    belongs_to(:source_issue, class_name: "Issue")
    belongs_to(:target_issue, class_name: "Issue")

    SPELLINGS = T.let(
      {
        "blocks" => %w[blocks blocked_by],
        "related" => %w[related related],
        "duplicate" => %w[duplicate_of duplicated_by]
      }.freeze,
      T::Hash[String, T::Array[String]]
    )
    READINGS = T.let(
      {
        "blocks" => "Blocks",
        "blocked_by" => "Blocked by",
        "related" => "Related",
        "duplicate_of" => "Duplicate of",
        "duplicated_by" => "Duplicated by"
      }.freeze,
      T::Hash[String, String]
    )

    enum(
      :link_type,
      {blocks: "Blocks", related: "Related", duplicate: "Duplicate"},
      validate: true,
      prefix: true
    )

    validate(:issues_differ)
    validate(:issues_share_user)
    validate(:pair_unique_for_type)

    scope(
      :touching,
      ->(issue) {
        where(source_issue: issue).or(where(target_issue: issue))
      }
    )

    sig { params(issue: Issue).returns(String) }
    def spelling_for(issue)
      side = (source_issue_id == issue.id) ? 0 : 1
      SPELLINGS.fetch(link_type).fetch(side)
    end

    private

    sig { void }
    def issues_differ
      return if source_issue_id.nil?
      return if source_issue_id != target_issue_id

      errors.add(:target_issue, "cannot link to itself")
    end

    sig { void }
    def issues_share_user
      source = source_issue
      target = target_issue
      return if source.nil? || target.nil?
      return if source.user_id == target.user_id

      errors.add(:target_issue, "must belong to the same user")
    end

    sig { void }
    def pair_unique_for_type
      # Without this guard, an unknown link_type reaches the query below and
      # PostgreSQL raises PG::InvalidTextRepresentation for the enum.
      return unless Link.link_types.key?(link_type)

      pair = [source_issue_id, target_issue_id]
      taken = Link
        .where(link_type:, source_issue_id: pair, target_issue_id: pair)
        .where.not(id:)
        .exists?
      errors.add(:target_issue, "already has a link of this type") if taken
    end
  end
end
