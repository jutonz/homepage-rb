# typed: strict

module Issues
  class DescriptionPreviewsController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def create
      authorize(Issue, :create?)
      markdown = params[:markdown].to_s

      render(MarkdownComponent.new(markdown:), layout: false)
    end
  end
end
