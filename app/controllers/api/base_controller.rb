# typed: strict

module Api
  class BaseController < ApplicationController
    skip_before_action :verify_authenticity_token
    before_action :api_authenticate

    sig { void }
    def api_authenticate
      auth = request.headers["Authorization"]
      if auth&.start_with?("Bearer ")
        @current_api_token = T.let(
          Api::Token.find_by(token: auth.split(" ").last),
          T.nilable(Api::Token)
        )
      end
      user = current_api_token&.user

      if user.present?
        warden.set_user(user, store: false)
      end
    end

    sig { returns(T.nilable(Api::Token)) }
    attr_reader :current_api_token

    rescue_from WardenHelper::UnauthenticatedError do
      T.bind(self, Api::BaseController)
      render json: {
        error: "Token is missing or invalid"
      }, status: :unauthorized
    end
  end
end
