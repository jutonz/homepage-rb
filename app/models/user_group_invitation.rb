# typed: strict

# == Schema Information
#
# Table name: user_group_invitations
# Database name: primary
#
#  id            :bigint           not null, primary key
#  accepted_at   :datetime
#  email         :string           not null
#  expires_at    :datetime         not null
#  token         :string           not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  invited_by_id :bigint           not null
#  user_group_id :bigint           not null
#
# Indexes
#
#  index_user_group_invitations_on_accepted_at              (accepted_at)
#  index_user_group_invitations_on_email                    (email)
#  index_user_group_invitations_on_email_and_user_group_id  (email,user_group_id) UNIQUE
#  index_user_group_invitations_on_expires_at               (expires_at)
#  index_user_group_invitations_on_invited_by_id            (invited_by_id)
#  index_user_group_invitations_on_token                    (token) UNIQUE
#  index_user_group_invitations_on_user_group_id            (user_group_id)
#
# Foreign Keys
#
#  fk_rails_...  (invited_by_id => users.id)
#  fk_rails_...  (user_group_id => user_groups.id)
#
class UserGroupInvitation < ActiveRecord::Base
  belongs_to(:user_group)
  belongs_to(:invited_by, class_name: "User")

  validates(
    :email,
    presence: true,
    format: {with: URI::MailTo::EMAIL_REGEXP}
  )
  validates(
    :email,
    uniqueness: {scope: :user_group_id}
  )
  validates(
    :token,
    presence: true,
    uniqueness: true
  )
  validates(:expires_at, presence: true)

  normalizes :email, with: -> { it.strip.downcase }

  sig { returns(ActiveRecord::Relation) }
  def self.expired = where("expires_at < ?", Time.current)

  sig { returns(ActiveRecord::Relation) }
  def self.accepted = where.not(accepted_at: nil)

  sig { returns(ActiveRecord::Relation) }
  def self.pending = where(accepted_at: nil)

  sig { returns(ActiveRecord::Relation) }
  def self.active = pending.where("expires_at >= ?", Time.current)

  sig { returns(T::Boolean) }
  def expired?
    expires_at < Time.current
  end

  sig { returns(T::Boolean) }
  def accepted?
    accepted_at.present?
  end

  sig { returns(T::Boolean) }
  def pending?
    accepted_at.nil?
  end

  sig { returns(T.any(UserGroupMembership, FalseClass)) }
  def accept!
    return false if expired? || accepted?

    user = User.find_by(email: email.downcase)
    return false unless user

    transaction do
      update!(accepted_at: Time.current)
      T.must(user_group).user_group_memberships.create!(user:)
    end
  end
end
