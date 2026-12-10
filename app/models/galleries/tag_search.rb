# typed: strict

module Galleries
  class TagSearch
    include ActiveModel::Model

    sig { returns(Gallery) }
    attr_accessor :gallery

    sig { returns(T.nilable(Galleries::Image)) }
    attr_accessor :image

    sig { returns(T.nilable(Galleries::Tag)) }
    attr_accessor :auto_add_source

    sig { returns(T.nilable(String)) }
    attr_accessor :query

    sig { returns(T.nilable(T::Array[Integer])) }
    attr_accessor :excluded_ids

    sig do
      params(
        gallery: Gallery,
        image: T.nilable(Galleries::Image),
        auto_add_source: T.nilable(Galleries::Tag),
        query: T.nilable(String),
        excluded_ids: T.nilable(T::Array[Integer])
      ).void
    end
    def initialize(
      gallery:,
      image: nil,
      auto_add_source: nil,
      query: nil,
      excluded_ids: nil
    )
      @gallery = T.let(gallery, Gallery)
      @image = T.let(image, T.nilable(Galleries::Image))
      @auto_add_source = T.let(auto_add_source, T.nilable(Galleries::Tag))
      @query = T.let(query, T.nilable(String))
      @excluded_ids = T.let(excluded_ids, T.nilable(T::Array[Integer])) # mutineer:disable-line return_nil -- sig void
    end

    sig do
      returns(
        T.all(
          ActiveRecord::Relation,
          T::Enumerable[Galleries::Tag]
        )
      )
    end
    def results
      ilike = query&.strip
      return Tag.none if ilike.nil?
      ilike = ActiveRecord::Base.sanitize_sql_like(ilike)

      gallery
        .tags
        .where("galleries_tags.name ILIKE ?", "%#{ilike}%")
        .then { maybe_exclude_image_tags(it) }
        .then { maybe_exclude_auto_add_candidates(it) }
        .then { maybe_exclude_ids(it) }
        .order(image_tags_count: :desc, id: :asc)
    end

    private

    sig do
      params(
        scope: T.all(
          ActiveRecord::Relation,
          T::Enumerable[Galleries::Tag]
        )
      ).returns(
        T.all(
          ActiveRecord::Relation,
          T::Enumerable[Galleries::Tag]
        )
      )
    end
    def maybe_exclude_image_tags(scope)
      image = self.image
      if image.present?
        scope.where.not(id: image.tags.select(:id))
      else
        scope
      end
    end

    sig do
      params(
        scope: T.all(
          ActiveRecord::Relation,
          T::Enumerable[Galleries::Tag]
        )
      ).returns(
        T.all(
          ActiveRecord::Relation,
          T::Enumerable[Galleries::Tag]
        )
      )
    end
    def maybe_exclude_auto_add_candidates(scope)
      source = auto_add_source
      if source
        scope.where.not(id: source.unavailable_auto_add_tag_ids)
      else
        scope
      end
    end

    sig do
      params(
        scope: T.all(
          ActiveRecord::Relation,
          T::Enumerable[Galleries::Tag]
        )
      ).returns(
        T.all(
          ActiveRecord::Relation,
          T::Enumerable[Galleries::Tag]
        )
      )
    end
    def maybe_exclude_ids(scope)
      if excluded_ids.present?
        scope.where.not(id: excluded_ids)
      else
        scope
      end
    end
  end
end
