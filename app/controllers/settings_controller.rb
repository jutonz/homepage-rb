# typed: strict

class SettingsController < ApplicationController
  before_action :ensure_authenticated!
  after_action :verify_authorized

  sig { void }
  def show
    @user = T.let(authorize(current_user), T.nilable(User))
  end
end
