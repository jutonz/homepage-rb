# Homepage

My homepage!

# Getting started

```bash
bin/setup
```

To start the app after setup, run `bin/setup --server`.

# Mutation testing

`bin/mutate` checks that your specs catch a broken version of your change. It
mutates the lines that your branch changed since its merge-base with `main`,
including uncommitted and untracked files. It checks three sources, each in its
own mutineer run with its own heading:

* `app/` runs from the repository root;
* `cli/bin/` runs the Ruby scripts from `cli/`, with the spec of each script;
* `cli/lib/` runs the `.rb` files from `cli/`, without Rails, with every spec
  under `cli/spec/hprb/`.

For `app/`, the command runs the specs that belong to the change:

* the spec files the branch changed, except system specs;
* the mirrored spec of each changed file in `app/`, for example
  `spec/models/user_spec.rb` for `app/models/user.rb`;
* the request spec of each changed controller.

A named spec replaces the default selection of the source that it belongs to.
A spec under `cli/spec/hprb/` selects the specs for `cli/lib/`. Any other spec
under `cli/` selects the specs for `cli/bin/`. All other specs select the
specs for `app/`.

```bash
bin/mutate                              # default spec selection
bin/mutate spec/models/user_spec.rb     # these specs only
bin/mutate cli/spec/hprb/client_spec.rb # these cli/lib specs only
bin/mutate -- --only 'User#name'        # pass flags to mutineer
```

The command fails when a mutation survives or when no spec reaches a changed
line, and it lists each one. `.mutineer.yml` holds the operator set. When a
mutation cannot change behavior, suppress it on its line with a reason:

```ruby
users_count > 10 # mutineer:disable-line comparison -- the reason
```
