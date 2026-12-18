# == Schema Information
#
# Table name: users
# Database name: primary
#
#  id            :bigint           not null, primary key
#  access_token  :string           not null
#  email         :string           not null
#  refresh_token :string           not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  foreign_id    :string           not null
#
# Indexes
#
#  index_users_on_email       (email) UNIQUE
#  index_users_on_foreign_id  (foreign_id) UNIQUE
#
require "rails_helper"

RSpec.describe User do
  it { is_expected.to have_many(:api_tokens) }
  it { is_expected.to have_many(:galleries) }
  it { is_expected.to have_many(:issues) }
  it do
    is_expected.to have_many(:issues_projects).class_name("Issues::Project")
  end
  it { is_expected.to have_many(:owned_recipe_groups) }
  it { is_expected.to have_many(:owned_user_groups) }
  it { is_expected.to have_many(:shared_bills) }
  it { is_expected.to have_many(:todo_rooms) }
  it { is_expected.to have_many(:todo_tasks) }
  it { is_expected.to have_many(:user_group_memberships) }
  it { is_expected.to have_many(:user_groups) }

  describe "#issues_stream_name" do
    it "names the Issues stream after the user id" do
      user = build_stubbed(:user)

      expect(user.issues_stream_name).to eq("user_#{user.id}_issues")
    end
  end
end
