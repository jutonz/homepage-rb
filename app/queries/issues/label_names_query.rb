# typed: strict

module Issues
  class LabelNamesQuery
    extend T::Sig

    MALFORMED = "Labels must be an array of names"

    class Result < T::Struct
      const :labels, T::Array[Issues::Label]
      const :errors, T::Array[String]
    end

    sig do
      params(labels: ActiveRecord::Relation, names: T.untyped)
        .returns(Result)
    end
    def self.call(labels:, names:)
      stripped = stripped_names(names)
      return Result.new(labels: [], errors: [MALFORMED]) if stripped.nil?

      ids = []
      errors = []
      stripped.uniq(&:downcase).each do |name|
        id = labels.where("lower(name) = lower(?)", name).pick(:id)
        id ? ids << id : errors << "Unknown Label: #{name}"
      end
      Result.new(labels: labels.where(id: ids).in_name_order.to_a, errors:)
    end

    sig { params(names: T.untyped).returns(T.nilable(T::Array[String])) }
    def self.stripped_names(names)
      return nil unless names.is_a?(Array)
      return nil unless names.all? { it.is_a?(String) }

      stripped = names.map(&:strip)
      stripped.any?(&:empty?) ? nil : stripped
    end
    private_class_method :stripped_names
  end
end
