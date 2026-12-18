require "rails_helper"
require "sentry/test_helper"

RSpec.describe Spinel::ReleaseCheckJob do
  include ActiveJob::TestHelper
  include Sentry::TestHelper

  it "opens a release notice" do
    allow(Spinel::ReleaseNotice).to receive(:open)

    described_class.new.perform

    expect(Spinel::ReleaseNotice).to have_received(:open).with(no_args)
  end

  it "sends a Live update for the notice Issue that it opens" do
    owner = create(:user)
    other = create(:user)
    project = create(:issues_project, user: owner, key: "HPRB")
    FakeSpinelRelease.latest("2099.01.01")

    described_class.new.perform

    issue = project.issues.sole
    update = card_update(owner)
    expect(live_update_actions(owner)).to eq(LiveUpdates::ALL_ACTIONS)
    expect(issue.title).to eql("Upgrade Spinel to 2099.01.01")
    expect(update["target"])
      .to eql(Issues::BoardComponent.column_id(project, "backlog"))
    expect(update.card).to have_text("Upgrade Spinel to 2099.01.01")
    expect(live_updates(other)).to be_empty
  end

  it "sends no Live update when it opens no Issue" do
    owner = create(:user)
    project = create(:issues_project, user: owner, key: "HPRB")
    pin = Spinel::ReleaseNotice::PIN_PATH.read.chomp
    FakeSpinelRelease.latest(pin)

    described_class.new.perform

    expect(project.issues.count).to eql(0)
    expect(live_updates(owner)).to be_empty
  end

  it "retries on a server error, then raises" do
    stub = FakeSpinelRelease.stub.to_return(status: 503, body: "{}")
    project = create(:issues_project, key: "HPRB")

    error = JobFailure.capture do
      perform_enqueued_jobs { described_class.perform_now }
    end

    expect(error).to be_a(Faraday::ServerError)

    expect(stub).to have_been_requested.times(5)
    expect(project.issues.count).to eql(0)
  end

  it "reports the final failure to Sentry once, after the retries" do
    setup_sentry_test
    stub = FakeSpinelRelease.stub.to_return(status: 503, body: "{}")

    JobFailure.capture do
      perform_enqueued_jobs { described_class.perform_later }
    end

    errors = sentry_events.grep(Sentry::ErrorEvent)
    expect(stub).to have_been_requested.times(5)
    expect(errors.size).to eql(1)
    expect(extract_sentry_exceptions(errors.last).map(&:type))
      .to include("Faraday::ServerError")
  ensure
    teardown_sentry_test
  end

  it "retries on a timeout" do
    stub = FakeSpinelRelease.stub.to_raise(Net::ReadTimeout)

    error = JobFailure.capture do
      perform_enqueued_jobs { described_class.perform_now }
    end

    expect(error).to be_a(Faraday::TimeoutError)

    expect(stub).to have_been_requested.times(5)
  end

  it "raises at once when the connection fails" do
    stub = FakeSpinelRelease.stub.to_raise(Faraday::ConnectionFailed)

    error = JobFailure.capture do
      perform_enqueued_jobs { described_class.perform_now }
    end

    expect(error).to be_a(Faraday::ConnectionFailed)

    expect(stub).to have_been_requested.once
  end

  it "runs on the background queue" do
    expect(described_class.new.queue_name).to eql("background")
  end

  describe "the recurring schedule" do
    it "runs weekly on Mondays at 14:00 in production only" do
      config = YAML.load_file(Rails.root.join("config/recurring.yml"))

      entry = config.fetch("production").fetch("spinel_release_check")

      expect(entry).to eql(
        "class" => "Spinel::ReleaseCheckJob",
        "schedule" => "0 14 * * 1"
      )
      expect(config.keys).to eql(["production"])
    end
  end
end
