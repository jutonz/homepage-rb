module ConcurrencyUser
  EMAIL = "reposition-concurrency@example.com"
  FOREIGN_ID = "reposition-concurrency"

  def self.purge
    user = User.find_by(foreign_id: FOREIGN_ID)
    return if user.nil?

    Issue.where(user_id: user.id).destroy_all
    Issues::Project.where(user_id: user.id).destroy_all
    user.destroy!
  end
end

RSpec.configure do |config|
  config.before(:suite) { ConcurrencyUser.purge }
end
