# typed: strict

module Spinel
  class ReleaseNotice
    class PinAhead < StandardError; end

    class ProjectNotFound < StandardError; end

    PIN_PATH = T.let(Rails.root.join("cli/.spinel-version"), Pathname)
    PROJECT_KEY = "HPRB"
    PROCEDURE_URL = T.let(
      "https://github.com/jutonz/homepage-rb/blob/main/docs/spinel.md" \
      "#upgrade-spinel",
      String
    )

    sig { params(pin_path: Pathname).returns(T.nilable(Issue)) }
    def self.open(pin_path: PIN_PATH) = new(pin_path:).open

    sig { params(pin_path: Pathname).void }
    def initialize(pin_path:)
      @pin_path = pin_path
    end

    sig { returns(T.nilable(Issue)) }
    def open
      pin = ReleaseName.parse(@pin_path.read.chomp)
      latest = LatestRelease.fetch
      if pin > latest
        raise(PinAhead, "Pin #{pin} is later than the latest release #{latest}")
      end
      return if pin == latest

      project = find_project
      return if project.issues.exists?(["title LIKE ?", like(latest)])

      create_notice(project:, pin:, latest:)
    end

    private

    sig { returns(Issues::Project) }
    def find_project
      projects =
        Issues::Project.where("lower(key) = lower(?)", PROJECT_KEY).to_a
      case projects
      in [project]
        project
      else
        raise(
          ProjectNotFound,
          "Expected one #{PROJECT_KEY} project, found #{projects.size}"
        )
      end
    end

    sig { params(name: ReleaseName).returns(String) }
    def like(name)
      "%#{Issue.sanitize_sql_like(name.to_s)}%"
    end

    sig do
      params(project: Issues::Project, pin: ReleaseName, latest: ReleaseName)
        .returns(Issue)
    end
    def create_notice(project:, pin:, latest:)
      issue = project.issues.new(
        user: project.user,
        title: "Upgrade Spinel to #{latest}",
        description: description(pin:, latest:)
      )
      saved = Issues::ActivityRecorder.new.create(issue) do
        issue.save_with_number
      end
      raise(ActiveRecord::RecordInvalid, issue) unless saved

      issue
    end

    sig { params(pin: ReleaseName, latest: ReleaseName).returns(String) }
    def description(pin:, latest:)
      <<~MARKDOWN
        matz/spinel published the Spinel release #{latest}. The pin is
        #{pin}.

        Release page: https://github.com/matz/spinel/releases/tag/#{latest}

        Follow the "Upgrade Spinel" section of `docs/spinel.md`:
        #{PROCEDURE_URL}
      MARKDOWN
    end
  end
end
