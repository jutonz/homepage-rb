# typed: strict

class ApplicationController < ActionController::Base
  include WardenHelper
  include Pundit::Authorization

  after_action :verify_authorized

  rescue_from WardenHelper::UnauthenticatedError do
    T.bind(self, ApplicationController)
    reset_session
    session[:return_to] = request.fullpath
    redirect_to new_session_path
  end

  rescue_from(Issues::PathLookup::NonCanonicalPath) do |error|
    T.bind(self, ApplicationController)
    redirect_to(error.message, status: :found)
  end

  rescue_from Pundit::NotAuthorizedError do
    T.bind(self, ApplicationController)
    flash[:alert] = "You are not authorized to perform this action."
    redirect_back(fallback_location: root_path)
  end

  private

  sig { returns(T.nilable(User)) }
  def pundit_user
    current_user
  end
end
