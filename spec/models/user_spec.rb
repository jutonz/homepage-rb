# == Schema Information
#
# Table name: users
# Database name: primary
#
#  id            :bigint           not null, primary key
#  access_token  :string           not null
#  email         :string           not null
#  refresh_token :string           not null
#  theme         :enum             default("system_default"), not null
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

  it do
    is_expected.to define_enum_for(:theme)
      .with_values(
        light: "light",
        dark: "dark",
        system_default: "system_default"
      )
      .backed_by_column_of_type(:enum)
      .with_prefix(:theme)
      .validating
  end

  describe "theme" do
    it "defaults to system_default" do
      expect(build(:user).theme).to eq("system_default")
      expect(create(:user).reload.theme).to eq("system_default")
    end

    it "refuses a null theme in the database" do
      user = create(:user)

      expect {
        user.update_columns(theme: nil)
      }.to raise_error(ActiveRecord::NotNullViolation)
    end

    it "refuses an unknown theme in the database" do
      user = create(:user)

      expect {
        user.update_columns(theme: "bogus")
      }.to raise_error(ActiveRecord::StatementInvalid, /invalid input value/)
    end
  end

  describe "#issues_stream_name" do
    it "names the Issues stream after the user id" do
      user = build_stubbed(:user)

      expect(user.issues_stream_name).to eq("user_#{user.id}_issues")
    end
  end
end
