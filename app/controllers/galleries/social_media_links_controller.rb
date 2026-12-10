# typed: strict

module Galleries
  class SocialMediaLinksController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def new
      gallery = find_gallery
      tag = find_tag(gallery)
      link = authorize(tag.social_media_links.build)
      assign_view_state(gallery, tag, link)
      render :new
    end

    sig { void }
    def create
      gallery = find_gallery
      tag = find_tag(gallery)
      link = authorize(tag.social_media_links.build(link_params))
      assign_view_state(gallery, tag, link)

      if link.save
        Galleries::SocialLinksCreator.classify_from_link(tag, link)

        redirect_to(
          gallery_tag_path(gallery, tag),
          notice: "Created social media link!"
        )
      else
        render :new, status: :unprocessable_content
      end
    end

    sig { void }
    def edit
      gallery = find_gallery
      tag = find_tag(gallery)
      link = authorize(find_link(tag))
      assign_view_state(gallery, tag, link)
      render :edit
    end

    sig { void }
    def update
      gallery = find_gallery
      tag = find_tag(gallery)
      link = authorize(find_link(tag))
      assign_view_state(gallery, tag, link)

      if link.update(link_params)
        redirect_to(
          gallery_tag_path(gallery, tag),
          notice: "Updated social media link!"
        )
      else
        render :edit, status: :unprocessable_content
      end
    end

    sig { void }
    def destroy
      gallery = find_gallery
      tag = find_tag(gallery)
      link = authorize(find_link(tag))

      link.destroy!
      redirect_to(
        gallery_tag_path(gallery, tag),
        notice: "Social media link was successfully deleted."
      )
    end

    private

    sig do
      params(
        gallery: Gallery,
        tag: Galleries::Tag,
        link: Galleries::SocialMediaLink
      ).void
    end
    def assign_view_state(gallery, tag, link)
      @gallery = T.let(gallery, T.nilable(Gallery))
      @tag = T.let(tag, T.nilable(Galleries::Tag))
      @social_media_link = T.let(
        link,
        T.nilable(Galleries::SocialMediaLink)
      )
    end

    sig { returns(Gallery) }
    def find_gallery
      GalleryPolicy.scope_for(current_user).find(params[:gallery_id])
    end

    sig { params(gallery: Gallery).returns(Galleries::Tag) }
    def find_tag(gallery)
      Galleries::TagPolicy.scope_for(current_user)
        .where(gallery:)
        .find(params[:tag_id])
    end

    sig { params(tag: Galleries::Tag).returns(Galleries::SocialMediaLink) }
    def find_link(tag)
      Galleries::SocialMediaLinkPolicy.scope_for(current_user)
        .where(tag:)
        .find(params[:id])
    end

    sig { returns(ActionController::Parameters) }
    def link_params
      params.expect(social_media_link: %i[platform username])
    end
  end
end
