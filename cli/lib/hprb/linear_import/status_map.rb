module Hprb
  module LinearImport
    module StatusMap
      NAMES = {
        "backlog" => "backlog", "ready" => "ready",
        "in progress" => "in_progress", "in review" => "in_review",
        "done" => "done", "canceled" => "cancelled",
        "cancelled" => "cancelled", "duplicate" => "cancelled"
      }
      TYPES = {
        "triage" => "backlog", "backlog" => "backlog",
        "unstarted" => "ready", "started" => "in_progress",
        "completed" => "done", "canceled" => "cancelled",
        "duplicate" => "cancelled"
      }

      def self.call(name, type)
        NAMES[name.to_s.downcase] || TYPES.fetch(type.to_s, "backlog")
      end
    end
  end
end
