# typed: strict

class FlashStackComponent < ApplicationComponent
  TYPES = T.let(
    %w[notice success warning alert error].freeze,
    T::Array[String]
  )

  ALERT_ID = "flash-stack-alert"

  erb_template <<~ERB
    <div
      class="
        fixed bottom-20 left-4 right-4 md:left-10 md:right-10 flex flex-col
      "
      data-role="flash-stack"
      data-controller="flash-stack"
      data-action="
        flash:show@window->flash-stack#show
        turbo:before-morph-element->flash-stack#keep
      "
    >
      <% TYPES.each do |type| %>
        <template data-flash-stack-target="template">
          <%= render(FlashComponent.new(message: "", type:)) %>
        </template>
      <% end %>
      <div
        role="status"
        class="flex flex-col gap-y-3"
        data-flash-stack-target="status"
      ><% status_flashes.each do |type, message| %><%=
        render(FlashComponent.new(message:, type:))
      %><% end %></div>
      <div
        id="<%= ALERT_ID %>"
        role="alert"
        class="flex flex-col gap-y-3 has-[>*]:mt-3"
        data-flash-stack-target="alert"
      ><% alert_flashes.each do |type, message| %><%=
        render(FlashComponent.new(message:, type:))
      %><% end %></div>
    </div>
  ERB

  sig { params(flashes: T::Hash[String, String]).void }
  def initialize(flashes:)
    @flashes = flashes
  end

  private

  sig { returns(T::Hash[String, String]) }
  def status_flashes
    @flashes.except("alert", "error")
  end

  sig { returns(T::Hash[String, String]) }
  def alert_flashes
    @flashes.slice("alert", "error")
  end
end
