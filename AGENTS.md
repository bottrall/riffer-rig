# riffer-rig

Terminal coding agent built on the riffer framework.

## Commands

Everything runs through its `bin/` script, never a tool directly (`rake`, `rubocop`, `steep`, `vitest`, `oxlint`, `tsc`, `vite`, `playwright`).

Don't edit AGENTS.md unless the task asks for it. Its shared sections come from blueprint and change only there.

| Script                        | What it does                                                                                                  |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------- |
| `bin/setup`                   | Install dependencies on a fresh checkout                                                                      |
| `bin/test [paths]`            | Run the tests; pass files to run only those                                                                   |
| `bin/lint [--fix] [paths]`    | Check lint and formatting, and, without paths, fail on any suppression in the repo; `--fix` fixes what it can |
| `bin/typecheck`               | Type-check the code                                                                                           |
| `bin/generate [--watch]`      | Regenerate the generated files; `--watch` keeps them current                                                  |
| `bin/build`                   | Build what the repo ships                                                                                     |
| `bin/docs [--serve\|--check]` | Build the docs; `--serve` serves them, `--check` checks them                                                  |
| `bin/check`                   | `bin/lint --fix`, `bin/typecheck`, `bin/test`: run before calling a change done                               |
| `bin/ci`                      | Run exactly what CI runs, without fixes: run before pushing                                                   |

## Layout

