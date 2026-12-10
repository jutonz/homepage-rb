# typed: strict

module Settings
  module Api
    class TokensController < ApplicationController
      before_action :ensure_authenticated!
      after_action :verify_authorized

      sig { void }
      def index
        authorize ::Api::Token
        @tokens = T.let(
          ::Api::TokenPolicy.scope_for(current_user),
          T.nilable(ActiveRecord::Relation)
        )
      end

      sig { void }
      def new
        @token = T.let(
          authorize(current_user.api_tokens.new),
          T.nilable(::Api::Token)
        )
      end

      sig { void }
      def create
        @token = authorize(current_user.api_tokens.new(token_params))

        if @token.save
          redirect_to settings_api_token_path(@token), notice: "Created token"
        else
          render :new, status: :unprocessable_content
        end
      end

      sig { void }
      def show
        @token = authorize(find_token)
      end

      sig { void }
      def edit
        @token = authorize(find_token)
      end

      sig { void }
      def update
        @token = authorize(find_token)

        if @token.update(token_params)
          redirect_to settings_api_token_path(@token), notice: "Updated token"
        else
          render :new, status: :unprocessable_content
        end
      end

      private

      sig { returns(::Api::Token) }
      def find_token
        ::Api::TokenPolicy.scope_for(current_user).find(params[:id])
      end

      sig { returns(ActionController::Parameters) }
      def token_params
        params.require(:api_token).permit(:name)
      end
    end
  end
end
