# This file is copied to spec/ when you run 'rails generate rspec:install'
require "spec_helper"
ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
# Prevent database truncation if the environment is production
if Rails.env.production?
  abort("The Rails environment is running in production mode!")
end

if ENV["COVERAGE"].present?
  require "simplecov"
  require "simplecov_json_formatter"
  SimpleCov.start("rails") do
    enable_coverage(:branch)
  end
  SimpleCov.formatter = SimpleCov::Formatter::JSONFormatter
end

require "rspec/rails"
# Add additional requires below this line. Rails is not loaded until this point!

# Checks for pending migrations and applies them before tests are run.
# If you are not using ActiveRecord, you can remove these lines.
begin
  ActiveRecord::Migration.maintain_test_schema!
rescue ActiveRecord::PendingMigrationError => e
  abort e.to_s.strip
end

require "action_text/system_test_helper"
require "capybara/rspec"
require "pundit/rspec"
require "super_diff/rspec-rails"
require "view_component/system_test_helpers"
require "view_component/test_helpers"
require "webmock/rspec"

Dir[Rails.root.join("spec/support/**/*.rb")].sort.each { require it }

RSpec.configure do |config|
  config.fixture_paths = [
    Rails.root.join("spec/fixtures")
  ]
  config.use_transactional_fixtures = true
  config.infer_spec_type_from_file_location!

  # Filter lines from Rails gems in backtraces.
  config.filter_rails_from_backtrace!
  # arbitrary gems may also be filtered via:
  # config.filter_gems_from_backtrace("gem name")

  config.include Warden::Test::Helpers
  config.after(:each) { Warden.test_reset! }

  config.include ActionText::SystemTestHelper, type: :system
  config.include TurboHelpers, type: :system
  config.include TurboHelpers, type: :request
  config.include StimulusHelpers, type: :system
  config.include ComputedStyleHelpers, type: :system
  config.include PlaywrightHelpers, type: :system
  config.include ThemeHelpers, type: :system
  config.include FocusHelpers, type: :system
  config.include FlashHelpers, type: :system
  config.include PaletteHelpers, type: :system
  config.include KeydownHelpers, type: :system
  config.include ClipboardHelpers, type: :system
  config.include FetchHelpers, type: :system
  config.include ActiveSupport::Testing::TimeHelpers
  config.include Capybara::RSpecMatchers, type: :component
  config.include CapybaraPage, type: :request
  config.include FactoryBot::Syntax::Methods
  config.include JsonResponse, type: :request
  config.include ApiAuth, type: :request
  config.include ActivityEntries
  config.include LiveUpdates
  config.include IssueRows
  config.include RefreshCounter, type: :system
  config.include SqlStatements
  config.include ViewComponent::SystemTestHelpers, type: :component
  config.include ViewComponent::TestHelpers, type: :component
  config.include Rails.application.routes.url_helpers, type: :component

  config.around(:each, freeze_time: true) do |example|
    freeze_time { example.run }
  end

  config.around(:each, real_cable: true) do |example|
    original =
      ActionCable.server.config.cable
    # ActionCable builds its pubsub adapter once and keeps it until
    # restart, so each config change needs a restart to take effect.
    ActionCable.server.config.cable =
      {"adapter" => "ordered_async"}
    ActionCable.server.restart
    example.run
  ensure
    ActionCable.server.config.cable =
      original
    ActionCable.server.restart
  end

  config.around(:each) do |example|
    bullet = example.metadata[:type] == :system ||
      example.metadata[:bullet]
    if bullet
      Bullet.start_request
      example.run
      if Bullet.notification?
        Bullet.perform_out_of_channel_notifications
      end
      Bullet.end_request
    else
      Bullet.enable = false
      example.run
      Bullet.enable = true
    end
  end
end

Shoulda::Matchers.configure do |config|
  config.integrate do |with|
    with.test_framework :rspec
    with.library :rails
  end
end

WebMock.disable_net_connect!(allow_localhost: true)
