# typed: strict

class PillComponent < ApplicationComponent
  COLOR_CLASSES = T.let(
    {
      blue: "bg-blue-100 text-blue-800",
      green: "bg-green-100 text-green-800",
      gray: "bg-gray-100 text-gray-800",
      red: "bg-red-100 text-red-800",
      purple: "bg-purple-100 text-purple-800",
      teal: "bg-teal-100 text-teal-800"
    }.freeze,
    T::Hash[Symbol, String]
  )

  SIZE_CLASSES = T.let(
    {
      medium: "px-3 py-1 text-sm",
      small: "max-w-full px-2 py-0.5 text-xs"
    }.freeze,
    T::Hash[Symbol, String]
  )

  renders_one :icon
  renders_many :actions

  erb_template <<~ERB
    <span class="inline-flex items-center rounded-full <%= @size_classes %>
                 font-medium <%= @color_classes %> <%= @class_name %>">
      <% if icon? %>
        <span class="-ml-1 mr-1.5 inline-flex"><%= icon %></span>
      <% end %>
      <% if @size == :small %>
        <span class="truncate"><%= @text %></span>
      <% else %>
        <%= @text %>
      <% end %>
      <% actions.each do |action| %>
        <%= action %>
      <% end %>
    </span>
  ERB

  sig do
    params(
      text: String,
      color: Symbol,
      class_name: T.nilable(String),
      size: Symbol
    ).void
  end
  def initialize(text:, color: :blue, class_name: nil, size: :medium)
    @text = text
    @size = size
    @size_classes = T.let(SIZE_CLASSES.fetch(size), String)
    @color_classes = T.let(color_classes_for(color), String)
    @class_name = class_name
  end

  private

  sig { params(color: Symbol).returns(String) }
  def color_classes_for(color)
    COLOR_CLASSES.fetch(color)
  end
end
