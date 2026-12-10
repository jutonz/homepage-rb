module Hprb
  class LabelChange
    def initialize(add, remove)
      @add = add
      @remove = remove
    end

    def empty?
      @add.empty? && @remove.empty?
    end

    def conflict
      removed = @remove.map { |name| name.downcase }
      @add.find { |name| removed.include?(name.downcase) }
    end

    def apply(current)
      names = []
      (current + @add).each do |name|
        next if names.any? { |kept| kept.downcase == name.downcase }
        names << name
      end
      removed = @remove.map { |name| name.downcase }
      names.reject { |name| removed.include?(name.downcase) }
    end
  end
end
