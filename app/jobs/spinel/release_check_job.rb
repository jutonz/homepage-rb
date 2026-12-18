# typed: strict

module Spinel
  class ReleaseCheckJob < ApplicationJob
    queue_as :background

    retry_on Faraday::ServerError

    sig { void }
    def perform
      issue = Spinel::ReleaseNotice.open
      Issues::Broadcaster.issue_changed(issue) if issue
    end
  end
end
