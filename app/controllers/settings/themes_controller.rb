# typed: strict

module Settings
  class ThemesController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def update
      @user = T.let(authorize(current_user), T.nilable(User))

      if T.must(@user).update(theme_params)
        redirect_to(settings_path, notice: "Theme saved.")
      else
        render("settings/show", status: :unprocessable_content)
      end
    end

    private

    sig { returns(ActionController::Parameters) }
    def theme_params
      params.expect(user: [:theme])
    end
  end
end
