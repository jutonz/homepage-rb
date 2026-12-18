# typed: strict

class RecipeComponent < ApplicationComponent
  erb_template <<~ERB
    <%= link_to(
      recipe_group_recipe_path(@recipe_group, @recipe),
      data: {role: "recipe"},
      class: "block p-4 border border-line rounded-lg hover:bg-surface-muted hover:border-line-strong transition-colors duration-200 group"
    ) do %>
      <div class="flex justify-between items-center mb-2">
        <span class="font-medium text-fg group-hover:text-fg-secondary"><%= @recipe.name %></span>
      </div>
      <% if @recipe.description.present? %>
        <div class="text-sm text-fg-tertiary mb-2 line-clamp-2">
          <%= @recipe.description %>
        </div>
      <% end %>
    <% end %>
  ERB

  sig { params(recipe: Recipes::Recipe, recipe_group: RecipeGroup).void }
  def initialize(recipe:, recipe_group:)
    @recipe = recipe
    @recipe_group = recipe_group
  end
end
