-- Draft schema for the hprb local copy (HPRB-253). user_version = 1.
-- Every table is STRICT, so SQLite refuses a value of the wrong type.

CREATE TABLE meta (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
) STRICT;

CREATE TABLE projects (
  id INTEGER PRIMARY KEY,
  server_id INTEGER UNIQUE,
  key TEXT NOT NULL UNIQUE COLLATE NOCASE,
  name TEXT NOT NULL
) STRICT;

CREATE TABLE labels (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL UNIQUE COLLATE NOCASE,
  pending INTEGER NOT NULL DEFAULT 0 CHECK (pending IN (0, 1))
) STRICT;

CREATE TABLE issues (
  id INTEGER PRIMARY KEY,
  server_id INTEGER UNIQUE,
  sync_id TEXT UNIQUE,
  project_id INTEGER NOT NULL REFERENCES projects (id),
  number INTEGER,
  temp_number INTEGER,
  title TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN (
    'backlog', 'ready', 'in_progress', 'in_review', 'done', 'cancelled'
  )),
  pr_url TEXT,
  description TEXT NOT NULL DEFAULT '',
  parent_id INTEGER REFERENCES issues (id) ON DELETE SET NULL,
  created_at TEXT NOT NULL,
  base TEXT,
  dirty INTEGER NOT NULL DEFAULT 0 CHECK (dirty IN (0, 1)),
  revision INTEGER NOT NULL DEFAULT 0,
  CHECK (dirty = 0 OR base IS NOT NULL OR server_id IS NULL),
  UNIQUE (project_id, number),
  UNIQUE (project_id, temp_number),
  CHECK (number IS NOT NULL OR temp_number IS NOT NULL),
  CHECK (server_id IS NOT NULL OR sync_id IS NOT NULL),
  CHECK (parent_id IS NOT id)
) STRICT;
CREATE INDEX issues_parent ON issues (parent_id);
CREATE INDEX issues_list ON issues (created_at DESC, id DESC);
CREATE INDEX issues_dirty ON issues (dirty) WHERE dirty = 1;

CREATE TABLE issue_labels (
  issue_id INTEGER NOT NULL REFERENCES issues (id) ON DELETE CASCADE,
  label_id INTEGER NOT NULL REFERENCES labels (id) ON DELETE CASCADE,
  PRIMARY KEY (issue_id, label_id)
) STRICT, WITHOUT ROWID;

CREATE TABLE issue_links (
  id INTEGER PRIMARY KEY,
  source_issue_id INTEGER NOT NULL REFERENCES issues (id) ON DELETE CASCADE,
  target_issue_id INTEGER NOT NULL REFERENCES issues (id) ON DELETE CASCADE,
  link_type TEXT NOT NULL CHECK (link_type IN (
    'Blocks', 'Related', 'Duplicate'
  )),
  pending INTEGER NOT NULL DEFAULT 0 CHECK (pending IN (0, 1)),
  CHECK (source_issue_id <> target_issue_id)
) STRICT;
CREATE UNIQUE INDEX issue_links_pair ON issue_links (
  min(source_issue_id, target_issue_id),
  max(source_issue_id, target_issue_id),
  link_type
);
CREATE INDEX issue_links_target ON issue_links (target_issue_id);

CREATE TABLE comments (
  id INTEGER PRIMARY KEY,
  server_id INTEGER UNIQUE,
  sync_id TEXT UNIQUE,
  issue_id INTEGER NOT NULL REFERENCES issues (id) ON DELETE CASCADE,
  body TEXT NOT NULL,
  via TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  CHECK (server_id IS NOT NULL OR sync_id IS NOT NULL)
) STRICT;
CREATE INDEX comments_issue ON comments (issue_id, created_at, id);
