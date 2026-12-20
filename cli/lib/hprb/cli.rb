require "io/console"
require "json"
require "optparse"
require_relative "error"
require_relative "version"
require_relative "settings"
require_relative "config_file"
require_relative "client"
require_relative "trust_store"
require_relative "comment_list"
require_relative "gallery_list"
require_relative "issue_list"
require_relative "issue_links"
require_relative "issue_view"
require_relative "label_change"
require_relative "label_list"
require_relative "project_list"
require_relative "upload_progress"

module Hprb
  class CLI
    USAGE = "usage: hprb [--json] [--version] <command> [options]\n" \
      "commands: login, whoami, gallery list, gallery upload,\n" \
      "  issue comment add, issue comment delete, issue comment edit,\n" \
      "  issue comment list, issue create, issue link add, issue list,\n" \
      "  issue update, issue view, label create, label list, project list"
    GALLERY_USAGE = "usage: hprb gallery <command> [options]\n" \
      "commands: list, upload"
    GALLERY_UPLOAD_USAGE = "usage: hprb gallery upload --gallery ID FILE..."
    ISSUE_USAGE = "usage: hprb issue <command> [options]\n" \
      "commands: comment add, comment delete, comment edit, comment list,\n" \
      "  create, link add, list, update, view"
    ISSUE_CREATE_USAGE = "usage: hprb issue create --project KEY " \
      "--title TITLE [--status KEY]\n" \
      "  [--description TEXT | --description-file PATH]\n" \
      "  [--label NAME]... [--parent IDENTIFIER]"
    ISSUE_UPDATE_USAGE = "usage: hprb issue update IDENTIFIER " \
      "[--title TITLE] [--status KEY] [--pr-url URL]\n" \
      "  [--description TEXT | --description-file PATH]\n" \
      "  [--add-label NAME]... [--remove-label NAME]... " \
      "[--parent IDENTIFIER]"
    ISSUE_COMMENT_USAGE = "usage: hprb issue comment <command> [options]\n" \
      "commands: add, delete, edit, list"
    ISSUE_COMMENT_ADD_USAGE =
      "usage: hprb issue comment add IDENTIFIER --body-file PATH"
    ISSUE_COMMENT_DELETE_USAGE =
      "usage: hprb issue comment delete IDENTIFIER COMMENT_ID"
    ISSUE_COMMENT_EDIT_USAGE = "usage: hprb issue comment edit IDENTIFIER " \
      "COMMENT_ID --body-file PATH"
    ISSUE_COMMENT_LIST_USAGE = "usage: hprb issue comment list IDENTIFIER"
    ISSUE_LINK_USAGE = "usage: hprb issue link <command> [options]\n" \
      "commands: add"
    ISSUE_LINK_ADD_USAGE = "usage: hprb issue link add IDENTIFIER " \
      "blocks|blocked_by|related|duplicate_of|duplicated_by OTHER"
    LINK_PHRASES = {
      "blocks" => "blocks", "blocked_by" => "is blocked by",
      "related" => "is related to", "duplicate_of" => "is a duplicate of",
      "duplicated_by" => "is duplicated by"
    }
    LABEL_USAGE = "usage: hprb label <command> [options]\n" \
      "commands: create, list"
    LABEL_CREATE_USAGE = "usage: hprb label create NAME"
    ISSUE_VIEW_USAGE = "usage: hprb issue view IDENTIFIER"
    PROJECT_USAGE = "usage: hprb project <command> [options]\n" \
      "commands: list"

    def initialize(env, stdin, stdout, stderr)
      @env = env
      @stdin = stdin
      @stdout = stdout
      @stderr = stderr
      @json = false # mutineer:disable-line return_nil -- read only as a flag
    end

    def run(argv)
      args = argv.dup
      command = parse_global(args)
      return 0 if command == "--version" || command == "--help"
      TrustStore.prepare(@env)
      dispatch(command, args)
      0
    rescue ValidationError => error
      error.messages.each { |message| @stderr.puts("hprb: #{message}") }
      error.status
    rescue Error => error
      @stderr.puts("hprb: #{error.message}")
      error.status
    rescue OptionParser::ParseError => error
      @stderr.puts("hprb: #{error.message}")
      2
    end

    private

    def parse_global(args)
      version = false
      help = false
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.on("--version") { version = true }
      parser.on("-h", "--help") { help = true }
      parser.order!(args)
      if help
        @stdout.puts(USAGE)
        return "--help"
      end
      if version
        print_version
        return "--version"
      end
      command = args.shift
      raise(UsageError.new(USAGE)) if command.nil?
      command
    end

    def dispatch(command, args)
      case command
      when "login" then login(args)
      when "whoami" then whoami(args)
      when "gallery" then gallery(args)
      when "issue" then issue(args)
      when "label" then label(args)
      when "project" then project(args)
      else raise(UsageError.new("unknown command: #{command}"))
      end
    end

    def print_version
      if @json
        @stdout.puts(JSON.generate({"version" => VERSION}))
      else
        @stdout.puts("hprb #{VERSION}")
      end
    end

    def login(args)
      url_flag = nil
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.on("--url URL") { |value| url_flag = value }
      parser.parse!(args)
      reject_extra(args)
      Client.parse_base(url_flag) unless url_flag.to_s.empty?
      file = config_file
      settings = Settings.resolve(@env, file.read, url_flag)
      Client.parse_base(settings.url)
      token = read_token
      user = Client.new(settings.url, token).get("/api/current_user")
      file.write(settings.url, token)
      report_user(settings.url, user)
    end

    def whoami(args)
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.parse!(args)
      reject_extra(args)
      settings = Settings.resolve(@env, config_file.read)
      user = logged_in_client(settings).get("/api/current_user")
      report_user(settings.url, user)
    end

    def gallery(args)
      subcommand = args.shift
      case subcommand
      when "list" then gallery_list(args)
      when "upload" then gallery_upload(args)
      when nil then raise(UsageError.new(GALLERY_USAGE))
      else raise(UsageError.new("unknown gallery command: #{subcommand}"))
      end
    end

    def gallery_list(args)
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.parse!(args)
      reject_extra(args)
      client = logged_in_client(Settings.resolve(@env, config_file.read))
      body = client.get("/api/galleries")
      list = GalleryList.from_response(body, client.origin)
      print_lines(list)
    end

    def gallery_upload(args)
      gallery = nil
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.on("--gallery ID") { |value| gallery = value }
      parser.parse!(args)
      if gallery.to_s.empty? || args.empty?
        raise(UsageError.new(GALLERY_UPLOAD_USAGE))
      end
      client = logged_in_client(Settings.resolve(@env, config_file.read))
      path = "/api/galleries/#{URI.encode_uri_component(gallery)}/images"
      uploaded = []
      begin
        args.each do |file_path| # mutineer:disable-line collection_method -- dispatch discards the return value
          name = upload_name(file_path)
          id = upload_file(client, path, file_path, name, gallery)
          uploaded << {"file" => name, "id" => id}
          @stdout.puts("Uploaded #{name} as image #{id}") unless @json
        end
      ensure
        @stdout.puts(JSON.generate({"images" => uploaded})) if @json
      end
    end

    def upload_name(file_path)
      name = File.basename(file_path).force_encoding(Encoding::UTF_8)
      return name if name.valid_encoding?
      raise(Error.new("file name is not valid UTF-8: #{file_path}"))
    end

    def upload_file(client, path, file_path, name, gallery)
      progress = UploadProgress.new(@stderr, name)
      body = client.post_file(path, file_path, progress)
      id = body["id"]
      unless id.is_a?(Integer)
        raise(Error.new("unexpected response from #{client.origin}"))
      end
      id
    rescue Interrupted => error
      progress.interrupt
      raise(Error.new("#{error.message}; the server may have saved " \
        "#{name}. Check gallery #{gallery} before you upload it again."))
    rescue NotFound
      raise(Error.new("gallery #{gallery} not found (HTTP 404)"))
    rescue Error
      progress.interrupt
      raise
    end

    def issue(args)
      subcommand = args.shift
      case subcommand
      when "comment" then issue_comment(args)
      when "create" then issue_create(args)
      when "link" then issue_link(args)
      when "list" then issue_list(args)
      when "update" then issue_update(args)
      when "view" then issue_view(args)
      when nil then raise(UsageError.new(ISSUE_USAGE))
      else
        raise(UsageError.new(
          "unknown issue command: #{subcommand}\n#{ISSUE_USAGE}"
        ))
      end
    end

    def issue_list(args)
      project = nil
      status = nil
      all = false
      search = nil
      labels = []
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.on("--project KEY") { |value| project = value }
      parser.on("--status LIST") { |value| status = value }
      parser.on("--all") { all = true }
      parser.on("--search TEXT") { |value| search = value }
      parser.on("--label NAME") { |value| labels << value }
      parser.parse!(args)
      reject_extra(args)
      if all && !status.nil?
        raise(UsageError.new("--all and --status cannot be used together"))
      end
      pairs = []
      pairs << ["project", project] unless project.nil?
      pairs << ["status", status] unless status.nil?
      pairs << ["all", "true"] if all
      pairs << ["search", search] unless search.nil?
      labels.each { |name| pairs << ["labels[]", name] }
      path = "/api/issues"
      path = "#{path}?#{URI.encode_www_form(pairs)}" unless pairs.empty?
      client = logged_in_client(Settings.resolve(@env, config_file.read))
      print_lines(IssueList.from_response(client.get(path), client.origin))
    end

    def issue_create(args)
      project = nil
      title = nil
      status = nil
      text = nil
      file = nil
      labels = []
      parent = nil
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.on("--project KEY") { |value| project = value }
      parser.on("--title TITLE") { |value| title = value }
      parser.on("--status KEY") { |value| status = value }
      parser.on("--description TEXT") { |value| text = value }
      parser.on("--description-file PATH") { |value| file = value }
      parser.on("--label NAME") { |value| labels << value }
      parser.on("--parent IDENTIFIER") { |value| parent = value }
      parser.parse!(args)
      reject_extra(args)
      if !text.nil? && !file.nil?
        raise(UsageError.new(
          "--description and --description-file cannot be used together"
        ))
      end
      if project.to_s.empty? || title.to_s.empty?
        raise(UsageError.new(ISSUE_CREATE_USAGE))
      end
      client = logged_in_client(Settings.resolve(@env, config_file.read))
      payload = {"project" => project, "title" => title}
      payload["status"] = status unless status.nil?
      text = read_description(file) unless file.nil?
      payload["description"] = text unless text.nil?
      payload["labels"] = labels unless labels.empty?
      payload["parent"] = parent unless parent.nil?
      view = IssueView.from_response(
        client.post("/api/issues", utf8_payload(payload)), client.origin
      )
      print_summary(view)
    end

    def issue_update(args)
      title = nil
      status = nil
      pr_url = nil
      text = nil
      file = nil
      add = []
      remove = []
      parent = nil
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.on("--title TITLE") { |value| title = value }
      parser.on("--status KEY") { |value| status = value }
      parser.on("--pr-url URL") { |value| pr_url = value }
      parser.on("--description TEXT") { |value| text = value }
      parser.on("--description-file PATH") { |value| file = value }
      parser.on("--add-label NAME") { |value| add << value }
      parser.on("--remove-label NAME") { |value| remove << value }
      parser.on("--parent IDENTIFIER") { |value| parent = value }
      parser.parse!(args)
      identifier = args.shift.to_s
      raise(UsageError.new(ISSUE_UPDATE_USAGE)) if identifier.empty?
      reject_extra(args)
      if !text.nil? && !file.nil?
        raise(UsageError.new(
          "--description and --description-file cannot be used together"
        ))
      end
      change = LabelChange.new(utf8_names(add), utf8_names(remove))
      both = change.conflict
      unless both.nil?
        raise(UsageError.new(
          "--add-label and --remove-label both name #{both}"
        ))
      end
      fields = [title, status, pr_url, text, file, parent]
      if fields.all? { |value| value.nil? } && change.empty?
        raise(UsageError.new("nothing to update\n#{ISSUE_UPDATE_USAGE}"))
      end
      client = logged_in_client(Settings.resolve(@env, config_file.read))
      payload = {}
      payload["title"] = title unless title.nil?
      payload["status"] = status unless status.nil?
      payload["pr_url"] = pr_url unless pr_url.nil?
      text = read_description(file) unless file.nil?
      payload["description"] = text unless text.nil?
      payload["parent"] = parent unless parent.nil?
      path = "/api/issues/#{URI.encode_uri_component(identifier)}"
      unless change.empty?
        current = IssueView.from_show_response(client.get(path), client.origin)
        payload["labels"] = change.apply(current.labels)
      end
      view = IssueView.from_response(
        client.patch(path, utf8_payload(payload)), client.origin
      )
      print_summary(view)
    end

    def print_summary(view)
      if @json
        @stdout.puts(view.to_json)
      else
        view.summary_lines.each { |line| @stdout.puts(line) } # mutineer:disable-line collection_method -- dispatch discards the return value
      end
    end

    def issue_comment(args)
      subcommand = args.shift
      case subcommand
      when "add" then issue_comment_add(args)
      when "delete" then issue_comment_delete(args)
      when "edit" then issue_comment_edit(args)
      when "list" then issue_comment_list(args)
      when nil then raise(UsageError.new(ISSUE_COMMENT_USAGE))
      else
        raise(UsageError.new(
          "unknown issue comment command: #{subcommand}\n" \
          "#{ISSUE_COMMENT_USAGE}"
        ))
      end
    end

    def issue_comment_add(args)
      file = nil
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.on("--body-file PATH") { |value| file = value }
      parser.parse!(args)
      identifier = args.shift.to_s
      if identifier.empty? || file.nil?
        raise(UsageError.new(ISSUE_COMMENT_ADD_USAGE))
      end
      reject_extra(args)
      client = logged_in_client(Settings.resolve(@env, config_file.read))
      payload = utf8_payload({"body" => read_description(file)})
      body = client.post(comments_path(identifier), {"comment" => payload})
      entry = CommentList.copy_entry(body["comment"], client.origin)
      @stdout.puts(JSON.generate({"comment" => entry})) if @json
    end

    def issue_comment_delete(args)
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.parse!(args)
      identifier = args.shift.to_s
      comment_id = args.shift.to_s
      if identifier.empty? || comment_id.empty?
        raise(UsageError.new(ISSUE_COMMENT_DELETE_USAGE))
      end
      reject_extra(args)
      client = logged_in_client(Settings.resolve(@env, config_file.read))
      path = "#{comments_path(identifier)}/" \
        "#{URI.encode_uri_component(comment_id)}"
      body = client.delete(path)
      entry = CommentList.copy_entry(body["comment"], client.origin)
      @stdout.puts(JSON.generate({"comment" => entry})) if @json
    end

    def issue_comment_edit(args)
      file = nil
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.on("--body-file PATH") { |value| file = value }
      parser.parse!(args)
      identifier = args.shift.to_s
      comment_id = args.shift.to_s
      if identifier.empty? || comment_id.empty? || file.nil?
        raise(UsageError.new(ISSUE_COMMENT_EDIT_USAGE))
      end
      reject_extra(args)
      client = logged_in_client(Settings.resolve(@env, config_file.read))
      payload = utf8_payload({"body" => read_description(file)})
      path = "#{comments_path(identifier)}/" \
        "#{URI.encode_uri_component(comment_id)}"
      body = client.patch(path, {"comment" => payload})
      entry = CommentList.copy_entry(body["comment"], client.origin)
      @stdout.puts(JSON.generate({"comment" => entry})) if @json
    end

    def issue_comment_list(args)
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.parse!(args)
      identifier = args.shift.to_s
      raise(UsageError.new(ISSUE_COMMENT_LIST_USAGE)) if identifier.empty?
      reject_extra(args)
      client = logged_in_client(Settings.resolve(@env, config_file.read))
      body = client.get(comments_path(identifier))
      print_lines(CommentList.from_response(body, client.origin))
    end

    def comments_path(identifier)
      "/api/issues/#{URI.encode_uri_component(identifier)}/comments"
    end

    def issue_link(args)
      subcommand = args.shift
      case subcommand
      when "add" then issue_link_add(args)
      when nil then raise(UsageError.new(ISSUE_LINK_USAGE))
      else
        raise(UsageError.new(
          "unknown issue link command: #{subcommand}\n#{ISSUE_LINK_USAGE}"
        ))
      end
    end

    def issue_link_add(args)
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.parse!(args)
      identifier = args.shift.to_s
      type = args.shift.to_s
      other = args.shift.to_s
      if identifier.empty? || other.empty? || !LINK_PHRASES.key?(type)
        raise(UsageError.new(ISSUE_LINK_ADD_USAGE))
      end
      reject_extra(args)
      client = logged_in_client(Settings.resolve(@env, config_file.read))
      path = "/api/issues/#{URI.encode_uri_component(identifier)}/links"
      body = client.post(
        path, utf8_payload({"type" => type, "issue" => other})
      )
      links = IssueLinks.from_entries([body["link"]], client.origin)
      if @json
        @stdout.puts(JSON.generate({"link" => links.entries.first})) # mutineer:disable-line collection_method -- links holds one entry, so first and last agree
      else
        @stdout.puts("#{identifier} #{LINK_PHRASES[type]} #{other}")
      end
    end

    def label(args)
      subcommand = args.shift
      case subcommand
      when "create" then label_create(args)
      when "list" then label_list(args)
      when nil then raise(UsageError.new(LABEL_USAGE))
      else
        raise(UsageError.new(
          "unknown label command: #{subcommand}\n#{LABEL_USAGE}"
        ))
      end
    end

    def label_list(args)
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.parse!(args)
      reject_extra(args)
      client = logged_in_client(Settings.resolve(@env, config_file.read))
      body = client.get("/api/issues/labels")
      print_lines(LabelList.from_response(body, client.origin))
    end

    def label_create(args)
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.parse!(args)
      name = args.shift.to_s
      raise(UsageError.new(LABEL_CREATE_USAGE)) if name.empty?
      reject_extra(args)
      client = logged_in_client(Settings.resolve(@env, config_file.read))
      body = client.post(
        "/api/issues/labels", utf8_payload({"name" => name})
      )
      created = LabelList.created_name(body, client.origin)
      if @json
        @stdout.puts(JSON.generate({"label" => {"name" => created}}))
      else
        @stdout.puts(created)
      end
    end

    def utf8_payload(payload)
      out = {}
      payload.each do |key, value|
        out[key] = if value.is_a?(Array)
          value.map { |item| utf8_text(key, item) }
        else
          utf8_text(key, value)
        end
      end
      out
    end

    def utf8_names(names)
      utf8_payload({"labels" => names})["labels"]
    end

    def utf8_text(key, value)
      text = value.dup.force_encoding(Encoding::UTF_8)
      raise(Error.new("#{key} is not valid UTF-8")) unless text.valid_encoding?
      text
    end

    def read_description(path)
      return @stdin.read.to_s if path == "-"
      File.read(path)
    rescue SystemCallError => error
      raise(Error.new("cannot read #{path} (#{error.class.name})"))
    end

    def issue_view(args)
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.parse!(args)
      identifier = args.shift.to_s
      raise(UsageError.new(ISSUE_VIEW_USAGE)) if identifier.empty?
      reject_extra(args)
      client = logged_in_client(Settings.resolve(@env, config_file.read))
      path = "/api/issues/#{URI.encode_uri_component(identifier)}"
      view = IssueView.from_show_response(client.get(path), client.origin)
      print_lines(view)
    end

    def project(args)
      subcommand = args.shift
      case subcommand
      when "list" then project_list(args)
      when nil then raise(UsageError.new(PROJECT_USAGE))
      else raise(UsageError.new("unknown project command: #{subcommand}"))
      end
    end

    def project_list(args)
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.parse!(args)
      reject_extra(args)
      client = logged_in_client(Settings.resolve(@env, config_file.read))
      body = client.get("/api/issues/projects")
      print_lines(ProjectList.from_response(body, client.origin))
    end

    def print_lines(result)
      if @json
        @stdout.puts(result.to_json)
      else
        result.lines.each { |line| @stdout.puts(line) } # mutineer:disable-line collection_method -- dispatch discards the return value
      end
    end

    def logged_in_client(settings)
      token = settings.api_token
      raise(Error.new("not logged in; run hprb login")) if token.nil?
      Client.new(settings.url, token)
    end

    def reject_extra(args)
      return if args.empty?
      raise(UsageError.new("unexpected argument: #{args.first}"))
    end

    def config_file
      ConfigFile.new(ConfigFile.default_path(@env))
    end

    def read_token
      line = if @stdin.tty?
        @stderr.print("API token: ")
        value = @stdin.noecho { |io| io.gets }
        @stderr.puts("")
        value
      else
        @stdin.gets
      end
      token = line.to_s.strip
      raise(Error.new("no API token given")) if token.empty?
      token
    end

    def report_user(url, user)
      if @json
        @stdout.puts(JSON.generate({"url" => url, "user" => {
          "id" => user["id"], "email" => user["email"]
        }}))
      else
        @stdout.puts("Logged in to #{url} as #{user["email"]}")
      end
    end
  end
end
