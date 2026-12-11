# typed: strict

class RelativeTimeComponent < ApplicationComponent
  erb_template <<~ERB
    <time
      datetime="<%= @time.utc.iso8601 %>"
      title="<%= @time.utc.strftime("%Y-%m-%d %H:%M %Z") %>"
      class="whitespace-nowrap"
      data-controller="local-time"
    ><%= helpers.time_ago_in_words(@time) %> ago</time>
  ERB

  sig { params(time: T.any(Time, ActiveSupport::TimeWithZone)).void }
  def initialize(time:)
    @time = time
  end
end
