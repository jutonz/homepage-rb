# typed: strict

module Galleries
  class BookCardComponent < ApplicationComponent
    erb_template <<~ERB
            <%= link_to(
              gallery_book_path(@gallery, @book),
              data: {role: "book"},
              class: "block p-4 border border-line-strong rounded-lg \
      hover:border-line-stronger transition-colors"
            ) do %>
              <div class="flex justify-between items-center">
                <span class="font-medium text-fg">
                  <%= @book.name %>
                </span>
              </div>
            <% end %>
    ERB

    sig { params(book: Galleries::Book).void }
    def initialize(book:)
      @book = book
      @gallery = T.let(T.must(book.gallery), Gallery)
    end
  end
end
