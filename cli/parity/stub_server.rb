require "json"
require "openssl"
require "socket"

module Parity
  class StubServer
    USERS = {"good-token" => {"id" => 7, "email" => "user@example.com"}}
    GALLERIES = [
      {"id" => 7, "name" => "a"},
      {"id" => 1234, "name" => "b"},
      {"id" => 56, "name" => "Äpfel ✓"}
    ]
    GALLERY_REPLIES = {
      "good-token" => JSON.generate({"galleries" => GALLERIES}),
      "empty-list-token" => "{\"galleries\":[]}",
      "bad-shape-token" => "{\"items\":[]}",
      "extra-keys-token" => JSON.generate({
        "galleries" => [{"id" => 1, "name" => "a", "hidden" => false}],
        "page" => 1
      })
    }
    ISSUE = {
      "identifier" => "INFRA-1", "title" => "Fix Äpfel ✓",
      "status" => "in_progress", "project_key" => "INFRA",
      "pr_url" => "https://github.com/o/r/pull/1",
      "description" => "One\nTwo\n\n- Three",
      "parent" => "INFRA-9", "labels" => ["A", "B, C"],
      "url" => "https://app.example.test/issues/INFRA-1"
    }
    BARE_ISSUE = ISSUE.merge(
      "identifier" => "INFRA-2", "title" => "Bare", "status" => "backlog",
      "pr_url" => nil, "description" => "", "parent" => nil, "labels" => [],
      "url" => "http://localhost:3000/issues/INFRA-2"
    )
    SPACED_ISSUE = ISSUE.merge(
      "identifier" => "In-fra x-3", "project_key" => "In-fra x",
      "url" => "https://app.example.test/issues/In-fra%20x-3"
    )
    SLASHED_ISSUE = ISSUE.merge(
      "identifier" => "a/b-1", "project_key" => "a/b",
      "url" => "https://app.example.test/issues/a%2Fb-1"
    )
    CREATED_URL = "http://127.0.0.1:1/issues/42"
    ABSENT = Object.new
    BAD_URLS = {
      "missing" => ABSENT, "null" => nil, "empty" => "",
      "spaced-host" => "https://exa mple.com/issues/1",
      "not-a-url" => "not a url", "absolute-path" => "/issues/12",
      "relative-path" => "issues/12",
      "scheme-relative" => "//example.com/issues/1",
      "http-no-host" => "http://", "https-no-host" => "https:///issues/1",
      "opaque-http" => "http:issues/1", "ftp" => "ftp://example.com/issues/1",
      "mailto" => "mailto:a@example.com", "integer" => 12, "boolean" => true,
      "array" => [], "object" => {}
    }
    BAD_URL_KEY = /\AURL-([a-z-]+)\z/
    def self.with_url(issue, url)
      (url == ABSENT) ? issue.except("url") : issue.merge("url" => url)
    end

    def self.link(type, identifier, status, title)
      {"type" => type, "issue" => {
        "identifier" => identifier, "title" => title, "status" => status
      }}
    end
    LINKS = [
      link("blocks", "INFRA-13", "backlog", "Deploy Äpfel ✓"),
      link("blocked_by", "INFRA-9", "done", "Audit"),
      link("related", "OPS-4", "in_progress", "Vault"),
      link("duplicate_of", "INFRA-20", "backlog", "Same bug"),
      link("duplicated_by", "INFRA-21", "ready", "Copy"),
      link("blocks", "HP-100", "ready", "Second blocks"),
      link("parent", "X-1", "backlog", "Unknown type")
    ]
    def self.sub_issue(identifier, status, title)
      {"identifier" => identifier, "title" => title, "status" => status}
    end
    SUB_ISSUES = [
      sub_issue("INFRA-14", "done", "Say \"hi\" \\ now\nthen go"),
      sub_issue("INFRA-15", "in_progress", "Äpfel ✓"),
      sub_issue("INFRA-100", "cancelled", "Dropped")
    ]
    SHOWN = {"sub_issues" => [], "links" => []}
    ISSUES = {
      "/api/issues/INFRA-1" => ISSUE.merge(
        "sub_issues" => SUB_ISSUES, "links" => LINKS
      ),
      "/api/issues/INFRA-2" => BARE_ISSUE.merge(SHOWN),
      "/api/issues/INFRA-3" => BARE_ISSUE.merge(
        "identifier" => "INFRA-3", "sub_issues" => [],
        "links" => LINKS.first(1),
        "url" => "http://localhost:3000/issues/INFRA-3"
      ),
      "/api/issues/INFRA-4" => ISSUE.merge(
        "identifier" => "INFRA-4", "pr_url" => nil, "sub_issues" => [],
        "links" => LINKS.last(1),
        "url" => "https://app.example.test/issues/INFRA-4"
      ),
      "/api/issues/INFRA-5" => BARE_ISSUE.merge(
        "identifier" => "INFRA-5", "sub_issues" => SUB_ISSUES.first(1),
        "links" => [], "url" => "http://localhost:3000/issues/INFRA-5"
      ),
      "/api/issues/In-fra%20x-3" => SPACED_ISSUE.merge(SHOWN),
      "/api/issues/a%2Fb-1" => SLASHED_ISSUE.merge(SHOWN),
      "/api/issues/BAD-1" => ISSUE,
      "/api/issues/BAD-2" => ISSUE.merge("sub_issues" => [], "links" => {}),
      "/api/issues/BAD-3" => ISSUE.merge("sub_issues" => [], "links" => [1]),
      "/api/issues/BAD-4" => ISSUE.merge("sub_issues" => [], "links" => [
        link("blocks", "A-1", "x", "t").merge("type" => 5)
      ]),
      "/api/issues/BAD-5" => ISSUE.merge("sub_issues" => [], "links" => [
        {"type" => "blocks", "issue" => {
          "identifier" => "A-1", "title" => nil, "status" => "x"
        }}
      ]),
      "/api/issues/BAD-6" => ISSUE.merge("sub_issues" => [], "links" => [
        {"type" => "blocks", "issue" => []}
      ]),
      "/api/issues/BAD-7" => ISSUE.except("parent").merge(SHOWN),
      "/api/issues/BAD-8" => ISSUE.merge(SHOWN).merge("labels" => "A"),
      "/api/issues/BAD-9" => ISSUE.merge(SHOWN).merge("labels" => ["A", 1]),
      "/api/issues/SUB-1" => ISSUE.merge("links" => []),
      "/api/issues/SUB-2" => ISSUE.merge("sub_issues" => nil, "links" => []),
      "/api/issues/SUB-3" => ISSUE.merge("sub_issues" => {}, "links" => []),
      "/api/issues/SUB-4" => ISSUE.merge("sub_issues" => "x", "links" => []),
      "/api/issues/SUB-5" => ISSUE.merge("sub_issues" => [1], "links" => []),
      "/api/issues/SUB-6" => ISSUE.merge("sub_issues" => [[]], "links" => []),
      "/api/issues/SUB-7" => ISSUE.merge(
        "sub_issues" => [SUB_ISSUES.first.except("identifier")], "links" => []
      ),
      "/api/issues/SUB-8" => ISSUE.merge(
        "sub_issues" => [SUB_ISSUES.first.merge("title" => nil)], "links" => []
      ),
      "/api/issues/SUB-9" => ISSUE.merge(
        "sub_issues" => [SUB_ISSUES.first.merge("status" => 5)], "links" => []
      ),
      "/api/issues/SUB-10" => ISSUE.merge(
        "sub_issues" => [SUB_ISSUES.first, 1], "links" => []
      )
    }
    BAD_URLS.each do |kind, url|
      ISSUES["/api/issues/URL-#{kind}-1"] =
        with_url(ISSUE.merge("identifier" => "URL-#{kind}-1"), url)
          .merge(SHOWN)
    end
    LIST_ISSUES = [
      ISSUE.merge(
        "identifier" => "INFRA-12", "title" => "Rotate Äpfel",
        "url" => "https://app.example.test/issues/INFRA-12"
      ),
      BARE_ISSUE.merge(
        "identifier" => "HP-3", "project_key" => "HP",
        "url" => "http://127.0.0.1/issues/HP-3"
      ),
      BARE_ISSUE.merge(
        "identifier" => "Ü-1", "title" => "Closed", "status" => "done",
        "project_key" => "Ü", "url" => "HTTPS://Example.com/issues/%C3%9C-1"
      )
    ]
    ISSUES_PATH = "/api/issues"
    LABELS_PATH = "/api/issues/labels"
    LABELS = [{"name" => "A"}, {"name" => "B, C"}]
    ISSUE_SUBPATH = %r{\A/api/issues/([^/]+)/(comments|links)\z}
    COMMENT_PATH = %r{\A/api/issues/([^/]+)/comments/([^/]+)\z}
    COMMENT_ISSUES = ["INFRA-1", "INFRA-2"]
    COMMENTS = [
      {"id" => 1, "body" => "First\nline two",
       "created_at" => "2026-12-01T10:00:00.000Z",
       "updated_at" => "2026-12-01T11:00:00.000Z", "via" => nil},
      {"id" => 2, "body" => "Äpfel ✓",
       "created_at" => "2026-12-02T10:00:00.000Z",
       "updated_at" => "2026-12-02T10:00:00.000Z", "via" => "agent"}
    ]
    UNKNOWN_LABEL = "Unknown Label: UNKNOWN"
    UNKNOWN_PARENT = "Parent not found"
    STATUS_LIST = "backlog, ready, in_progress, in_review, done, cancelled"
    STATUSES = STATUS_LIST.split(", ")
    PROJECTS = [
      {"key" => "INFRA", "name" => "Infra"},
      {"key" => "Ü", "name" => "Äpfel ✓"},
      {"key" => "HP", "name" => "Homepage"}
    ]
    PROJECTS_PATH = "/api/issues/projects"
    IMAGES_PATH = %r{\A/api/galleries/([^/]+)/images\z}
    IMAGE_FIRST_ID = 42
    IMAGE_GALLERY = "7"
    REFUSING_GALLERY = "13"
    IMAGE_ERRORS = ["File is not an image", "File is too large"]
    RECORDED_HEADERS = [
      "authorization", "accept", "cookie", "content-type", "content-length"
    ]

    attr_reader :port, :requests

    def initialize(tls_context = nil, host: "127.0.0.1")
      @tcp = TCPServer.new(host, 0)
      @port = @tcp.addr[1]
      @requests = []
      @server = if tls_context
        OpenSSL::SSL::SSLServer.new(@tcp, tls_context)
      else
        @tcp
      end
    end

    def start
      @thread = Thread.new { loop { serve_one } }
      self
    end

    def stop
      @thread&.kill
      @tcp.close
    end

    private

    def serve_one
      socket = @server.accept
      handle(socket)
    rescue OpenSSL::SSL::SSLError, Errno::ECONNRESET, IOError
      nil
    ensure
      socket&.close
    end

    def handle(socket)
      request_line = socket.gets.to_s
      headers = {}
      while (line = socket.gets) && line != "\r\n"
        name, value = line.split(":", 2)
        headers[name.downcase] = value.to_s.strip
      end
      verb, path = request_line.split
      token = headers["authorization"].to_s.delete_prefix("Bearer ")
      body = socket.read(headers["content-length"].to_i).to_s
      return reset_without_close_notify(socket) if token == "early-reset-token"
      record(verb, path, headers, body)
      return reset(socket) if token == "reset-token"
      status, type, body = if verb == "POST"
        post_route(token, path, body)
      elsif verb == "PATCH"
        patch_route(token, path, body)
      elsif verb == "DELETE"
        delete_route(token, path)
      else
        route(token, path)
      end
      socket.write(
        "HTTP/1.1 #{status}\r\nContent-Type: #{type}\r\n" \
        "Content-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n" \
        "#{body}"
      )
    end

    def record(verb, path, headers, body)
      @requests << {
        verb:, path:, headers: headers.slice(*RECORDED_HEADERS), body:
      }
    end

    def post_route(token, path, body)
      return route(token, path) unless token == "good-token"
      images = IMAGES_PATH.match(path)
      return images_route(images[1], body) if images
      return label_create(body) if path == LABELS_PATH
      subpath = ISSUE_SUBPATH.match(path)
      return subpath_create(subpath[1], subpath[2], body) if subpath
      return route(token, path) unless path == ISSUES_PATH
      fields = JSON.parse(body)
      if fields["project"] == "NOPE"
        return error_reply("404 Not Found", "Project not found")
      end
      errors = []
      errors << "Title can't be blank" if fields["title"].to_s.strip.empty?
      if fields.key?("status") && !STATUSES.include?(fields["status"])
        errors << "Status is not included in the list"
      end
      errors.concat(family_errors(fields))
      unless errors.empty?
        return ["422 Unprocessable Content", "application/json",
          JSON.generate({"errors" => errors})]
      end
      issue = {
        "identifier" => "#{fields["project"]}-42",
        "title" => fields["title"],
        "status" => fields.fetch("status", "backlog"),
        "project_key" => fields["project"], "pr_url" => nil,
        "description" => fields.fetch("description", ""),
        "parent" => fields["parent"].to_s.empty? ? nil : fields["parent"],
        "labels" => fields.fetch("labels", []),
        "url" => CREATED_URL
      }
      bad = BAD_URL_KEY.match(fields["project"])
      issue = StubServer.with_url(issue, BAD_URLS.fetch(bad[1])) if bad
      ["201 Created", "application/json", JSON.generate({"issue" => issue})]
    end

    def family_errors(fields)
      errors = []
      errors << UNKNOWN_LABEL if fields.fetch("labels", []).include?("UNKNOWN")
      errors << UNKNOWN_PARENT if fields["parent"] == "NOPE-1"
      errors
    end

    def label_create(body)
      name = JSON.parse(body)["name"].to_s.strip
      if LABELS.any? { |label| label["name"].casecmp?(name) }
        return unprocessable("Name has already been taken")
      end
      ["201 Created", "application/json",
        JSON.generate({"label" => {"name" => name}})]
    end

    def subpath_create(identifier, kind, body)
      unless COMMENT_ISSUES.include?(identifier)
        return error_reply("404 Not Found", "Issue not found")
      end
      fields = JSON.parse(body)
      if kind == "comments"
        comment_create(fields["comment"]["body"])
      else
        link_create(identifier, fields)
      end
    end

    def comment_create(text)
      return unprocessable("Body can't be blank") if text.to_s.strip.empty?
      comment = COMMENTS.last.merge("id" => 3, "body" => text)
      ["201 Created", "application/json",
        JSON.generate({"comment" => comment})]
    end

    def comment_update(identifier, id, body)
      unless COMMENT_ISSUES.include?(identifier)
        return error_reply("404 Not Found", "Issue not found")
      end
      comment = (identifier == "INFRA-1") ? COMMENTS.find { |c|
        c["id"].to_s == id
      } : nil
      return error_reply("404 Not Found", "Comment not found") unless comment
      text = JSON.parse(body)["comment"]["body"]
      return unprocessable("Body can't be blank") if text.to_s.strip.empty?
      edited = comment.merge(
        "body" => text, "updated_at" => "2026-12-03T10:00:00.000Z"
      )
      ["200 OK", "application/json", JSON.generate({"comment" => edited})]
    end

    def link_create(identifier, fields)
      if fields["issue"] == identifier
        return unprocessable("Issue cannot link to itself")
      end
      link = self.class.link(
        fields["type"], fields["issue"], "backlog", "Other"
      )
      ["201 Created", "application/json", JSON.generate({"link" => link})]
    end

    def unprocessable(message)
      ["422 Unprocessable Content", "application/json",
        JSON.generate({"errors" => [message]})]
    end

    def images_route(gallery, body)
      case gallery
      when IMAGE_GALLERY then image_created(body)
      when REFUSING_GALLERY
        ["400 Bad Request", "application/json",
          JSON.generate({"errors" => IMAGE_ERRORS})]
      else
        ["404 Not Found", "application/json",
          JSON.generate({"status" => 404, "error" => "Not Found"})]
      end
    end

    def image_created(body)
      return ["400 Bad Request", "text/plain", "bad body"] unless
        multipart_file?(body)
      uploads = @requests.count do |request|
        request[:verb] == "POST" && IMAGES_PATH.match?(request[:path])
      end
      id = IMAGE_FIRST_ID + uploads - 1
      ["201 Created", "application/json", JSON.generate({"id" => id})]
    end

    def multipart_file?(body)
      opening = body.lines.first.to_s.chomp
      opening.start_with?("--") &&
        body.include?("Content-Disposition: form-data; name=\"file\"; ") &&
        body.end_with?("\r\n#{opening}--\r\n")
    end

    def delete_route(token, path)
      issue = ISSUES[path]
      if token == "good-token" && issue
        return json_ok(JSON.generate({
          "issue" => issue.except("sub_issues", "links")
        }))
      end
      comment = COMMENT_PATH.match(path)
      return route(token, path) unless token == "good-token" && comment
      unless COMMENT_ISSUES.include?(comment[1])
        return error_reply("404 Not Found", "Issue not found")
      end
      found = (comment[1] == "INFRA-1") ? COMMENTS.find { |c|
        c["id"].to_s == comment[2]
      } : nil
      return error_reply("404 Not Found", "Comment not found") unless found
      ["200 OK", "application/json", JSON.generate({"comment" => found})]
    end

    def patch_route(token, path, body)
      comment = COMMENT_PATH.match(path)
      if token == "good-token" && comment
        return comment_update(comment[1], comment[2], body)
      end
      issue = ISSUES[path]
      return route(token, path) unless token == "good-token" && issue
      fields = JSON.parse(body)
      errors = []
      if fields.key?("title") && fields["title"].strip.empty?
        errors << "Title can't be blank"
      end
      if fields.key?("status") && !STATUSES.include?(fields["status"])
        errors << "Status is not included in the list"
      end
      errors.concat(family_errors(fields))
      unless errors.empty?
        return ["422 Unprocessable Content", "application/json",
          JSON.generate({"errors" => errors})]
      end
      updated = issue.except("sub_issues", "links").merge(
        fields.slice(
          "title", "status", "pr_url", "description", "parent", "labels"
        )
      )
      updated["pr_url"] = nil if updated["pr_url"] == ""
      updated["parent"] = nil if updated["parent"] == ""
      ["200 OK", "application/json", JSON.generate({"issue" => updated})]
    end

    def reset(socket)
      linger = [1, 0].pack("ii")
      socket.setsockopt(Socket::SOL_SOCKET, Socket::SO_LINGER, linger)
      socket.close
    end

    def reset_without_close_notify(socket)
      io = socket.to_io
      io.setsockopt(Socket::SOL_SOCKET, Socket::SO_LINGER, [1, 0].pack("ii"))
      io.close
    end

    def list_reply(token, path)
      case token
      when "good-token" then good_list_reply(path)
      when "empty-list-token" then json_ok("{\"issues\":[]}")
      when "bad-shape-token" then json_ok("{\"items\":[]}")
      when "no-pr-url-token"
        json_ok(JSON.generate({"issues" => [ISSUE.except("pr_url")]}))
      when "extra-keys-token"
        json_ok(JSON.generate({
          "issues" => [ISSUE.merge("id" => 9, "labels" => [])], "page" => 1
        }))
      end
    end

    def good_list_reply(path)
      query = path.split("?", 2)[1].to_s
      if query.include?("project=NOPE")
        return error_reply("404 Not Found", "Project not found")
      end
      if query.include?("status=bogus")
        return error_reply(
          "422 Unprocessable Entity",
          "Unknown status \"bogus\"; use one of #{STATUS_LIST}"
        )
      end
      if query.include?("labels%5B%5D=nope")
        return error_reply("422 Unprocessable Entity", "Unknown Label: nope")
      end
      bad = /project=URL-([a-z-]+)/.match(query)
      if bad
        broken = StubServer.with_url(LIST_ISSUES.last, BAD_URLS.fetch(bad[1]))
        return json_ok(JSON.generate({
          "issues" => [LIST_ISSUES.first, broken]
        }))
      end
      json_ok(JSON.generate({"issues" => LIST_ISSUES}))
    end

    def error_reply(status, message)
      [status, "application/json", JSON.generate({"error" => message})]
    end

    def issue_reply(token, path)
      return list_reply(token, path) if list_path?(path)
      return nil unless path.start_with?("/api/issues/")
      projects = path == PROJECTS_PATH
      case token
      when "good-token" then good_issue_reply(path, projects)
      when "empty-list-token" then empty_reply(path)
      when "bad-shape-token" then json_ok("{\"items\":[]}")
      when "extra-keys-token" then extra_keys_reply(projects)
      end
    end

    def empty_reply(path)
      return json_ok("{\"projects\":[]}") if path == PROJECTS_PATH
      return json_ok("{\"labels\":[]}") if path == LABELS_PATH
      nil
    end

    def list_path?(path)
      path == ISSUES_PATH || path.start_with?("#{ISSUES_PATH}?")
    end

    def good_issue_reply(path, projects)
      return json_ok(JSON.generate({"projects" => PROJECTS})) if projects
      return json_ok(JSON.generate({"labels" => LABELS})) if path == LABELS_PATH
      subpath = ISSUE_SUBPATH.match(path)
      return comments_reply(subpath[1]) if subpath && subpath[2] == "comments"
      issue = ISSUES[path]
      return json_ok(JSON.generate({"issue" => issue})) if issue
      ["404 Not Found", "application/json",
        JSON.generate({"error" => "Issue not found"})]
    end

    def comments_reply(identifier)
      return error_reply("404 Not Found", "Issue not found") unless
        COMMENT_ISSUES.include?(identifier)
      comments = (identifier == "INFRA-1") ? COMMENTS : []
      json_ok(JSON.generate({"comments" => comments}))
    end

    def extra_keys_reply(projects)
      if projects
        json_ok(JSON.generate({
          "projects" => [{"key" => "A", "name" => "a", "id" => 9}],
          "page" => 1
        }))
      else
        json_ok(JSON.generate({
          "issue" => ISSUE.merge(
            "id" => 9, "labels" => [],
            "sub_issues" => [extra_sub_issue], "links" => [extra_link]
          ), "page" => 1
        }))
      end
    end

    def extra_sub_issue
      SUB_ISSUES.first.merge("id" => 5, "number" => 14)
    end

    def extra_link
      entry = LINKS.first
      entry.merge(
        "id" => 3, "issue" => entry["issue"].merge("id" => 4)
      )
    end

    def json_ok(body)
      ["200 OK", "application/json", body]
    end

    def route(token, path)
      reply = issue_reply(token, path)
      return reply if reply
      if path == "/api/galleries" && GALLERY_REPLIES.key?(token)
        return ["200 OK", "application/json", GALLERY_REPLIES[token]]
      end
      case token
      when "boom-token" then ["500 Internal Server Error", "text/html", "<h1>"]
      when "html-token" then ["200 OK", "text/html", "<html></html>"]
      when "array-token" then ["200 OK", "application/json", "[1]"]
      when "number-token"
        ["422 Unprocessable Entity", "application/json", "{\"error\":5}"]
      when "redirect-token" then ["302 Found", "text/plain", "moved"]
      when "multiple-token"
        ["300 Multiple Choices", "application/json", "{}"]
      when "failed-array-token"
        ["422 Unprocessable Entity", "application/json", "[1]"]
      when "empty-token" then ["204 No Content", "text/plain", ""]
      else
        user = USERS[token]
        return ["200 OK", "application/json", JSON.generate(user)] if user
        error = JSON.generate({"error" => "Token is missing or invalid"})
        ["401 Unauthorized", "application/json", error]
      end
    end
  end
end
