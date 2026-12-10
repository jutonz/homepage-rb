# typed: strict

class GalleriesController < ApplicationController
  before_action :ensure_authenticated!
  after_action :verify_authorized

  sig { void }
  def index
    authorize Gallery
    @galleries = T.let(
      GalleryPolicy.scope_for(current_user).visible,
      T.nilable(ActiveRecord::Relation)
    )
  end

  PER_PAGE = 20
  sig { void }
  def show
    gallery = authorize(find_gallery)
    filter_tags = find_filter_tags(gallery)
    @gallery = T.let(gallery, T.nilable(Gallery))
    @filter_tags = T.let(filter_tags, T.nilable(T::Array[Galleries::Tag]))
    @select_mode = T.let(
      ActiveModel::Type::Boolean.new.cast(params[:select]),
      T.nilable(T::Boolean)
    )
    @selected_ids = T.let(selected_ids, T.nilable(T::Array[String]))
    @images = T.let(
      gallery
        .images # mutineer:disable-line chain_link -- eager load
        .includes(file_attachment: :blob)
        .merge(Galleries::Image.processed)
        .order(created_at: :desc)
        .then { filter_tags.any? ? it.by_tags(filter_tags) : it }
        .page(params[:page])
        .per(PER_PAGE),
      T.nilable(ActiveRecord::Relation)
    )
    @tag_search = T.let(
      Galleries::TagSearch.new(
        gallery:,
        query: params.dig(:tag_search, :query),
        excluded_ids: excluded_tag_ids
      ),
      T.nilable(Galleries::TagSearch)
    )
  end

  sig { void }
  def new
    @gallery = authorize(current_user.galleries.new)
  end

  sig { void }
  def edit
    @gallery = authorize(find_gallery)
  end

  sig { void }
  def create
    @gallery = authorize(current_user.galleries.new(gallery_params))

    if @gallery.save
      redirect_to @gallery, notice: "Gallery was successfully created."
    else
      render :new, status: :unprocessable_content
    end
  end

  sig { void }
  def update
    @gallery = authorize(find_gallery)

    if @gallery.update(gallery_params)
      redirect_to @gallery, notice: "Gallery was successfully updated."
    else
      render :edit, status: :unprocessable_content
    end
  end

  sig { void }
  def destroy
    @gallery = authorize(find_gallery)
    @gallery.destroy!

    redirect_to(
      galleries_path,
      status: :see_other,
      notice: "Gallery was successfully destroyed."
    )
  end

  private

  sig { returns(Gallery) }
  def find_gallery
    GalleryPolicy.scope_for(current_user).find(params[:id])
  end

  sig { returns(ActionController::Parameters) }
  def gallery_params
    params
      .require(:gallery)
      .permit(:name, :hidden_at)
      .tap do |params|
        params[:hidden_at] =
          if ActiveModel::Type::Boolean.new.cast(params[:hidden_at]).present?
            Time.current
          end
      end
  end

  sig { returns(T::Array[Integer]) }
  def excluded_tag_ids
    Array(params[:tag_ids])
      .map(&:to_i) # mutineer:disable-line collection_method -- no-op
  end

  sig { returns(T::Array[String]) }
  def selected_ids
    Array(params[:selected_ids]) # mutineer:disable-line chain_link -- no-op
      .map(&:to_s) # mutineer:disable-line collection_method -- no-op
      .reject(&:blank?)
      .uniq
  end

  sig { params(gallery: Gallery).returns(T::Array[Galleries::Tag]) }
  def find_filter_tags(gallery)
    ids = params.fetch(:tag_ids, [])
    gallery.tags.where(id: ids).each { it.gallery = gallery }
  end
end
