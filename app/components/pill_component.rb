# typed: strict

class PillComponent < ApplicationComponent
  COLOR_CLASSES = T.let(
    {
      gray: "bg-surface-strong text-fg-soft",
      red:
        "bg-red-100 text-red-800 " \
          "dark:bg-red-900 dark:text-red-200",
      orange:
        "bg-orange-100 text-orange-800 " \
          "dark:bg-orange-900 dark:text-orange-200",
      amber:
        "bg-amber-100 text-amber-800 " \
          "dark:bg-amber-900 dark:text-amber-200",
      yellow:
        "bg-yellow-100 text-yellow-800 " \
          "dark:bg-yellow-900 dark:text-yellow-200",
      lime:
        "bg-lime-100 text-lime-800 " \
          "dark:bg-lime-900 dark:text-lime-200",
      green:
        "bg-green-100 text-green-800 " \
          "dark:bg-green-900 dark:text-green-200",
      emerald:
        "bg-emerald-100 text-emerald-800 " \
          "dark:bg-emerald-900 dark:text-emerald-200",
      teal:
        "bg-teal-100 text-teal-800 " \
          "dark:bg-teal-900 dark:text-teal-200",
      cyan:
        "bg-cyan-100 text-cyan-800 " \
          "dark:bg-cyan-900 dark:text-cyan-200",
      sky:
        "bg-sky-100 text-sky-800 " \
          "dark:bg-sky-900 dark:text-sky-200",
      blue:
        "bg-blue-100 text-blue-800 " \
          "dark:bg-blue-900 dark:text-blue-200",
      indigo:
        "bg-indigo-100 text-indigo-800 " \
          "dark:bg-indigo-900 dark:text-indigo-200",
      violet:
        "bg-violet-100 text-violet-800 " \
          "dark:bg-violet-900 dark:text-violet-200",
      purple:
        "bg-purple-100 text-purple-800 " \
          "dark:bg-purple-900 dark:text-purple-200",
      fuchsia:
        "bg-fuchsia-100 text-fuchsia-800 " \
          "dark:bg-fuchsia-900 dark:text-fuchsia-200",
      pink:
        "bg-pink-100 text-pink-800 " \
          "dark:bg-pink-900 dark:text-pink-200",
      rose:
        "bg-rose-100 text-rose-800 " \
          "dark:bg-rose-900 dark:text-rose-200"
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
