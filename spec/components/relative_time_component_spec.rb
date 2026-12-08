require "rails_helper"

RSpec.describe RelativeTimeComponent, type: :component do
  it "shows the relative time in a time element with an ISO datetime" do
    time = Time.utc(2026, 12, 8, 18, 28, 5)

    travel_to(time + 3.minutes) do
      render_inline(described_class.new(time:))
    end

    element = page.find("time")
    expect(element.text).to eq("3 minutes ago")
    expect(element[:datetime]).to eq("2026-12-08T18:28:05Z")
  end

  it "falls back to the exact UTC time in the title" do
    time = Time.utc(2026, 12, 8, 18, 28, 5)

    render_inline(described_class.new(time:))

    expect(page.find("time")[:title]).to eq("2026-12-08 18:28 UTC")
  end

  it "converts a zoned time to UTC for the title and datetime" do
    time = Time.find_zone!("Tokyo").local(2026, 12, 9, 3, 28)

    render_inline(described_class.new(time:))

    element = page.find("time")
    expect(element[:title]).to eq("2026-12-08 18:28 UTC")
    expect(element[:datetime]).to eq("2026-12-08T18:28:00Z")
  end

  it "attaches the local-time controller" do
    render_inline(described_class.new(time: Time.current))

    expect(page).to have_css("time[data-controller='local-time']")
  end
end
