require "rails_helper"

RSpec.describe Spinel::ReleaseNotice do
  describe ".open" do
    it "creates one HPRB issue authored by the project owner" do
      create(:user)
      owner = create(:user)
      project = create(:issues_project, user: owner, key: "HPRB")
      create(:issue, user: owner, project:)
      stub = FakeSpinelRelease.latest("2026.12.06")

      issue = FakeSpinelRelease.with_pin("2026.11.29\n") do |pin|
        described_class.open(pin_path: pin)
      end

      expect(stub).to have_been_requested
      expect(issue).to be_persisted
      expect(issue.title).to eql("Upgrade Spinel to 2026.12.06")
      expect(issue.project).to eql(project)
      expect(issue.user).to eql(owner)
      expect(issue.number).to eql(2)
      expect(Issue.count).to eql(2)
    end

    it "writes one created entry with no token name" do
      project = create(:issues_project, key: "HPRB")
      bystander = create(:issue, project:, user: project.user)
      FakeSpinelRelease.latest("2026.12.06")

      issue = FakeSpinelRelease.with_pin("2026.11.29\n") do |pin|
        described_class.open(pin_path: pin)
      end

      expect(issue.activity_entries.sole).to have_attributes(
        kind: "created", api_token_name: nil, created_at: issue.created_at
      )
      expect(issue.activity_entries.sole.reload.created_at)
        .to eq(issue.reload.created_at)
      expect(bystander.activity_entries).to be_empty
    end

    it "creates a notice for a release one day later" do
      project = create(:issues_project, key: "HPRB")
      FakeSpinelRelease.latest("2026.11.30")

      issue = FakeSpinelRelease.with_pin("2026.11.29") do |pin|
        described_class.open(pin_path: pin)
      end

      expect(issue.title).to eql("Upgrade Spinel to 2026.11.30")
      expect(project.issues.count).to eql(1)
    end

    it "creates a notice across a year boundary" do
      project = create(:issues_project, key: "HPRB")
      FakeSpinelRelease.latest("2027.01.03")

      issue = FakeSpinelRelease.with_pin("2026.12.31\n") do |pin|
        described_class.open(pin_path: pin)
      end

      expect(issue.title).to eql("Upgrade Spinel to 2027.01.03")
      expect(project.issues.count).to eql(1)
    end

    it "creates a notice across a month boundary" do
      project = create(:issues_project, key: "HPRB")
      FakeSpinelRelease.latest("2026.10.01")

      issue = FakeSpinelRelease.with_pin("2026.09.30\n") do |pin|
        described_class.open(pin_path: pin)
      end

      expect(issue.title).to eql("Upgrade Spinel to 2026.10.01")
      expect(project.issues.count).to eql(1)
    end

    it "creates a notice for a same-day release" do
      project = create(:issues_project, key: "HPRB")
      FakeSpinelRelease.latest("2026.12.22.1")

      issue = FakeSpinelRelease.with_pin("2026.12.22\n") do |pin|
        described_class.open(pin_path: pin)
      end

      expect(issue.title).to eql("Upgrade Spinel to 2026.12.22.1")
      expect(project.issues.count).to eql(1)
    end

    it "describes the pin, the release, the page and the procedure" do
      create(:issues_project, key: "HPRB")
      FakeSpinelRelease.latest("2026.12.06")

      issue = FakeSpinelRelease.with_pin("2026.11.29\n") do |pin|
        described_class.open(pin_path: pin)
      end

      expect(issue.description).to include(
        "matz/spinel published the Spinel release 2026.12.06. The pin is\n" \
        "2026.11.29."
      )
      expect(issue.description).to include(
        "https://github.com/matz/spinel/releases/tag/2026.12.06"
      )
      expect(issue.description).to include("Upgrade Spinel")
      expect(issue.description).to include("`docs/spinel.md`")
      expect(issue.description).to include(
        "https://github.com/jutonz/homepage-rb/blob/main/docs/spinel.md" \
        "#upgrade-spinel"
      )
    end

    it "attaches no label and uses the default status" do
      owner = create(:user)
      create(:issues_label, user: owner)
      create(:issues_project, user: owner, key: "HPRB")
      FakeSpinelRelease.latest("2026.12.06")

      issue = FakeSpinelRelease.with_pin("2026.11.29\n") do |pin|
        described_class.open(pin_path: pin)
      end

      expect(issue.labels).to be_empty
      expect(issue.status).to eql(Issue.column_defaults.fetch("status"))
      expect(issue).to be_status_backlog
      expect(Issues::Label.count).to eql(1)
    end

    it "returns nil and creates nothing when the release equals the pin" do
      project = create(:issues_project, key: "HPRB")
      stub = FakeSpinelRelease.latest("2026.11.29")

      issue = FakeSpinelRelease.with_pin("2026.11.29\n") do |pin|
        described_class.open(pin_path: pin)
      end

      expect(stub).to have_been_requested
      expect(issue).to be_nil
      expect(project.issues.count).to eql(0)
    end

    it "returns nil when the release equals the pin and no project exists" do
      stub = FakeSpinelRelease.latest("2026.11.29")

      issue = FakeSpinelRelease.with_pin("2026.11.29\n") do |pin|
        described_class.open(pin_path: pin)
      end

      expect(stub).to have_been_requested
      expect(issue).to be_nil
    end

    it "raises when the pin is later than the release" do
      project = create(:issues_project, key: "HPRB")
      pairs = [
        ["2026.11.30", "2026.11.29"], ["2027.01.01", "2026.12.31"],
        ["2026.12.22.1", "2026.12.22"]
      ]

      stub = nil
      pairs.each do |pin_name, latest|
        stub = FakeSpinelRelease.latest(latest)

        expect {
          FakeSpinelRelease.with_pin(pin_name) do |pin|
            described_class.open(pin_path: pin)
          end
        }.to raise_error(
          described_class::PinAhead,
          "Pin #{pin_name} is later than the latest release #{latest}"
        )
      end
      expect(stub).to have_been_requested.times(pairs.size)
      expect(project.issues.count).to eql(0)
    end

    Issue.statuses.each_key do |status|
      it "creates nothing when a #{status} issue names the release" do
        project = create(:issues_project, key: "HPRB")
        create(
          :issue,
          user: project.user,
          project:,
          status:,
          title: "Chore: bump (Spinel 2026.12.06) soon"
        )
        FakeSpinelRelease.latest("2026.12.06")

        issue = FakeSpinelRelease.with_pin("2026.11.29\n") do |pin|
          described_class.open(pin_path: pin)
        end

        expect(issue).to be_nil
        expect(project.issues.count).to eql(1)
      end
    end

    it "creates one issue across two runs" do
      project = create(:issues_project, key: "HPRB")
      FakeSpinelRelease.latest("2026.12.06")

      first, second = 2.times.map do
        FakeSpinelRelease.with_pin("2026.11.29\n") do |pin|
          described_class.open(pin_path: pin)
        end
      end

      expect(first).to be_a(Issue)
      expect(second).to be_nil
      expect(project.issues.count).to eql(1)
    end

    it "creates a notice when an issue names an older release" do
      project = create(:issues_project, key: "HPRB")
      create(
        :issue,
        user: project.user,
        project:,
        title: "Upgrade Spinel to 2026.11.30"
      )
      FakeSpinelRelease.latest("2026.12.06")

      issue = FakeSpinelRelease.with_pin("2026.11.29\n") do |pin|
        described_class.open(pin_path: pin)
      end

      expect(issue.title).to eql("Upgrade Spinel to 2026.12.06")
      expect(project.issues.count).to eql(2)
    end

    it "ignores an issue of the same user in another project" do
      owner = create(:user)
      hprb = create(:issues_project, user: owner, key: "HPRB")
      other = create(:issues_project, user: owner, key: "OTHER")
      create(
        :issue,
        user: owner,
        project: other,
        title: "Upgrade Spinel to 2026.12.06"
      )
      FakeSpinelRelease.latest("2026.12.06")

      issue = FakeSpinelRelease.with_pin("2026.11.29\n") do |pin|
        described_class.open(pin_path: pin)
      end

      expect(issue.project).to eql(hprb)
      expect(other.issues.count).to eql(1)
    end

    it "ignores an issue in another user's project" do
      hprb = create(:issues_project, key: "HPRB")
      stranger = create(:issues_project, key: "STRANGER")
      create(
        :issue,
        user: stranger.user,
        project: stranger,
        title: "Upgrade Spinel to 2026.12.06"
      )
      FakeSpinelRelease.latest("2026.12.06")

      issue = FakeSpinelRelease.with_pin("2026.11.29\n") do |pin|
        described_class.open(pin_path: pin)
      end

      expect(issue.project).to eql(hprb)
      expect(stranger.issues.count).to eql(1)
    end

    it "raises when no project exists" do
      stub = FakeSpinelRelease.latest("2026.12.06")

      expect {
        FakeSpinelRelease.with_pin("2026.11.29\n") do |pin|
          described_class.open(pin_path: pin)
        end
      }.to raise_error(
        described_class::ProjectNotFound,
        "Expected one HPRB project, found 0"
      )
      expect(stub).to have_been_requested
      expect(Issue.count).to eql(0)
    end

    it "raises when no project has the key HPRB" do
      create(:issues_project, key: "WEB")
      FakeSpinelRelease.latest("2026.12.06")

      expect {
        FakeSpinelRelease.with_pin("2026.11.29\n") do |pin|
          described_class.open(pin_path: pin)
        end
      }.to raise_error(described_class::ProjectNotFound)
      expect(Issue.count).to eql(0)
    end

    it "raises when two users each own an HPRB project" do
      create(:issues_project, key: "HPRB")
      create(:issues_project, key: "HPRB")
      FakeSpinelRelease.latest("2026.12.06")

      expect {
        FakeSpinelRelease.with_pin("2026.11.29\n") do |pin|
          described_class.open(pin_path: pin)
        end
      }.to raise_error(
        described_class::ProjectNotFound,
        "Expected one HPRB project, found 2"
      )
      expect(Issue.count).to eql(0)
    end

    it "matches the project key without regard to case" do
      create(:issues_project, key: "HPRB")
      create(:issues_project, key: "hprb")
      FakeSpinelRelease.latest("2026.12.06")

      expect {
        FakeSpinelRelease.with_pin("2026.11.29\n") do |pin|
          described_class.open(pin_path: pin)
        end
      }.to raise_error(described_class::ProjectNotFound)
      expect(Issue.count).to eql(0)
    end

    it "raises when the pin file is missing" do
      create(:issues_project, key: "HPRB")
      FakeSpinelRelease.latest("2026.12.06")
      missing = Pathname.new(Dir.tmpdir).join("no-such-spinel-version")

      expect { described_class.open(pin_path: missing) }
        .to raise_error(Errno::ENOENT)
      expect(Issue.count).to eql(0)
    end

    it "raises when the pin is empty, padded or not a release name" do
      create(:issues_project, key: "HPRB")
      FakeSpinelRelease.latest("2026.12.06")

      ["", "master\n", " 2026.11.29\n", "2026.11.29 \n"].each do |contents|
        expect {
          FakeSpinelRelease.with_pin(contents) do |pin|
            described_class.open(pin_path: pin)
          end
        }.to raise_error(Spinel::ReleaseName::Malformed)
      end
      expect(Issue.count).to eql(0)
    end

    it "reads a pin with no trailing newline" do
      create(:issues_project, key: "HPRB")
      FakeSpinelRelease.latest("2026.12.06")

      issue = FakeSpinelRelease.with_pin("2026.11.29") do |pin|
        described_class.open(pin_path: pin)
      end

      expect(issue.description).to include("2026.11.29")
    end

    it "raises when the issue cannot be saved" do
      project = create(:issues_project, key: "HPRB")
      FakeSpinelRelease.latest("2026.12.06")
      allow_any_instance_of(Issue).to receive(:save_with_number)
        .and_return(false)

      expect {
        FakeSpinelRelease.with_pin("2026.11.29\n") do |pin|
          described_class.open(pin_path: pin)
        end
      }.to raise_error(ActiveRecord::RecordInvalid)
      expect(project.issues.count).to eql(0)
      expect(Issues::ActivityEntry.count).to eql(0)
    end

    it "reads the shipped pin file by default" do
      create(:issues_project, key: "HPRB")
      pinned = Rails.root.join("cli/.spinel-version").read.chomp
      FakeSpinelRelease.latest(pinned)

      issue = described_class.open

      expect(issue).to be_nil
    end
  end
end
