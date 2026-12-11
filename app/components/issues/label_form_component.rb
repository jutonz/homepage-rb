# typed: strict

module Issues
  class LabelFormComponent < ApplicationComponent
    erb_template <<~ERB
      <%= helpers.simple_form_for(@label) do |form| %>
        <%= form.input(:name, autofocus: true) %>
        <%= form.button(:submit, class: "mt-4") %>
      <% end %>
    ERB

    sig { params(label: Issues::Label).void }
    def initialize(label:)
      @label = label
    end
  end
end
