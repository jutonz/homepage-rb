# typed: strict

class SessionsController < ApplicationController
  skip_after_action :verify_authorized
  sig { void }
  def new
    query = {sso_redirect: session_callback_url}.to_query
    redirect_to("#{sso_provider_url}?#{query}", allow_other_host: true)
  end

  sig { void }
  def destroy
    warden.logout
    redirect_to "/up"
  end

  private

  sig { returns(String) }
  def sso_provider_url
    sso = Rails.configuration.x.sso
    sso.provider_urls_by_host.fetch(request.host, sso.default_provider_url)
  end
end