- **Entry point.** `lib/riffer/rig.rb` sets up Zeitwerk (file paths match constant names) and defines `Riffer::Rig`. Code uses the compact style (`module Riffer::Rig::Tools::Read`). `lib/riffer/rig/version.rb` assigns `Riffer::Rig::VERSION` without opening the module (Zeitwerk autoloads it), and the gemspec reads the version out of the file rather than requiring it.
- **Executable.** `exe/riffer` starts `Riffer::Rig::CLI`, and the gemspec ships it as the `riffer` command.
- **Tests.** Minitest with the spec DSL (`describe` / `it`, `assert_*`). `test/riffer/rig/` mirrors `lib/riffer/rig/`, shared fakes and helpers live in `test/support/`, fixtures in `test/fixtures/<topic>/`, and `test/rakelib/` covers the Rakefile's helpers in `rakelib/`.
- **Signatures.** `sig/generated/`, `sig/manual/` and `sig/_private/`, as in [Ruby typing](#ruby-typing). Other gems' signatures come from `rbs collection` (`rbs_collection.yaml` plus the committed lockfile). `bin/setup` installs them, and `bin/typecheck` fails if the lockfile is stale. Bump the pinned collection revision deliberately, with `bundle exec rbs collection update`.
- **Public API.** `public_api.yml` lists the public constants and methods, so changing the public surface means editing it. `bin/generate` renders it, with the signatures in `sig/`, into `docs/PUBLIC_API.md`, and `bin/typecheck` fails when that file is stale or a guide names a `Riffer::Rig` constant the list leaves out.
- **Docs.** The guides are `docs/*.md`. [bearings](https://github.com/bottrall/bearings) builds them into `_site/` from `docs-site/`: the manifest that lists every guide, the layout, the landing and 404 templates, and the files it copies into the site as they are. `bin/docs` writes `_site/`, `bin/docs --check` also runs bearings' checks, and the `docs` workflow deploys the site to GitHub Pages.
- **Build.** `bin/build` fails before building if the gemspec depends on a provider SDK (`anthropic`, `openai`, `aws-sdk-bedrockruntime`) at runtime. Those gems are development dependencies only.

### Where code goes

Everything in the project is one of four tiers. Ask in order; the first "yes" wins.

1. **Core** — something an extension cannot do, or something every host needs in exactly the same form?
2. **Host** — about how one front end drives the Runtime? The terminal, headless printer and ACP adapter are hosts.
3. **Bundled** — the coding toolkit (read, write, edit, bash), or a convention at least two of pi, OpenCode, Claude Code and Codex already share? It ships in the gem, is built only on the extension API, and can be disabled or replaced.
4. **Third-party** — everything else: extensions people write and publish themselves.

Three rules follow. Provider-native tools are core and off by default, so a provider change never silently changes what the agent can do. Standards never touch core: a new convention only asks whether the extension API can express it, and if not, that is a seam to add. Core lives in riffer-rig first, and moves to riffer only when a second riffer agent needs the same thing.

## Inheritance policy

Contracts are RBS interfaces in `sig/manual/`, never abstract base classes. Rig defines no class for another class to inherit from: share code through a mixin (`Support::Equatable`) or a collaborator. The only superclasses allowed, in `lib/` and tests alike, are framework-mandated riffer parents (`Riffer::Tool`, `Riffer::Agent`, `Riffer::Guardrail`, `Riffer::Messages::User`, `Riffer::Skills::Backend`, `Riffer::Tools::Runtime`), `StandardError` subclasses, and `Exception` itself for a signal that must escape a `rescue StandardError`.

## Releasing

- release-please keeps a release PR open. Merging it tags the release, and `.github/workflows/release.yml` builds the gem in an unprivileged job, publishes that file to RubyGems from the `release` environment, and redeploys the docs site. Never edit the version or `CHANGELOG.md` by hand.
- The RubyGems trusted publisher is tied to `release.yml` and the `release` environment, so renaming either stops publishing.
- GitHub Actions opens the release PR, which doesn't trigger CI. Close and reopen it to run the checks before merging.
- **PR titles** are [Conventional Commits](https://www.conventionalcommits.org/). `feat:` bumps the minor, and `fix:` and `docs:` the patch: a `docs:` change reaches the docs site only through a release. A PR whose code nothing in the live path reaches yet (fixes included) is `refactor:`, and the PR that wires it in carries the `feat:` / `fix:`. Correct a merged title with a `BEGIN_COMMIT_OVERRIDE` … `END_COMMIT_OVERRIDE` block in the PR body.

## Guides

The guides in `docs/` are written for consumers: people running `riffer`, embedding rig, or writing a host, provider, or extension. A guide documents only what a consumer can use or observe. Internal modules, implementation limits, and behaviour nothing public reaches yet are not documented anywhere — tests and names carry them. If a change has no consumer-visible effect, it changes no guide.

How much to say, and where:

- **One home per fact.** Each fact is explained in one guide; every other guide links to it and never restates it. The shared homes: precedence and merge rules → `CONFIGURATION.md`; flags → `CLI.md`; background jobs → `TOOLS.md` (the model's side) and `EMBEDDING.md` (the API); events → `EVENTS.md`; error messages → `TROUBLESHOOTING.md`; what is public, and how a change to it is released → `PUBLIC_API.md`.
- **Document an edge case only if a reader would act on it.** The tests pin the rest.
- **A paragraph that lists conditions and outcomes is a table.** A paragraph over ~120 words needs a reason. Draw diagrams as ` ```text ` blocks, which render on GitHub and the site alike.
- **No source paths, test references or internal mechanics** in a guide — no `lib/` paths, no "a test enforces", no how a mixin builds its methods.
- **History goes in `CHANGELOG.md`.** A guide describes current behaviour only: no "earlier versions", no "replaces the old X". A breaking change's upgrade steps go in the changelog entry.
- **The README is the front door**: pitch, install, quickstart, one example each of extending and embedding, and links. It never restates a guide. `bin/docs --check` validates its links along with the site's.

## Typing in this repo

- Every diagnostic Steep can emit is an error, including the hints and informations editors surface through the language server, and no method body may fall back to `untyped` for lack of an annotation. The bar applies to every change, not just new code.
- **Syntax**: the [rbs-inline Syntax guide](https://github.com/soutaro/rbs-inline/wiki/Syntax-guide) is the source of truth — defer to it over anything written here (it documents the latest release; we pin `~> 0.14`, so check what 0.14 actually supports before reaching for a newer wiki feature).
- **Coverage**: besides every method, annotate every constant and ivar rbs-inline can't infer (`MY_STRING = "a string"` needs nothing).
- **Interfaces**: `Terminal::_Sessions` is the boundary case, under the terminal's host-API allow-list. For a clock that defaults to `Time`, annotate `singleton(Time)` rather than declaring an interface.
- **Structured data**: never pass fixed-key hashes between methods (an RBS record type such as `{ url: String, headers: Hash[String, String] }`, inline or aliased, is the tell; parsed JSON and settings stay `Hash` until the boundary turns them into objects). For a class whose fields don't change, `Mcp::Declaration` is the template: `attr_reader`s with `#: Type`, an `initialize` that assigns and freezes, plus `to_h`/`==`/`hash` when the object is compared or serialized.
- **Hand-written sigs**: `sig/manual/` also holds `Hosts::_Host`, `Events::_Event` and Zeitwerk-autovivified namespace modules; `sig/_private/` stubs are named by gem or library (`open3.rbs`, `thread.rbs`). `rbs:lint_manual` (part of `bin/typecheck`) fails if a `sig/manual` file outlives the module it documents; nothing checks `sig/_private`, so delete a stub by hand once the gem or stdlib ships the signature.
- **Stubs**: reach for a gem's own shipped RBS or gem_rbs_collection first (both load automatically through the collection lockfile); a `sig/_private/` stub is only for a gem with no RBS anywhere or a stdlib gap (open3's missing `popen2e`). Re-check the collection when updating such a gem.

## Differences from blueprint

Deliberate, so leave them unless the reason goes away:

- **The Steepfile patches RBS.** RBS 4.2.0 re-validates every declaration of a module each time its type params are read. The openai and anthropic gems reopen their namespace about 1,600 times each, so without the `validate_once` patch Steep spends over a minute per worker loading signatures. Delete it once the bundle has an RBS release newer than 4.2.
- **The docs site.** `bin/docs` and the `docs` workflow (run by `release.yml` after a release, or by hand) build `_site/` without a write token and deploy it to the `gh-pages` branch from a job that runs none of the bundle. Blueprint has no docs deploy.
- **The public API document.** `public_api.yml`, the generated `docs/PUBLIC_API.md`, and `api:check` in `bin/typecheck` pin which constants and methods embedders and extension authors can rely on. Blueprint has none.

## Code style

- Prefer functional style: enumerable / array methods (`map`, `filter`, `reduce`) over manual loops.
- Favor immutability — return new values rather than mutating arguments. `Bottrall/NoArgumentMutation` and `bottrall/no-argument-mutation` flag the mutating calls they can see.
- Write pure functions where possible; isolate side effects (I/O, DB, network) behind clear boundaries.
- Use a class only when an instance has identity, lifecycle, or mutable state. Otherwise use a module of pure functions. A class whose methods are all static (`self.foo`) is a module wearing pants (`Style/StaticClass` flags it).
- Default to composition — pass collaborators ("has-a") rather than inheriting from a parent ("is-a"). For shared _shape_, use an interface, structural type, or duck typing. Reserve inheritance for genuine "is-a" with shared _implementation_, or framework-mandated parents (`ApplicationRecord`, `Sidekiq::Worker`, custom `Error` subclasses).
- Don't use thrown exceptions for control flow — return an explicit result type, or follow the pattern this repo already uses. Reserve `throw` / `raise` for truly exceptional circumstances: programmer errors, unrecoverable state, framework-level boundaries.
- Never suppress a check. No directive that switches a check off (`rubocop:disable`, `steep:ignore`, `oxlint-disable`, `@ts-expect-error`, `shellcheck disable`, a coverage ignore), and no config that narrows one to some files (`Exclude:` or `Include:` on a cop, an override turning a rule off, a Steepfile `ignore` or looser diagnostics, a coverage `exclude`). Restructure the code until the check passes. If no good shape satisfies a rule, the rule is wrong: stop and ask, and it gets fixed in blueprint. `bin/lint` fails on any suppression anywhere in the repo.
- Ruby idioms: use `partition` rather than `any?` plus `reject`. `Bottrall/EnumeratorShapes` flags `each_with_index.map`, `[*a, *b]` and `[x].compact`. Inline a single-use constant unless its name explains something. Extract a `let` once it has two users.

### Dependency injection

Don't construct or reach for collaborators inside a function or class — accept them as constructor or function parameters, typed as the **smallest interface** that captures what the function actually uses (`Emailer` with a `send` method, not `SendgridEmailService` with its 40-method API). Wire concrete implementations at the **application edge** — `main`, the entry point, a composition root.

Process-wide state (the clock, randomness, `ENV`, globals, `$LOADED_FEATURES`, `ObjectSpace`) is a collaborator: read it at the entry point and pass it in; a parameter's default value may read it. The same goes for data: take the field you read, not the record that holds it. `Bottrall/AmbientState` and `bottrall/ambient-state` flag reads of it outside entry points.

**Smell:** a long parameter list is a sign the unit does too much. Treat it as a question, not a limit: when you add a parameter to a list that's already long, or meet one, work out why it grew. Usually some parameters are only passed through to another call, different parts of the body use different groups of them, or callers always pass some together. Fix the cause: split the unit by responsibility, pass the collaborator that owns the passed-through values, or, if callers already treat a group as one thing, name it as a real concept. Never hide the count in a hash, a `Data` bag or `**options` that exists only to carry the parameters.

**Exempt:** framework globals that ship first-class test seams — Rails `ActiveRecord` (`User.find`, `user.save`), `ActionMailer` (`UserMailer.welcome(user).deliver_later`), `ActiveJob`. The test database, `ActionMailer::TestHelper`, and `perform_enqueued_jobs` already provide the seam DI exists to create, so calling them in place costs none of the testability or swappability the rule protects. The rule still binds collaborators that lack such a seam: third-party clients (`Stripe::Client`, an HTTP or S3 SDK) and this repo's own service objects — inject those.

## Testing

- Every module of behaviour gets a test file, even if it's only a smoke test. A unit needs no test file if it has no behaviour (pure constants, data definitions, types), is a script that doesn't ship, or is a wrapper over stdlib. `Bottrall/RequireTestFile` and `bottrall/require-colocated-test` check that a file defining behaviour has one.
- Only test what can change. Static code — generated files, constants, trivial accessors — gets at most a smoke test. Generated code is pinned at its generator: test the generator, not each generated output.
- A test that pins a why is a last resort, for when a better name and a better design can't make the code obvious. It's for a fact outside the code that a change could break unseen, such as a caller that relies on the behaviour or another tool's quirk, and its name states that fact ("keeps in-flight handlers running after the input ends, because embedders rely on it"). Every other test name states the behaviour only.
- A test file tests only the concerns of the unit it's mapped to. If testing X requires driving Y's entry point, either the behaviour belongs in X's own file with collaborators injected, or Y's file is covering for a missing X test. A behaviour belongs to the unit whose contract it is, even when observing it means calling through an object that unit returns. A composer's tests assert the composer's outcomes only — never a collaborator's branches, which are pinned in the collaborator's own file.
- Order tests the way the code is ordered: `describe` blocks follow the order of the methods in the source. `Bottrall/TestOrder` and `bottrall/test-order` check this. Inside one, refusals and early returns come first, in the order the code checks them, then the main path, then whole-result tests. In Ruby, `bin/ci` prints the order a `describe`'s tests should follow, by how far into its method each one runs, when they differ. Put a new test where its branch sits, not at the end.
- Test every branch: every early return, conditional, and error path gets a test. A branch no input can reach is dead: delete it.
- Branch coverage is gated at 100%, with no exclusions: no `:nocov:`, `simplecov:disable` or `v8 ignore`, and no file left out of coverage.
- A test must fail when you delete the branch it covers: build the input so every earlier guard passes, and give each operand of `a && b` a test where it alone decides.
- When you move behaviour into a new unit, move its tests in the same commit; the old caller keeps one test showing it's wired up.
- One assertion per test: each `it` makes exactly one `assert_*` or `expect`. A test that wants two is two tests.
- In Ruby, to check an error's message, use `assert_raises_with_message`; capturing the error and asserting on it is two assertions.
- Never mock code you own. Don't patch a module, method or import to change what it does (`vi.mock`, `vi.spyOn`, `Minitest::Mock`, `stub`); pass the unit a fake through the parameters it already takes its collaborators by.

## Ruby typing

- Steep runs `D::Ruby.all_error`: every diagnostic is an error, in every file. Fix the annotation or the code; never loosen a diagnostic or `ignore` a path in the Steepfile, and never write `steep:ignore`. A missing stdlib or gem signature goes in `sig/_private`, or in `sig/manual` when a shipped signature names it.
- Annotate every method in `lib/` with rbs-inline doc style: one `# @rbs name: Type` per param plus `# @rbs return: Type`, never the one-line method-type or `#:` method form. The exceptions take the whole-method form: a generic method (`# @rbs [T] (T value) -> Array[T]`), which the per-parameter tags can't express, an overloaded method (`# @rbs () { (R) -> void } -> self | () -> Enumerator[R, self]`), whose signatures the tags can't keep apart, and a method with a parameter whose name starts with `_` (`# @rbs (String _prompt) -> void`), since rbs-inline ignores a `# @rbs _prompt:` tag and leaves the parameter untyped. Constants and `attr_reader`s rbs-inline can't infer take a trailing `#: Type` on the same line; one on the line above is ignored. Don't name a parameter `as`, `in`, `out`, `return`, `self`, `unchecked` or `yields`: rbs-inline reads those words in a `# @rbs` tag as RBS keywords and types the parameter `untyped`, and `bin/typecheck` fails when a tagged parameter comes out `untyped`. `Bottrall/RbsInlineForm` checks the form.
- An `attr_reader`/`attr_writer`, or an `alias`, needs a `# @dynamic name` line directly above it, or Steep reports `MethodDefinitionMissing`.
- Declare an interface only when different objects satisfy it — two or more implementers, or a contract a consumer implements — or when a boundary forbids naming the one class. When only one class is ever passed, annotate that class; a test fake is not a second implementer. In Ruby, the "smallest interface" from code-style is the concrete class until this two-implementer test passes.
- A record that other code only reads, compares or destructures is a `Data.define` of typed fields, and nothing else; `Bottrall/DataDefine` checks the shape, and `bin/typecheck` fails when `sig/` declares the record's class again. Anything that needs a method, a default or a changing field, or that other code calls to do work, is a plain class: frozen when nothing changes, with typed readers and a typed `initialize`. Never `Struct`. A `Data` record is never a namespace: put a record and the records it holds under a module, each a bare constant in its body (`module Shop::Orders; Order = Data.define(...); Line = Data.define(...); end`), never `Order::Line` under the `Order` record. A record keeps its own file when its owner has no methods to hold it.
- `sig/generated/` is written by `bin/generate` from the inline annotations: never hand-edit it, and commit it with the `lib/` change that moved it.
- `sig/manual/` mirrors `lib/` for hand-written signatures rbs-inline can't generate: interfaces, the `extend self` re-declaration every `extend self` module needs (rbs-inline drops `extend self`), and a constant assigned under its namespace without reopening it, such as `version.rb`'s `Riffer::Rig::VERSION = '0.1.0'` (`VERSION: String` inside `module Riffer::Rig`, or `class` for a class namespace), which rbs-inline skips. A type alias may instead be declared inline with `# @rbs!` beside the code that uses it. It also declares any stdlib or other gem's type that a signature in `sig/generated` or `sig/manual` names and the stdlib and collection signatures don't declare under that name, since a project that installs the gem loads `sig/manual` but not `sig/_private`: an interface of the methods used, or an empty module when the signature `extend`s or `include`s that module, in the file of the namespace whose code uses it. `bin/typecheck` fails when a shipped signature names a type only `sig/_private` declares.
- `sig/_private/` holds stubs for the other gaps in stdlib and third-party signatures, the ones only method bodies use, one file per gem or library (`open3.rbs`). Check the gem's own RBS and gem_rbs_collection before writing one, and delete the stub once real signatures exist. RBS skips `_`-prefixed directories in library mode, so the stubs never reach projects that install this one.

## Comments and documentation

No comments (`Bottrall/NoComments`, `bottrall/no-comments`) except machine annotations and license notices. Code should be obvious on its own. When it isn't, fix the code: first a better name, so it says what a thing is or does; then a better design, because code that needs explaining is often a design smell, such as a fact kept in two places, a hidden dependency, or a function doing two things. Only when neither can carry it is a why pinned in a test (see testing.md).

Documentation lives in the guides, not in comments. What a signature can't express — what a method raises, ordering guarantees, what an implementer must honour — is documented there.

## Making a change

These are mistakes no check can decide. Read them before you write and again before you hand back.

Before writing:

- Before adding a constant, regex, formula or helper, grep for one that already exists and call it, making it public if you must, rather than writing a second copy that can drift.
- Before writing a loop, format string or helper over a core type or a gem's objects, check that type's methods and use the built-in when one does the job.
- Before adding a new type, entry kind or file, check whether an existing one can carry the change. Write only what this change uses: a hook, ignore or config entry for something that doesn't exist yet belongs to the change that adds it.

While writing:

- When you branch on a value a library defines (an RBS type, a parser node, a Rack callable), list every variant, including wrappers, aliases and bare generics, and handle each one or send it to the documented "unsupported" result.
- A method that promises a domain error or result converts only the failures it expects into that result, by naming their classes. Anything unexpected propagates: never `rescue StandardError` or a bare `rescue` to keep a contract. Code in `rescue` and `ensure` must not raise. A loop that must survive a user's edit (a dev server, a watcher) rescues only the errors that edit can cause, reports them, and lets anything else crash.
- A size limit on input doesn't limit the work. For each parser of untrusted input, name what grows with it (error count, copied strings, digits, retries) and cap each one before doing the work.
- When one side writes a value and another reads it back, test the awkward values round-trip, and run any generator or diff twice to show the second run changes nothing.
- Don't add a fallback (`|| {}`, `&.`, a default) for a case no real input reaches; use `fetch` so a broken assumption fails loudly.

After a change:

- When behaviour changes, find every sentence in the README and guides about it and make each one match what the code checks.
- Docs describe the code as it is. What changed, since which version and how to upgrade go in the PR title and body, which become the changelog, never in a README, guide or comment. A breaking change gets a `!` in its title and a `BREAKING CHANGE:` footer saying what users must do.
- When a review finds a bug, fix its class: search the diff for the same shape and test each instance.
- A follow-up you mention in a PR body is an issue you file before merging.
