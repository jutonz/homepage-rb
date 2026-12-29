# typed: strict

module Galleries
  class SocialMediaLinkComponent < ApplicationComponent
    erb_template <<~ERB
      <div data-role="social-link" class="flex justify-between items-center p-3 bg-surface-muted rounded-md">
        <div class="flex items-center">
          <% if @link.href %>
            <%= link_to(@link.href,
            class: "flex items-center text-blue-600 dark:text-blue-400 " \
              "hover:text-blue-800 dark:hover:text-blue-300 font-medium") do %>
              <% if icon_path %>
                <%= image_tag(icon_path, alt: "\#{@link.platform} icon", class: "h-[20px] w-[20px] mr-2") %>
              <% end %>
              <%= @link.username %>
            <% end %>
          <% else %>
            <span class="font-medium"><%= @link.username %></span>
          <% end %>
        </div>
        <div class="flex items-center gap-2">
          <%= link_to(
            "Edit",
            edit_gallery_tag_social_media_link_path(@gallery, @tag, @link),
            class: "button button--small"
          ) %>
          <%= button_to(
            "Delete",
            gallery_tag_social_media_link_path(@gallery, @tag, @link),
            method: "delete",
            data: {turbo_confirm: "Are you sure?"},
            class: "button button--danger button--small"
          ) %>
        </div>
      </div>
    ERB

    sig { params(link: Galleries::SocialMediaLink).void }
    def initialize(link:)
      @link = link
      @tag = T.let(T.must(link.tag), Galleries::Tag)
      @gallery = T.let(T.must(link.gallery), Gallery)
    end

    private

    sig { returns(T.nilable(String)) }
    def icon_path
      case @link.platform
      when "instagram" then "socials/instagram.png"
      when "reddit" then "socials/reddit.png"
      when "tiktok" then "socials/tiktok.png"
      end
    end
  end
end
