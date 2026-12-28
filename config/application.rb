require_relative "boot"

require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Homepage
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets dev tasks])

    # ActiveStorage keeps the previewer classes it boots with, so a
    # reloaded previewer would never reach it.
    config.autoload_once_paths << "#{root}/app/previewers"

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    # SolidQueue wants to use a different db in prod.
    # Let's do that in every env so we can test it.
    config.solid_queue.connects_to = {database: {writing: :queue}}

    config.active_storage.service = :block

    config.x.enable_metrics = false
    config.x.processing_images_sync_interval = 15_000
    config.x.known_hosts = %w[app.jutonz.com app.home.jutonz.com].freeze
    config.host_authorization = {
      # The Kubernetes probes call /up by pod IP.
      exclude: ->(request) { request.path == "/up" }
    }
    config.x.sso.default_provider_url = "https://jutonz.com/#/login"
    config.x.sso.provider_urls_by_host = {
      "app.home.jutonz.com" => "https://home.jutonz.com/#/login"
    }
  end
end
