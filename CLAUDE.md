# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Development Commands

### Setup
- `mise exec -- bundle install` - Install Ruby gems
- `mise exec -- bin/rails db:prepare` - Set up database
- `mise exec -- bin/rails db:migrate` - Run database migrations
- `mise exec -- bin/rails g migration AddExampleMigration` - Create a new
  database migration
### Testing & Quality
- `mise exec -- bin/rspec` - Run RSpec test suite
- `mise exec -- bin/standardrb --fix` - Ruby linting and code style (Standard gem)
- `mise exec -- bin/mutate` - Mutation testing: mutate the lines of `app/`, of
  the Ruby scripts in `cli/bin/`, and of the `.rb` files in `cli/lib/` that
  this branch changed since its merge-base with `main`, and fail on each
  surviving, uncovered, or no-verdict (timed out or errored) mutation. Run it
  before you open a pull request. The `cli/lib/` run boots the CLI without
  Rails and uses every spec under `cli/spec/hprb/`.
  - `bin/mutate spec/models/user_spec.rb` names the specs to run instead of the
    default selection. A spec under `cli/spec/hprb/` goes to the `cli/lib/`
    run, any other spec under `cli/` goes to the `cli/bin/` run, and all other
    specs go to the `app/` run. Arguments after `--` go to mutineer.
  - The `app/` run uses the mutineer daemon on 4 parallel workers. If a mutant
    gets no verdict with "shared database used during a parallel run", a spec
    loads the queue database. Run `bin/mutate -- --no-daemon` to run the
    `app/` pass serially.
  - Suppress an equivalent mutation inline, with a required reason:
    `# mutineer:disable-line <operator> -- <reason>`

### Assets & Frontend
- TailwindCSS is used for styling via `tailwindcss-rails` gem
- Stimulus controllers are in `app/javascript/controllers/`
- Importmap is used for JavaScript module management

## Architecture Overview

This is a Ruby on Rails 8.1 application with the following key architectural components:

### Core Functionality
- **Gallery Management**: Photo gallery system with image uploads, tagging, and organization
- **Todo System**: Personal task management with rooms and task tracking

### Key Models & Features
- **Galleries**: Core entity for organizing images with tags and social media links
- **Images**: Photo storage with perceptual hashing for similarity detection using `neighbor` gem
- **Tags**: Flexible tagging system with auto-tagging capabilities

### Technology Stack
- **Database**: PostgreSQL with vector extensions for image similarity
- **Background Jobs**: SolidQueue for job processing
- **Authentication**: Warden for session management
- **File Storage**: Active Storage (using minio s3 api)
- **Monitoring**: OpenTelemetry, Prometheus, and Sentry integration

### Directory Structure
- `app/components/` - ViewComponent components for reusable UI
- `app/queries/` - Query objects for complex database operations
- `app/jobs/` - Background job classes
- `spec/` - RSpec test files (preferred over `test/`)

### Authentication & Security
- Session-based authentication with OAuth callback support
- API token system for programmatic access
- Security scanning with Brakeman
- Credential encryption for different environments

## Rules

### Style rules
* YOU MUST limit line length to 80 characters.
* Do not use callbacks in controllers or models, excepting `before_action :ensure_authenticated!` and `after_action :verify_authorized`, which should be added to controllers.
* Omit the value in hashes when possible, e.g. rather than `{user: user}`, say just `{user:}`
* If passing arguments to a method, YOU MUST use parenthesis for all method calls.
  * If the method call does not take arguments, you may omit parenthesis.
* Use double quoted strings, e.g. use `"this"`, not `'this'`
* Prefer global classes in app/assets/tailwind/application.css if one fits the use case.

### View rules
* When extracting reusable view markup, prefer a ViewComponent under `app/components/` over a Rails partial. Components must have a matching spec under `spec/components/` and use `erb_template` heredoc with `ApplicationComponent` as the base class. Reach for a partial only when explicitly asked.

### Testing rules
* Do not use `let`, `let!`, `before`, or `context`
* Use request specs instead of controller specs.
* Organize tests into distinct act/arrange/assert blocks
  * A `:js` system spec may walk one user flow in one example, and repeat act and assert steps in it. Fold examples this way only when they share the same setup and the same flow. Every other spec keeps distinct act/arrange/assert blocks.
* Always add tests for new code
* Always run tests after creating or modifying them
* Use shoudla matches to test validations, e.g. `it { is_expected.to validate_presence_of(:email) }`
* Always prefer using factories to building an object manually (e.g. `MyRecord.new)
* Always prefer using `build` or `build_stubbed` over `create` in tests when possible
* When defining a factory, use a `sequence` for any field with a unique validation

## git commits
* Briefly explain the purpose of the change in 1-2 sentences.

## Agent skills

### Issue tracker

Issues are tracked in the `HPRB` project of this app, through the `hprb`
CLI. See `docs/agents/issue-tracker.md`.

### Domain docs

single-context. See `docs/agents/domain.md`.

### Sorbet

Raising a file to `# typed: strict`, writing an RBI shim, or guarding one
with a type assertion. See `docs/agents/sorbet.md`.

### Migrations

Dropping a table, destroying rows, writing `down`, or choosing which of
the three migration paths a migration belongs in. See
`docs/agents/migrations.md`.
