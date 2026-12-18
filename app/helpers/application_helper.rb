# typed: strict

module ApplicationHelper
  sig { returns(String) }
  def current_theme
    user = T.unsafe(self).warden.user
    user ? user.theme_in_database : "system_default"
  end
end
