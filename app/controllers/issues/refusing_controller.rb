# typed: strict

module Issues
  class RefusingController < ApplicationController
    abstract!

    private

    sig do
      params(
        issue: Issue,
        message: String,
        streams: T::Array[T.untyped]
      ).void
    end
    def refuse_change(issue, message, streams: [])
      respond_to do |format|
        format.turbo_stream do
          render(
            turbo_stream: [alert_stream(message), *streams],
            status: :unprocessable_content
          )
        end
        format.html do
          redirect_to(issue_path(issue), status: :see_other, alert: message)
        end
      end
    end

    sig { params(message: String).returns(T.untyped) }
    def alert_stream(message)
      turbo_stream.append(
        FlashStackComponent::ALERT_ID,
        FlashComponent.new(message:, type: :alert)
      )
    end
  end
end
