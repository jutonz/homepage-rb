# == Schema Information
#
# Table name: shared_bills_shared_bills
# Database name: primary
#
#  id         :bigint           not null, primary key
#  name       :string           not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  user_id    :bigint           not null
#
# Indexes
#
#  index_shared_bills_shared_bills_on_user_id  (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (user_id => users.id)
#
require "rails_helper"

RSpec.describe SharedBills::SharedBill do
  it { is_expected.to belong_to(:user) }
  it { is_expected.to have_many(:bills).dependent(:destroy) }
  it { is_expected.to have_many(:payors).dependent(:destroy) }
  it { is_expected.to validate_presence_of(:name) }
end
