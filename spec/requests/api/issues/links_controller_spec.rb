require "rails_helper"

RSpec.describe Api::Issues::LinksController do
  def entry(issue, type)
    {
      "type" => type,
      "issue" => {
        "identifier" => issue.identifier,
        "title" => issue.title,
        "status" => issue.status
      }
    }
  end

  describe "show" do
    it "lists a Duplicate link from each side" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      create(:issues_link, :duplicate, source_issue: a, target_issue: b)
      headers = api_headers_for(user)

      get("/api/issues/#{a.identifier}/links", headers:)
      from_duplicate = json_response
      get("/api/issues/#{b.identifier}/links", headers:)
      from_original = json_response

      expect(from_duplicate).to eql({"links" => [entry(b, "duplicate_of")]})
      expect(from_original).to eql({"links" => [entry(a, "duplicated_by")]})
    end

    it "lists the links from the side of the url issue" do
      user = create(:user)
      a, b, c, d = create_list(:issue, 4, user:, status: :in_progress)
      create(:issues_link, source_issue: a, target_issue: b)
      create(:issues_link, source_issue: c, target_issue: a)
      create(:issues_link, :related, source_issue: d, target_issue: a)
      create(:issues_link, source_issue: b, target_issue: c)

      get("/api/issues/#{a.identifier}/links", headers: api_headers_for(user))

      expect(response).to have_http_status(:ok)
      expect(json_response).to eql({"links" => [
        entry(b, "blocks"),
        entry(c, "blocked_by"),
        entry(d, "related")
      ]})
      expect(json_response["links"].first["issue"]["status"]).to eql(
        "in_progress"
      )
    end

    it "gives an empty list for an issue without links" do
      user = create(:user)
      a, b, c = create_list(:issue, 3, user:)
      create(:issues_link, source_issue: b, target_issue: c)

      get("/api/issues/#{a.identifier}/links", headers: api_headers_for(user))

      expect(response).to have_http_status(:ok)
      expect(json_response).to eql({"links" => []})
    end

    it "matches the url identifier in any letter case" do
      user = create(:user)
      project = create(:issues_project, user:, key: "InFra")
      a, b = create_pair(:issue, user:, project:)
      create(:issues_link, source_issue: a, target_issue: b)

      statuses = %w[INFRA-1 infra-1].map do |identifier|
        get("/api/issues/#{identifier}/links", headers: api_headers_for(user))
        [response.status, json_response["links"].size]
      end

      expect(statuses).to eql([[200, 1], [200, 1]])
    end
  end

  describe "create" do
    it "stores a blocks link with the url issue as source" do
      user = create(:user)
      project = create(
        :issues_project, :web, :with_issues, user:, issues_count: 2
      )
      a, b = project.issues.order(:number)

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "blocks", issue: b.identifier},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:created)
      expect(json_response).to eql({"link" => entry(b, "blocks")})
      link = Issues::Link.sole
      expect([link.source_issue, link.target_issue]).to eq([a, b])
      expect(link.link_type).to eq("blocks")
    end

    it "stores a blocked_by link with the url issue as target" do
      user = create(:user)
      project = create(
        :issues_project, :web, :with_issues, user:, issues_count: 2
      )
      a, b = project.issues.order(:number)

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "blocked_by", issue: b.identifier},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:created)
      expect(json_response).to eql({"link" => entry(b, "blocked_by")})
      link = Issues::Link.sole
      expect([link.source_issue, link.target_issue]).to eq([b, a])
      expect(link.link_type).to eq("blocks")
    end

    it "stores a related link with the url issue as source" do
      user = create(:user)
      project = create(
        :issues_project, :web, :with_issues, user:, issues_count: 2
      )
      a, b = project.issues.order(:number)

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "related", issue: b.identifier},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:created)
      expect(json_response).to eql({"link" => entry(b, "related")})
      link = Issues::Link.sole
      expect([link.source_issue, link.target_issue]).to eq([a, b])
      expect(link.link_type).to eq("related")
    end

    it "stores duplicate_of with the url issue as the duplicate" do
      user = create(:user)
      a, b = create_pair(:issue, user:, status: "ready")

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "duplicate_of", issue: b.identifier},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:created)
      expect(json_response).to eql({"link" => entry(b, "duplicate_of")})
      expect(Issues::Link.sole).to have_attributes(
        source_issue: a, target_issue: b, link_type: "duplicate"
      )
      expect([a, b].map { it.reload.status }).to eq(%w[cancelled ready])
    end

    it "puts a duplicate that the link cancels first in its Project" do
      user = create(:user)
      project = create(:issues_project, user:)
      a, b = create_pair(:issue, user:, project:)

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "duplicate_of", issue: b.identifier},
        headers: api_headers_for(user)
      )

      expect(project.issues.order(:position).first).to eq(a)
      expect(a.reload.status).to eq("cancelled")
    end

    it "stores duplicated_by with the url issue as the original" do
      user = create(:user)
      a, b = create_pair(:issue, user:, status: "ready")

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "duplicated_by", issue: b.identifier},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:created)
      expect(json_response).to eql(
        {"link" => entry(b.reload, "duplicated_by")}
      )
      expect(Issues::Link.sole).to have_attributes(
        source_issue: b, target_issue: a, link_type: "duplicate"
      )
      expect([a, b].map { it.reload.status }).to eq(%w[ready cancelled])
    end

    it "keeps a done duplicate Done" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      a.update!(status: "done")
      path = "/api/issues/#{a.identifier}/links"

      post(
        path,
        params: {type: "duplicate_of", issue: b.identifier},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:created)
      expect(a.reload.status).to eq("done")
      expect(Issues::Link.count).to eq(1)
    end

    it "refuses the reverse pair of a Duplicate link" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      create(:issues_link, :duplicate, source_issue: a, target_issue: b)
      path = "/api/issues/#{a.identifier}/links"

      post(
        path,
        params: {type: "duplicated_by", issue: b.identifier},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql(
        {"errors" => ["Issue already has a link of this type"]}
      )
      expect(Issues::Link.count).to eq(1)
    end

    it "accepts identifiers in any letter case" do
      user = create(:user)
      project = create(:issues_project, user:, key: "InFra")
      a, b = create_pair(:issue, user:, project:)
      params = {type: "blocks", issue: "infra-2"}

      post("/api/issues/INFRA-1/links", params:, headers: api_headers_for(user))

      expect(response).to have_http_status(:created)
      expect(json_response["link"]["issue"]["identifier"]).to eql(
        b.identifier
      )
      expect(Issues::Link.sole.source_issue).to eq(a)
    end

    it "refuses an unknown or missing type" do
      user = create(:user)
      project = create(
        :issues_project, :web, :with_issues, user:, issues_count: 2
      )
      a, b = project.issues.order(:number)
      headers = api_headers_for(user)
      message = "Type must be blocks, blocked_by, related, duplicate_of or " \
        "duplicated_by"

      results = [{type: "bogus"}, {}].map do |extra|
        params = extra.merge(issue: b.identifier)
        post("/api/issues/#{a.identifier}/links", params:, headers:)
        [response.status, json_response]
      end

      expect(results).to eql([[422, {"errors" => [message]}]] * 2)
      expect(Issues::Link.count).to eq(0)
    end

    it "refuses an unknown, foreign or missing other issue" do
      user = create(:user)
      project = create(
        :issues_project, :web, :with_issues, user:, issues_count: 1
      )
      a, _ = project.issues.order(:number)
      foreign = create(:issue)
      headers = api_headers_for(user)
      bodies = [
        {type: "blocks", issue: "WEB-99"},
        {type: "blocks", issue: foreign.identifier},
        {type: "blocks"}
      ]

      results = bodies.map do |params|
        post("/api/issues/#{a.identifier}/links", params:, headers:)
        [response.status, json_response]
      end

      expect(results).to eql([[422, {"errors" => ["Issue not found"]}]] * 3)
      expect(Issues::Link.count).to eq(0)
    end

    it "refuses a link from an issue to itself" do
      user = create(:user)
      project = create(
        :issues_project, :web, :with_issues, user:, issues_count: 1
      )
      a, = project.issues.order(:number)
      params = {type: "blocks", issue: a.identifier.downcase}

      post("/api/issues/#{a.identifier}/links", params:,
        headers: api_headers_for(user))

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql(
        {"errors" => ["Issue cannot link to itself"]}
      )
      expect(Issues::Link.count).to eq(0)
    end

    it "refuses a duplicate link" do
      user = create(:user)
      project = create(
        :issues_project, :web, :with_issues, user:, issues_count: 2
      )
      a, b = project.issues.order(:number)
      create(:issues_link, source_issue: a, target_issue: b)
      params = {type: "blocks", issue: b.identifier}

      post("/api/issues/#{a.identifier}/links", params:,
        headers: api_headers_for(user))

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql(
        {"errors" => ["Issue already has a link of this type"]}
      )
      expect(Issues::Link.count).to eq(1)
    end

    it "accepts Related beside Blocks for the same pair" do
      user = create(:user)
      project = create(
        :issues_project, :web, :with_issues, user:, issues_count: 2
      )
      a, b = project.issues.order(:number)
      create(:issues_link, source_issue: a, target_issue: b)
      params = {type: "related", issue: b.identifier}

      post("/api/issues/#{a.identifier}/links", params:,
        headers: api_headers_for(user))

      expect(response).to have_http_status(:created)
      expect(Issues::Link.count).to eq(2)
    end

    it "answers 404 for a url issue that is not mine" do
      user = create(:user)
      project = create(
        :issues_project, :web, :with_issues, user:, issues_count: 1
      )
      mine = project.issues.sole
      theirs = create(:issue)
      params = {type: "blocks", issue: mine.identifier}

      post("/api/issues/#{theirs.identifier}/links", params:,
        headers: api_headers_for(user))

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Issue not found"})
      expect(Issues::Link.count).to eq(0)
    end
  end

  describe "destroy" do
    it "removes the link from either side and answers 204" do
      user = create(:user)
      project = create(
        :issues_project, :web, :with_issues, user:, issues_count: 3
      )
      a, b, c = project.issues.order(:number)
      create(:issues_link, source_issue: a, target_issue: b)
      create(:issues_link, :related, source_issue: a, target_issue: b)
      bystander = create(:issues_link, source_issue: a, target_issue: c)
      headers = api_headers_for(user)

      delete(
        "/api/issues/#{a.identifier}/links",
        params: {type: "blocks", issue: b.identifier}, headers:
      )
      first = [response.status, response.body]
      delete(
        "/api/issues/#{b.identifier}/links",
        params: {type: "related", issue: a.identifier}, headers:
      )
      second = [response.status, response.body]

      expect(first).to eql([204, ""])
      expect(second).to eql([204, ""])
      expect(Issues::Link.all).to contain_exactly(bystander)
    end

    it "removes a Duplicate link by the spelling of each side" do
      user = create(:user)
      a, b, c = create_list(:issue, 3, user:, status: "in_progress")
      create(:issues_link, :duplicate, source_issue: a, target_issue: b)
      create(:issues_link, :duplicate, source_issue: c, target_issue: a)
      headers = api_headers_for(user)

      delete(
        "/api/issues/#{b.identifier}/links",
        params: {type: "duplicate_of", issue: a.identifier}, headers:
      )
      wrong_side = response.status
      delete(
        "/api/issues/#{b.identifier}/links",
        params: {type: "duplicated_by", issue: a.identifier}, headers:
      )
      first = response.status
      delete(
        "/api/issues/#{a.identifier}/links",
        params: {type: "duplicate_of", issue: c.identifier}, headers:
      )

      expect([wrong_side, first, response.status]).to eq([404, 204, 404])
      expect(Issues::Link.sole).to have_attributes(source_issue: c)
      expect([a, b, c].map { it.reload.status }).to all(eq("in_progress"))
    end

    it "removes a blocked_by link from the blocked side" do
      user = create(:user)
      project = create(
        :issues_project, :web, :with_issues, user:, issues_count: 2
      )
      a, b = project.issues.order(:number)
      create(:issues_link, source_issue: a, target_issue: b)

      delete(
        "/api/issues/#{b.identifier}/links",
        params: {type: "blocked_by", issue: a.identifier},
        headers: api_headers_for(user).merge("Accept" => "text/html")
      )

      expect(response).to have_http_status(:no_content)
      expect(Issues::Link.count).to eq(0)
    end

    it "answers 404 when the type and issues match no link" do
      user = create(:user)
      project = create(
        :issues_project, :web, :with_issues, user:, issues_count: 3
      )
      a, b, c = project.issues.order(:number)
      create(:issues_link, source_issue: a, target_issue: b)
      headers = api_headers_for(user)
      requests = [
        [b, "blocks", a], [a, "related", b], [a, "blocks", c]
      ]

      results = requests.map do |issue, type, other|
        delete(
          "/api/issues/#{issue.identifier}/links",
          params: {type:, issue: other.identifier}, headers:
        )
        [response.status, json_response]
      end

      expect(results).to eql([[404, {"error" => "Link not found"}]] * 3)
      expect(Issues::Link.count).to eq(1)
    end

    it "answers 422 for a bad type or a bad identifier" do
      user = create(:user)
      project = create(
        :issues_project, :web, :with_issues, user:, issues_count: 2
      )
      a, b = project.issues.order(:number)
      foreign = create(:issue)
      create(:issues_link, source_issue: a, target_issue: b)
      headers = api_headers_for(user)
      type_message = "Type must be blocks, blocked_by, related, " \
        "duplicate_of or duplicated_by"
      cases = [
        [{type: "bogus", issue: b.identifier}, type_message],
        [{issue: b.identifier}, type_message],
        [{type: "blocks", issue: "WEB-99"}, "Issue not found"],
        [{type: "blocks", issue: foreign.identifier}, "Issue not found"],
        [{type: "blocks"}, "Issue not found"]
      ]

      results = cases.map do |params, _|
        delete("/api/issues/#{a.identifier}/links", params:, headers:)
        [response.status, json_response]
      end

      expect(results).to eql(
        cases.map { |_, message| [422, {"errors" => [message]}] }
      )
      expect(Issues::Link.count).to eq(1)
    end

    it "answers 404 for a url issue that is not mine" do
      user = create(:user)
      project = create(
        :issues_project, :web, :with_issues, user:, issues_count: 1
      )
      mine = project.issues.sole
      theirs = create(:issue)
      link = create(:issues_link, source_issue: mine)

      delete(
        "/api/issues/#{theirs.identifier}/links",
        params: {type: "blocks", issue: mine.identifier},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Issue not found"})
      expect(Issues::Link.all).to contain_exactly(link)
    end
  end

  describe "live updates" do
    def kinds(user) = live_updates(user).map { it["action"] }

    def token_name = "CLI"

    it "updates the open Boards when a Blocks link is added" do
      user = create(:user)
      project = create(:issues_project, user:)
      a, b = create_pair(:issue, user:, project:)
      downstream = create(:issue, user:, project:)
      create(:issues_link, source_issue: b, target_issue: downstream)

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "blocks", issue: b.identifier},
        headers: api_headers_for(user, name: token_name)
      )

      expect(response).to have_http_status(:created)
      expect(kinds(user)).to eq(
        %w[place_card place_card update_card append append replace replace]
      )
      expect(link_rows_updates(user, a).sole.card)
        .to have_css("li", text: b.identifier)
      expect(link_rows_updates(user, b).sole.card)
        .to have_css("li", text: a.identifier)
      appends = timeline_appends(user)
      expect(appends.map { it["target"] }).to eq(
        [
          Issues::TimelineComponent.list_id(a),
          Issues::TimelineComponent.list_id(b)
        ]
      )
      expect(appends.map { it.card.find("li").text.squish }).to match(
        [
          /\AAdded a Blocks link to #{b.identifier} .* via #{token_name}\z/,
          /\AAdded a Blocked by link to #{a.identifier} .* via #{token_name}\z/
        ]
      )
    end

    it "updates the link rows of Issues in different Projects" do
      user = create(:user)
      a = create(:issue, user:, project: create(:issues_project, user:))
      b = create(:issue, user:, project: create(:issues_project, user:))

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "related", issue: b.identifier},
        headers: api_headers_for(user, name: token_name)
      )

      expect(response).to have_http_status(:created)
      expect(link_rows_updates(user, a).sole.card)
        .to have_css("li", text: b.identifier)
      expect(link_rows_updates(user, b).sole.card)
        .to have_css("li", text: a.identifier)
    end

    it "updates the open Boards when a link is removed" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      create(:issues_link, source_issue: a, target_issue: b)

      delete(
        "/api/issues/#{a.identifier}/links",
        params: {type: "blocks", issue: b.identifier},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:no_content)
      expect(kinds(user))
        .to eq(%w[place_card place_card append append replace replace])
      expect(link_rows_updates(user, a).sole.card).to have_no_css("li")
      expect(link_rows_updates(user, b).sole.card).to have_no_css("li")
      expect(timeline_appends(user).map { it["target"] }).to eq(
        [
          Issues::TimelineComponent.list_id(a),
          Issues::TimelineComponent.list_id(b)
        ]
      )
    end

    it "sends nothing when the link to remove does not exist" do
      user = create(:user)
      a, b = create_pair(:issue, user:)

      delete(
        "/api/issues/#{a.identifier}/links",
        params: {type: "blocks", issue: b.identifier},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:not_found)
      expect(live_updates(user)).to be_empty
    end

    it "sends nothing when an add is refused" do
      user = create(:user)
      a = create(:issue, user:)

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "blocks", issue: a.identifier},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(live_updates(user)).to be_empty
    end

    it "moves a duplicate Card to Cancelled on the open Boards" do
      user = create(:user)
      a, b = create_pair(:issue, user:, status: "ready")

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "duplicate_of", issue: b.identifier},
        headers: api_headers_for(user)
      )

      cancelled = live_updates(user).map { it["target"] }.grep(/cancelled/)
      expect(cancelled.size).to eq(1)
      expect(timeline_appends(user).size).to eq(3)
    end

    it "answers 201 and keeps the link when the broadcast raises" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "blocks", issue: b.identifier},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:created)
      expect(Issues::Link.sole.target_issue).to eq(b)
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{a.id} broadcast failed: cable down")
    end

    it "answers 201 and keeps the link when an append fails" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      allow(Turbo::StreamsChannel).to receive(:broadcast_append_to)
        .and_raise(RuntimeError, "cable down")
      allow(Rails.logger).to receive(:warn)

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "blocks", issue: b.identifier},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:created)
      expect(Issues::Link.sole.target_issue).to eq(b)
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{a.id} broadcast failed: cable down")
    end

    it "answers 204 and keeps the removal when the broadcast raises" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      create(:issues_link, source_issue: a, target_issue: b)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      delete(
        "/api/issues/#{a.identifier}/links",
        params: {type: "blocks", issue: b.identifier},
        headers: api_headers_for(user)
      )

      expect(response).to have_http_status(:no_content)
      expect(Issues::Link.count).to eq(0)
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{a.id} broadcast failed: cable down")
    end
  end

  describe "authentication and lookup" do
    it "answers 401 without a valid token on each route" do
      issue = create(:issue)
      path = "/api/issues/#{issue.identifier}/links"
      bad = {"Authorization" => "Bearer nope"}

      statuses = %i[get post delete].flat_map do |verb|
        [{}, bad].map do |headers|
          public_send(verb, path, headers:)
          response.status
        end
      end

      expect(statuses).to eq([401] * 6)
    end

    it "answers 404 for an unknown issue on each route" do
      user = create(:user)
      headers = api_headers_for(user)
      path = "/api/issues/NOPE-1/links"

      results = %i[get post delete].map do |verb|
        public_send(verb, path, headers:)
        [response.status, json_response]
      end

      expect(results).to eql([[404, {"error" => "Issue not found"}]] * 3)
    end
  end

  describe "activity entries" do
    def readings(issue)
      issue.activity_entries.map do
        [it.kind, it.link_reading, it.other_issue_identifier, it.api_token_name]
      end
    end

    it "writes entries on both Issues carrying the token name" do
      user = create(:user)
      a, b = create_pair(:issue, user:)

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "blocks", issue: b.identifier},
        headers: api_headers_for(user, name: "CLI")
      )

      expect(response).to have_http_status(:created)
      expect(readings(a)).to eq(
        [["link_added", "Blocks", b.identifier, "CLI"]]
      )
      expect(readings(b)).to eq(
        [["link_added", "Blocked by", a.identifier, "CLI"]]
      )
    end

    it "writes the Duplicate entries carrying the token name" do
      user = create(:user)
      a, b = create_pair(:issue, user:, status: "ready")

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "duplicate_of", issue: b.identifier},
        headers: api_headers_for(user, name: "CLI")
      )

      expect(readings(a)).to eq([
        ["link_added", "Duplicate of", b.identifier, "CLI"],
        ["status_changed", nil, nil, "CLI"]
      ])
      expect(readings(b)).to eq(
        [["link_added", "Duplicated by", a.identifier, "CLI"]]
      )
    end

    it "writes nothing for a duplicate link" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      create(:issues_link, source_issue: a, target_issue: b)

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "blocks", issue: b.identifier},
        headers: api_headers_for(user, name: "CLI")
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "writes nothing for a self-link" do
      user = create(:user)
      a = create(:issue, user:)

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "blocks", issue: a.identifier},
        headers: api_headers_for(user, name: "CLI")
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "writes nothing for an unknown Issue" do
      user = create(:user)
      a = create(:issue, user:)

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "blocks", issue: "NOPE-9"},
        headers: api_headers_for(user, name: "CLI")
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "writes removed entries carrying the token name" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      create(:issues_link, source_issue: a, target_issue: b)

      delete(
        "/api/issues/#{a.identifier}/links",
        params: {type: "blocks", issue: b.identifier},
        headers: api_headers_for(user, name: "CLI")
      )

      expect(response).to have_http_status(:no_content)
      expect(readings(a)).to eq(
        [["link_removed", "Blocks", b.identifier, "CLI"]]
      )
      expect(readings(b)).to eq(
        [["link_removed", "Blocked by", a.identifier, "CLI"]]
      )
    end

    it "writes nothing when the link to remove does not exist" do
      user = create(:user)
      a, b = create_pair(:issue, user:)

      delete(
        "/api/issues/#{a.identifier}/links",
        params: {type: "blocks", issue: b.identifier},
        headers: api_headers_for(user, name: "CLI")
      )

      expect(response).to have_http_status(:not_found)
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "writes entries with no name for a session-cookie request" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      login_as(user)

      post(
        "/api/issues/#{a.identifier}/links",
        params: {type: "blocks", issue: b.identifier}
      )

      expect(response).to have_http_status(:created)
      expect(a.activity_entries.sole.api_token_name).to be_nil
    end
  end
end
