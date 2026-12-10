# typed: strict

# == Schema Information
#
# Table name: api_tokens
# Database name: primary
#
#  id         :bigint           not null, primary key
#  name       :string           not null
#  token      :string           not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  user_id    :bigint           not null
#
# Indexes
#
#  index_api_tokens_on_token             (token) UNIQUE
#  index_api_tokens_on_user_id           (user_id)
#  index_api_tokens_on_user_id_and_name  (user_id,name) UNIQUE
#
module Api
  class Token < ApplicationRecord
    self.table_name = "api_tokens"

    belongs_to :user

    validates :name, presence: true, uniqueness: true
    validates :token, presence: true, uniqueness: {scope: :user_id}

    before_validation :generate_token

    sig { returns(T.nilable(String)) }
    def generate_token
      existing = T.let(token, T.nilable(String))
      self.token = SecureRandom.hex(32) if existing.nil?
    end
  end
end
