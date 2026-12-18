# typed: strict

module Settings
  class ThemeFormComponent < ApplicationComponent
    erb_template <<~ERB
      <%= helpers.simple_form_for(
        @user,
        url: settings_theme_path,
        method: :patch
      ) do |form| %>
        <%= form.input(
          :theme,
          as: :radio_buttons,
          label: false,
          collection: theme_options,
          item_label_class: "inline-flex items-center gap-2"
        ) %>
        <%= form.button(:submit, "Save theme") %>
      <% end %>
    ERB

    sig { params(user: User).void }
    def initialize(user:)
      @user = user
    end

    private

    sig { returns(T::Array[[String, String]]) }
    def theme_options
      User.themes.keys.map { [it.to_s.humanize, it.to_s] }
    end
  end
end
