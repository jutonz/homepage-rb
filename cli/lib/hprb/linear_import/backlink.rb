module Hprb
  module LinearImport
    module Backlink
      PREFIX = "Migrated from Linear: "

      def self.line(url)
        "#{PREFIX}#{url}"
      end

      def self.owns?(description, identifier)
        last = description.to_s.split("\n").last.to_s
        site = "#{Regexp.escape(PREFIX)}https://linear\\.app/[^/\\s]+/issue/"
        pattern = /\A#{site}#{Regexp.escape(identifier)}(\/\S*)?\z/
        pattern.match?(last)
      end

      def self.number_of(identifier)
        identifier.split("-").last.to_i
      end

      def self.team_of(identifier)
        identifier.rpartition("-").first
      end
    end
  end
end
