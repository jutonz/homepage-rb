require "json"
require "open3"
require "tmpdir"
require "yaml"
require_relative "../../../lib/dev/mutation_gate"
require_relative "../../support/git_repo"
require_relative "../../support/mutineer_report"

RSpec.describe MutationGate do
  include GitRepo
  include MutineerReport

  def fake_sha
    "0123456789abcdef0123456789abcdef01234567"
  end

  def with_repo(base_files: ["README.md"], &block)
    with_git_repo(base_files:, &block)
  end

  def with_tree(base_files: [])
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      base_files.each { |path| write(root, path) }
      yield(root)
    end
  end

  def put(root, path, content = "# #{path}\n")
    write(root, path, content)
    path
  end

  def commit_all(root, message = "change")
    git(root, "add", "-A")
    git(root, "commit", "-q", "-m", message)
  end

  def merge_base(root)
    out, _status = Open3.capture2("git", "merge-base", "main", "HEAD",
      chdir: root)
    out.strip
  end

  def plan(root, files: nil, specs: [], passthrough: [])
    return git_plan(root, specs:, passthrough:) unless files

    changes = MutationGate::Changes.new(files:, merge_base: fake_sha)
    MutationGate.new(root:, base: "main", changes:)
      .plan(report_dir: "tmp/mutineer", specs:, passthrough:)
  end

  def git_plan(root, specs:, passthrough:)
    MutationGate.plan(root:, base: "main", report_dir: "tmp/mutineer",
      specs:, passthrough:)
  end

  def app_run(root, **options)
    plan(root, **options).find { it.is_a?(MutationGate::Run) }
  end

  def cli_run(root, **options)
    plan(root, **options).find { it.source == "cli/bin" }
  end

  def library_run(root, **options)
    plan(root, **options).find { it.source == "cli/lib" }
  end

  def ruby_script(root, name)
    put(root, "cli/bin/#{name}", "#!/usr/bin/env ruby\nputs(1)\n")
  end

  def shell_script(root, name)
    put(root, "cli/bin/#{name}", "#!/bin/sh\necho 1\n")
  end

  def untracked_files(root)
    out, _status = Open3.capture2("git", "ls-files", "--others",
      "--exclude-standard", chdir: root)
    out.lines(chomp: true)
  end

  def tests_of(run)
    run.argv.each_cons(2).filter_map { |flag, path| path if flag == "--test" }
  end

  describe "Changes.from_git" do
    it "lists committed, staged, unstaged and untracked files" do
      with_repo(base_files: ["staged.rb", "unstaged.rb", "gone.rb"]) do |root|
        write(root, "committed.rb")
        git(root, "rm", "-q", "gone.rb")
        commit_all(root)
        write(root, "staged.rb", "# staged\n")
        git(root, "add", "staged.rb")
        write(root, "unstaged.rb", "# unstaged\n")
        write(root, "untracked.rb")

        changes = MutationGate::Changes.from_git(root:, base: "main")

        expect(changes.files).to contain_exactly(
          "committed.rb", "staged.rb", "unstaged.rb", "untracked.rb"
        )
      end
    end

    it "reports the merge-base of the base and HEAD" do
      with_repo do |root|
        write(root, "change.rb")
        commit_all(root)

        changes = MutationGate::Changes.from_git(root:, base: "main")

        expect(changes.merge_base).to eq(merge_base(root))
      end
    end

    it "raises with git's error outside a git repository" do
      with_tree do |root|
        expect { MutationGate::Changes.from_git(root:, base: "main") }
          .to raise_error(
            RuntimeError, /git merge-base main HEAD failed: ./
          )
      end
    end

    it "raises with git's error when the base does not exist" do
      with_repo do |root|
        expect { MutationGate::Changes.from_git(root:, base: "nope") }
          .to raise_error(
            RuntimeError, /git merge-base nope HEAD failed: /
          )
      end
    end
  end

  describe ".plan" do
    it "builds a mutineer command scoped to the merge-base" do
      with_repo do |root|
        write(root, "app/models/user.rb")
        write(root, "spec/models/user_spec.rb")
        commit_all(root)
        sha = merge_base(root)

        run = app_run(root)

        expect(run).to be_a(MutationGate::Run)
        expect(run.argv).to eq([
          "bundle", "exec", "mutineer", "run", "app",
          "--since", sha,
          "--test", "spec/models/user_spec.rb",
          "--format", "json", "--output", "tmp/mutineer/app.json",
          "--daemon", "--jobs", "4"
        ])
        expect(run.report).to eq("tmp/mutineer/app.json")
        expect(run.source).to eq("app")
        expect(run.chdir).to eq(root)
      end
    end

    it "includes committed, staged, unstaged, and untracked specs" do
      with_repo(base_files: ["spec/models/staged_spec.rb",
        "spec/models/unstaged_spec.rb"]) do |root|
        write(root, "app/models/user.rb")
        write(root, "spec/models/committed_spec.rb")
        commit_all(root)
        write(root, "spec/models/staged_spec.rb", "# staged\n")
        git(root, "add", "spec/models/staged_spec.rb")
        write(root, "spec/models/unstaged_spec.rb", "# unstaged\n")
        write(root, "spec/models/untracked_spec.rb")

        run = app_run(root)

        expect(tests_of(run)).to contain_exactly(
          "spec/models/committed_spec.rb",
          "spec/models/staged_spec.rb",
          "spec/models/unstaged_spec.rb",
          "spec/models/untracked_spec.rb"
        )
      end
    end

    it "excludes deleted specs and deleted app files" do
      with_repo(base_files: ["app/models/gone.rb",
        "spec/models/gone_spec.rb", "spec/models/old_spec.rb"]) do |root|
        write(root, "app/models/user.rb")
        write(root, "spec/models/user_spec.rb")
        git(root, "rm", "-q", "app/models/gone.rb", "spec/models/old_spec.rb")
        commit_all(root)

        run = app_run(root)

        expect(tests_of(run)).to eq(["spec/models/user_spec.rb"])
      end
    end

    it "pairs a changed app file with its mirrored spec" do
      with_tree(base_files: ["spec/models/user_spec.rb"]) do |root|
        files = [
          put(root, "app/models/user.rb"),
          put(root, "app/models/post.rb")
        ]

        run = app_run(root, files:)

        expect(tests_of(run)).to eq(["spec/models/user_spec.rb"])
      end
    end

    it "pairs an untracked app file with its mirrored spec" do
      with_repo(base_files: ["spec/models/user_spec.rb"]) do |root|
        write(root, "app/models/user.rb")

        run = app_run(root)

        expect(tests_of(run)).to eq(["spec/models/user_spec.rb"])
      end
    end

    it "pairs a changed controller with its request specs" do
      with_tree(base_files: ["spec/requests/galleries_spec.rb",
        "spec/requests/homes_controller_spec.rb"]) do |root|
        files = [
          put(root, "app/controllers/galleries_controller.rb"),
          put(root, "app/controllers/homes_controller.rb"),
          put(root, "app/controllers/posts_controller.rb")
        ]

        run = app_run(root, files:)

        expect(tests_of(run)).to contain_exactly(
          "spec/requests/galleries_spec.rb",
          "spec/requests/homes_controller_spec.rb"
        )
      end
    end

    it "leaves system specs out of the default selection" do
      with_tree do |root|
        files = [
          put(root, "app/models/user.rb"),
          put(root, "spec/models/user_spec.rb"),
          put(root, "spec/system/users_spec.rb")
        ]

        run = app_run(root, files:)

        expect(tests_of(run)).to eq(["spec/models/user_spec.rb"])
      end
    end

    it "replaces the default selection with named specs" do
      with_tree do |root|
        files = [
          put(root, "app/models/user.rb"),
          put(root, "spec/models/user_spec.rb")
        ]

        run = app_run(root, files:, specs: ["spec/system/users_spec.rb"])

        expect(tests_of(run)).to eq(["spec/system/users_spec.rb"])
        expect(run.argv.each_cons(2)).to include(["--since", fake_sha])
      end
    end

    it "skips successfully when nothing changed under a source" do
      with_tree do |root|
        files = [
          put(root, "spec/models/user_spec.rb"),
          put(root, "README.md", "# changed\n")
        ]

        steps = plan(root, files:)

        expect(steps.map(&:class)).to eq([MutationGate::Skip])
        expect(steps.first.success).to be(true)
        expect(steps.first.message).to eq("Nothing to mutate: no Ruby " \
          "changed under app/, cli/bin/ or cli/lib/ since main.")
      end
    end

    it "stops when it finds no specs to run" do
      with_tree do |root|
        files = [put(root, "app/models/user.rb")]

        steps = plan(root, files:)

        expect(steps.map(&:class)).to eq([MutationGate::Skip])
        expect(steps.first.success).to be(false)
        expect(steps.first.message).to eq("No specs to run. Name spec " \
          "files: bin/mutate spec/path/to_spec.rb")
      end
    end

    it "gives an app-only branch one step and no cli notice" do
      with_tree do |root|
        files = [
          put(root, "app/models/user.rb"),
          put(root, "spec/models/user_spec.rb")
        ]

        steps = plan(root, files:)

        expect(steps.map(&:class)).to eq([MutationGate::Run])
        expect(steps.map(&:source)).to eq(["app"])
      end
    end

    it "gives a cli-only branch one run from cli/" do
      with_tree(base_files: ["cli/spec/bin/package_release_spec.rb"]) do |root|
        files = [ruby_script(root, "package-release")]

        steps = plan(root, files:)

        expect(steps.map(&:class)).to eq([MutationGate::Run])
        expect(steps.first.source).to eq("cli/bin")
        expect(steps.first.chdir).to eq(File.join(root, "cli"))
        expect(steps.first.prefix).to eq("cli/")
        expect(steps.first.report).to eq("tmp/mutineer/cli.json")
        expect(steps.first.argv).to eq([
          "bundle", "exec", "mutineer", "run", "bin/package-release",
          "--since", fake_sha,
          "--test", "spec/bin/package_release_spec.rb",
          "--test-command", "bundle exec rspec --order defined %{files}",
          "--format", "json", "--output", "tmp/mutineer/cli.json"
        ])
      end
    end

    it "names every changed script and its spec in one cli run" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb",
        "cli/spec/bin/release_due_spec.rb",
        "cli/spec/bin/package_release_spec.rb"]) do |root|
        files = [
          ruby_script(root, "tap-due"),
          ruby_script(root, "release-due")
        ]

        steps = plan(root, files:)

        expect(steps.size).to eq(1)
        expect(steps.first.argv.slice(4, 2)).to eq([
          "bin/release-due", "bin/tap-due"
        ])
        expect(tests_of(steps.first)).to eq([
          "spec/bin/release_due_spec.rb", "spec/bin/tap_due_spec.rb"
        ])
      end
    end

    it "runs app first, then cli, each with its own report" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        files = [
          put(root, "app/models/user.rb"),
          put(root, "spec/models/user_spec.rb"),
          ruby_script(root, "tap-due")
        ]

        steps = plan(root, files:)

        expect(steps.map(&:source)).to eq(["app", "cli/bin"])
        expect(steps.map(&:report)).to eq([
          "tmp/mutineer/app.json", "tmp/mutineer/cli.json"
        ])
      end
    end

    it "starts no cli run for a cli spec change alone" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        files = [put(root, "cli/spec/bin/tap_due_spec.rb", "# edited\n")]

        steps = plan(root, files:)

        expect(steps.map(&:class)).to eq([MutationGate::Skip])
        expect(steps.first.success).to be(true)
        expect(steps.first.message).to eq("Nothing to mutate: no Ruby " \
          "changed under app/, cli/bin/ or cli/lib/ since main.")
      end
    end

    it "does not widen the cli tests with changed cli specs" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb",
        "cli/spec/bin/build_spec.rb"]) do |root|
        files = [
          ruby_script(root, "tap-due"),
          put(root, "cli/spec/bin/build_spec.rb", "# edited\n")
        ]

        run = cli_run(root, files:)

        expect(tests_of(run)).to eq(["spec/bin/tap_due_spec.rb"])
      end
    end

    it "leaves shell scripts out of the plan" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        files = [
          shell_script(root, "build"),
          shell_script(root, "install-spinel"),
          put(root, "cli/lib/hprb.rb")
        ]

        steps = plan(root, files:)

        expect(steps.map(&:source)).to eq(["cli/lib"])
      end
    end

    it "gives shell scripts alone a skip" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        files = [shell_script(root, "build")]

        steps = plan(root, files:)

        expect(steps.map(&:class)).to eq([MutationGate::Skip])
        expect(steps.first.message).to match(/nothing to mutate/i)
      end
    end

    it "mutates changed cli/lib files from cli/ against every spec" do
      with_tree do |root|
        files = [
          put(root, "cli/lib/hprb/client.rb"),
          put(root, "cli/lib/hprb/cli.rb")
        ]

        run = library_run(root, files:)

        expect(run).to be_a(MutationGate::Run)
        expect(run.argv).to eq([
          "bundle", "exec", "mutineer", "run",
          "lib/hprb/cli.rb", "lib/hprb/client.rb",
          "--since", fake_sha,
          "--test", "spec/hprb",
          "--boot", "lib/hprb/cli.rb",
          "--format", "json", "--output", "tmp/mutineer/cli-lib.json"
        ])
        expect(run.source).to eq("cli/lib")
        expect(run.chdir).to eq(File.join(root, "cli"))
        expect(run.report).to eq("tmp/mutineer/cli-lib.json")
        expect(run.prefix).to eq("cli/")
      end
    end

    it "counts an untracked cli/lib file as changed" do
      with_repo do |root|
        write(root, "cli/lib/hprb/fresh.rb")

        steps = plan(root)

        expect(steps.map(&:source)).to eq(["cli/lib"])
        expect(steps.first.argv.slice(4, 1)).to eq(["lib/hprb/fresh.rb"])
      end
    end

    it "puts only ruby files under cli/lib/ in the cli/lib run" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        files = [
          put(root, "cli/lib/hprb/cli.rb"),
          put(root, "cli/lib/hprb/notes.txt"),
          put(root, "cli/lib_extra/x.rb"),
          put(root, "cli/parity/stub_server.rb"),
          put(root, "cli/exe/hprb.rb")
        ]

        run = library_run(root, files:)

        expect(run.argv.slice(4, 2)).to eq(["lib/hprb/cli.rb", "--since"])
      end
    end

    it "gives parity, exe and non-ruby changes alone a skip" do
      with_tree do |root|
        files = [
          put(root, "cli/lib/hprb/notes.txt"),
          put(root, "cli/parity/stub_server.rb"),
          put(root, "cli/exe/hprb.rb")
        ]

        steps = plan(root, files:)

        expect(steps.map(&:class)).to eq([MutationGate::Skip])
        expect(steps.first.success).to be(true)
      end
    end

    it "gives a cli/lib change no cli/bin run and no script spec check" do
      with_tree do |root|
        files = [put(root, "cli/lib/hprb/cli.rb")]

        steps = plan(root, files:)

        expect(steps.map(&:source)).to eq(["cli/lib"])
        expect(steps.first.argv).not_to include("--test-command")
      end
    end

    it "runs app, cli/bin and cli/lib in that order" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        files = [
          put(root, "app/models/user.rb"),
          put(root, "spec/models/user_spec.rb"),
          ruby_script(root, "tap-due"),
          put(root, "cli/lib/hprb/cli.rb")
        ]

        steps = plan(root, files:)

        expect(steps.map(&:source)).to eq(["app", "cli/bin", "cli/lib"])
        expect(steps.map(&:report)).to eq([
          "tmp/mutineer/app.json", "tmp/mutineer/cli.json",
          "tmp/mutineer/cli-lib.json"
        ])
      end
    end

    it "lists cli/lib files in sorted order whatever order git reports" do
      with_repo do |root|
        write(root, "cli/lib/hprb/zeta.rb")
        commit_all(root)
        write(root, "cli/lib/hprb/alpha.rb")
        write(root, "cli/lib/hprb/mid.rb")

        run = library_run(root)

        expect(run.argv.slice(4, 4)).to eq([
          "lib/hprb/alpha.rb", "lib/hprb/mid.rb", "lib/hprb/zeta.rb",
          "--since"
        ])
      end
    end

    it "routes a named cli/spec/hprb spec to the cli/lib run only" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        files = [
          put(root, "app/models/user.rb"),
          put(root, "spec/models/user_spec.rb"),
          ruby_script(root, "tap-due"),
          put(root, "cli/lib/hprb/cli.rb")
        ]

        steps = plan(root, files:, specs: ["cli/spec/hprb/client_spec.rb"])

        expect(steps.map(&:source)).to eq(["app", "cli/bin", "cli/lib"])
        expect(tests_of(steps[0])).to eq(["spec/models/user_spec.rb"])
        expect(tests_of(steps[1])).to eq(["spec/bin/tap_due_spec.rb"])
        expect(tests_of(steps[2])).to eq(["spec/hprb/client_spec.rb"])
      end
    end

    it "sends a named cli/spec/bin spec to the cli/bin run only" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        files = [
          ruby_script(root, "tap-due"),
          put(root, "cli/lib/hprb/cli.rb")
        ]

        steps = plan(root, files:, specs: ["cli/spec/bin/other_spec.rb"])

        expect(steps.map(&:source)).to eq(["cli/bin", "cli/lib"])
        expect(tests_of(steps[0])).to eq(["spec/bin/other_spec.rb"])
        expect(tests_of(steps[1])).to eq(["spec/hprb"])
      end
    end

    it "sends a spec in a cli/spec/hprb_extra dir to the cli/bin run" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        files = [
          ruby_script(root, "tap-due"),
          put(root, "cli/lib/hprb/cli.rb")
        ]

        steps = plan(root, files:, specs: ["cli/spec/hprb_extra/x_spec.rb"])

        expect(steps.map(&:source)).to eq(["cli/bin", "cli/lib"])
        expect(tests_of(steps[0])).to eq(["spec/hprb_extra/x_spec.rb"])
        expect(tests_of(steps[1])).to eq(["spec/hprb"])
      end
    end

    it "keeps the cli/lib default when only an app spec is named" do
      with_tree do |root|
        files = [
          put(root, "app/models/user.rb"),
          put(root, "cli/lib/hprb/cli.rb")
        ]

        steps = plan(root, files:, specs: ["spec/models/user_spec.rb"])

        expect(steps.map(&:source)).to eq(["app", "cli/lib"])
        expect(tests_of(steps[0])).to eq(["spec/models/user_spec.rb"])
        expect(tests_of(steps[1])).to eq(["spec/hprb"])
      end
    end

    it "mutates the ruby script and leaves the shell script out" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb",
        "cli/spec/bin/build_spec.rb"]) do |root|
        files = [
          ruby_script(root, "tap-due"),
          shell_script(root, "build")
        ]

        run = cli_run(root, files:)

        expect(run.argv.slice(4, 2)).to eq(["bin/tap-due", "--since"])
        expect(tests_of(run)).to eq(["spec/bin/tap_due_spec.rb"])
      end
    end

    it "fails and names a changed script that has no spec" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        files = [
          put(root, "app/models/user.rb"),
          put(root, "spec/models/user_spec.rb"),
          ruby_script(root, "tap-due"),
          ruby_script(root, "foo-bar"),
          ruby_script(root, "baz")
        ]

        steps = plan(root, files:)

        expect(steps.map(&:class)).to eq([MutationGate::Run,
          MutationGate::Skip])
        expect(steps.last.success).to be(false)
        expect(steps.last.message).to eq(
          "No spec for cli/bin/baz, cli/bin/foo-bar. Add " \
          "cli/spec/bin/baz_spec.rb, cli/spec/bin/foo_bar_spec.rb."
        )
      end
    end

    it "lists scripts in sorted order whatever order git reports" do
      with_repo(base_files: ["cli/spec/bin/tap_due_spec.rb",
        "cli/spec/bin/release_due_spec.rb"]) do |root|
        ruby_script(root, "tap-due")
        commit_all(root)
        ruby_script(root, "release-due")

        run = cli_run(root)

        expect(run.argv.slice(4, 2)).to eq([
          "bin/release-due", "bin/tap-due"
        ])
        expect(tests_of(run)).to eq([
          "spec/bin/release_due_spec.rb", "spec/bin/tap_due_spec.rb"
        ])
      end
    end

    it "leaves a ruby script outside cli/bin out of the cli run" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        files = [
          ruby_script(root, "tap-due"),
          ruby_script(root, "sub/nested"),
          put(root, "cli/tool", "#!/usr/bin/env ruby\nputs(1)\n")
        ]

        run = cli_run(root, files:)

        expect(run.argv.slice(4, 2)).to eq(["bin/tap-due", "--since"])
      end
    end

    it "leaves a file without a ruby shebang out of the cli run" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        files = [
          ruby_script(root, "tap-due"),
          put(root, "cli/bin/notes", "# a ruby script, they say\n"),
          put(root, "cli/bin/blank", "")
        ]

        run = cli_run(root, files:)

        expect(run.argv.slice(4, 2)).to eq(["bin/tap-due", "--since"])
      end
    end

    it "gives a file without a ruby shebang no cli run at all" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        files = [
          put(root, "cli/bin/notes", "# a ruby script, they say\n"),
          put(root, "cli/bin/blank", "")
        ]

        steps = plan(root, files:)

        expect(steps.map(&:class)).to eq([MutationGate::Skip])
        expect(steps.first.success).to be(true)
      end
    end

    it "does not send a spec under a cli-like folder to the cli run" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        files = [
          put(root, "app/models/user.rb"),
          ruby_script(root, "tap-due")
        ]

        steps = plan(root, files:, specs: ["cliff/x_spec.rb"])

        expect(steps.map(&:source)).to eq(["app", "cli/bin"])
        expect(tests_of(steps.first)).to eq(["cliff/x_spec.rb"])
        expect(tests_of(steps.last)).to eq(["spec/bin/tap_due_spec.rb"])
      end
    end

    it "routes a named cli spec to the cli run only" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        files = [
          put(root, "app/models/user.rb"),
          put(root, "spec/models/user_spec.rb"),
          ruby_script(root, "tap-due")
        ]

        steps = plan(root, files:, specs: ["cli/spec/bin/other_spec.rb"])

        expect(steps.map(&:source)).to eq(["app", "cli/bin"])
        expect(tests_of(steps.first)).to eq(["spec/models/user_spec.rb"])
        expect(tests_of(steps.last)).to eq(["spec/bin/other_spec.rb"])
      end
    end

    it "routes a named app spec to the app run only" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        files = [
          put(root, "app/models/user.rb"),
          ruby_script(root, "tap-due")
        ]

        steps = plan(root, files:, specs: ["spec/models/user_spec.rb"])

        expect(tests_of(steps.first)).to eq(["spec/models/user_spec.rb"])
        expect(tests_of(steps.last)).to eq(["spec/bin/tap_due_spec.rb"])
      end
    end

    it "lets a named cli spec stand in for a missing script spec" do
      with_tree do |root|
        files = [ruby_script(root, "tap-due")]

        steps = plan(root, files:, specs: ["cli/spec/bin/tap_due_spec.rb"])

        expect(steps.map(&:class)).to eq([MutationGate::Run])
        expect(tests_of(steps.first)).to eq(["spec/bin/tap_due_spec.rb"])
      end
    end

    it "appends passthrough arguments to every run" do
      with_tree(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        files = [
          put(root, "app/models/user.rb"),
          put(root, "spec/models/user_spec.rb"),
          ruby_script(root, "tap-due"),
          put(root, "cli/lib/hprb/cli.rb")
        ]

        steps = plan(root, files:, passthrough: ["--only", "X"])

        expect(steps.map(&:class)).to eq([MutationGate::Run] * 3)
        expect(steps.map { it.argv.last(2) }).to eq([["--only", "X"]] * 3)
      end
    end

    it "ignores mutineer lock directories and backups under cli/bin" do
      gitignore = File.read(File.expand_path("../../../.gitignore", __dir__))
      with_repo(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        write(root, ".gitignore", gitignore)
        write(root, "cli/bin/.mutineer/lock")
        write(root, "cli/bin/tap-due.mutineer-backup", "#!/usr/bin/env ruby\n")
        write(root, "cli/lib/.mutineer/lock")

        steps = plan(root)

        expect(untracked_files(root)).to eq([".gitignore"])
        expect(steps.map(&:message)).to eq([
          "Nothing to mutate: no Ruby changed under app/, cli/bin/ or " \
          "cli/lib/ since main."
        ])
      end
    end

    it "plans a run once a ruby script changes beside ignored leftovers" do
      gitignore = File.read(File.expand_path("../../../.gitignore", __dir__))
      with_repo(base_files: ["cli/spec/bin/tap_due_spec.rb"]) do |root|
        write(root, ".gitignore", gitignore)
        write(root, "cli/bin/.mutineer/lock")
        write(root, "cli/lib/.mutineer/lock")
        ruby_script(root, "tap-due")

        steps = plan(root)

        expect(untracked_files(root)).to eq([".gitignore", "cli/bin/tap-due"])
        expect(steps.map(&:class)).to eq([MutationGate::Run])
      end
    end
  end

  describe "cli/.mutineer.yml" do
    it "matches the root config except for the Rails keys" do
      root = File.expand_path("../../..", __dir__)
      app = YAML.safe_load_file(File.join(root, ".mutineer.yml"))
      cli = YAML.safe_load_file(File.join(root, "cli/.mutineer.yml"))

      expect(app).to include(
        "rails" => true, "daemon" => false,
        "shared_databases" => %w[cable queue]
      )
      expect(cli).to eq(app.except("rails", "daemon", "shared_databases"))
    end
  end

  describe ".verdict" do
    it "passes when every mutation was killed" do
      verdict = MutationGate.verdict(report)

      expect(verdict).to be_passed
      expect(verdict.survivors).to be_empty
      expect(verdict.uncovered).to be_empty
      expect(verdict.to_s).to eq("No surviving or uncovered mutations.\n")
    end

    it "fails and lists a survivor" do
      json = report(survivors: [mutant(line: 4, operator: "comparison")])

      verdict = MutationGate.verdict(json)

      expect(verdict).not_to be_passed
      expect(verdict.survivors.map(&:to_s)).to eq([
        "app/models/user.rb:4 comparison User#name (abc123def456)"
      ])
    end

    it "fails and lists an uncovered mutation" do
      json = report(no_coverage: [mutant(line: 7, operator: "return_nil")])

      verdict = MutationGate.verdict(json)

      expect(verdict).not_to be_passed
      expect(verdict.uncovered.map(&:to_s)).to eq([
        "app/models/user.rb:7 return_nil User#name (abc123def456)"
      ])
    end

    it "fails and lists a mutation that produced no verdict" do
      json = report(no_verdict: [unscored(status: "timeout")])

      verdict = MutationGate.verdict(json)

      expect(verdict).not_to be_passed
      expect(verdict.to_s).to eq(<<~TEXT)
        No verdict (1):
          app/models/user.rb:9 timeout User#name (abc123def456)
      TEXT
    end

    it "fails on an error that struck before any mutant ran" do
      crash = unscored(status: "error", details: "daemon exited",
        file: nil, line: nil, subject: nil, id: nil)
      json = report(no_verdict: [crash])

      verdict = MutationGate.verdict(json)

      expect(verdict).not_to be_passed
      expect(verdict.to_s).to eq(<<~TEXT)
        No verdict (1):
          error: daemon exited
      TEXT
    end

    it "passes but lists mutations that no test could run" do
      json = report(
        unplaceable: [mutant(line: 3, operator: "return_nil")],
        ran_at_load: [mutant(line: 5, operator: "statement_removal")]
      )

      verdict = MutationGate.verdict(json)

      expect(verdict).to be_passed
      expect(verdict.to_s).to eq(<<~TEXT)
        No surviving or uncovered mutations.
        Unplaceable (1):
          app/models/user.rb:3 return_nil User#name (abc123def456)
        Ran at load (1):
          app/models/user.rb:5 statement_removal User#name (abc123def456)
      TEXT
    end

    it "lists survivors and uncovered mutations together" do
      json = report(
        survivors: [mutant(line: 4, operator: "comparison")],
        no_coverage: [mutant(line: 7, operator: "return_nil")]
      )

      verdict = MutationGate.verdict(json)

      expect(verdict).not_to be_passed
      expect(verdict.to_s).to eq(<<~TEXT)
        Survived (1):
          app/models/user.rb:4 comparison User#name (abc123def456)
        No coverage (1):
          app/models/user.rb:7 return_nil User#name (abc123def456)
      TEXT
    end

    it "prefixes every file path when given a prefix" do
      json = report(
        survivors: [mutant(line: 4, operator: "comparison")],
        no_coverage: [mutant(line: 7, operator: "return_nil")],
        no_verdict: [unscored(status: "timeout")],
        unplaceable: [mutant(line: 3, operator: "return_nil")],
        ran_at_load: [mutant(line: 5, operator: "statement_removal")]
      )

      verdict = MutationGate.verdict(json, prefix: "cli/")

      expect(verdict.to_s).to eq(<<~TEXT)
        Survived (1):
          cli/app/models/user.rb:4 comparison User#name (abc123def456)
        No coverage (1):
          cli/app/models/user.rb:7 return_nil User#name (abc123def456)
        No verdict (1):
          cli/app/models/user.rb:9 timeout User#name (abc123def456)
        Unplaceable (1):
          cli/app/models/user.rb:3 return_nil User#name (abc123def456)
        Ran at load (1):
          cli/app/models/user.rb:5 statement_removal User#name (abc123def456)
      TEXT
    end

    it "uses its prefix when a run turns a report into a verdict" do
      run = MutationGate::Run.new(source: "cli/bin", chdir: "/x", argv: [],
        report: "r.json", prefix: "cli/")
      json = report(survivors: [mutant(line: 4, operator: "comparison")])

      verdict = run.verdict(json)

      expect(verdict.survivors.map(&:to_s)).to eq([
        "cli/app/models/user.rb:4 comparison User#name (abc123def456)"
      ])
    end
  end
end
