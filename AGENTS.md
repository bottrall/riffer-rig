# riffer-rig

Terminal coding agent built on the riffer framework.

## Commands

Everything runs through its `bin/` script, never a tool directly (`rake`, `rubocop`, `steep`, `rbs`).

| Script                        | What it does                                                                    |
| ----------------------------- | ------------------------------------------------------------------------------- |
| `bin/setup`                   | Install dependencies on a fresh checkout                                        |
| `bin/test [paths]`            | Run the tests; pass files to run only those                                     |
| `bin/lint [--fix] [paths]`    | Check lint and formatting; `--fix` fixes what it can                            |
| `bin/typecheck`               | Type-check the code                                                             |
| `bin/generate [--watch]`      | Regenerate the generated files; `--watch` keeps them current                    |
| `bin/build`                   | Build what the repo ships                                                       |
| `bin/docs [--serve\|--check]` | Build the docs; `--serve` serves them, `--check` checks them                    |
| `bin/check`                   | `bin/lint --fix`, `bin/typecheck`, `bin/test`: run before calling a change done |
| `bin/ci`                      | Run exactly what CI runs, without fixes: run before pushing                     |

## Layout

- **Entry point.** `lib/riffer/rig.rb` sets up Zeitwerk (file paths match constant names) and defines `Riffer::Rig`. Code uses the compact style (`module Riffer::Rig::Tools::Read`). `lib/riffer/rig/version.rb` assigns `Riffer::Rig::VERSION` without opening the module (Zeitwerk autoloads it), and the gemspec reads the version out of the file rather than requiring it.
- **Executable.** `exe/riffer` starts `Riffer::Rig::CLI`, and the gemspec ships it as the `riffer` command.
- **Tests.** Minitest with the spec DSL (`describe` / `it`, `assert_*`). `test/riffer/rig/` mirrors `lib/riffer/rig/`, shared fakes and helpers live in `test/support/`, fixtures in `test/fixtures/<topic>/`, and `test/rakelib/` covers the Rakefile's helpers in `rakelib/`.
- **Signatures.** `sig/generated/`, `sig/manual/` and `sig/_private/`, as in [Ruby typing](#ruby-typing). Other gems' signatures come from `rbs collection` (`rbs_collection.yaml` plus the committed lockfile). `bin/setup` installs them, and `bin/typecheck` fails if the lockfile is stale. Bump the pinned collection revision deliberately, with `bundle exec rbs collection update`.
- **Public API.** `public_api.yml` lists the public constants and methods, so changing the public surface means editing it. `bin/generate` renders it, with the signatures in `sig/`, into `docs/PUBLIC_API.md`, and `bin/typecheck` fails when that file is stale or a guide names a `Riffer::Rig` constant the list leaves out.
- **Docs.** The guides are `docs/*.md`. [bearings](https://github.com/bottrall/bearings) builds them into `_site/` from `docs-site/`: the manifest that lists every guide, the layout, the landing and 404 templates, and the files it copies into the site as they are. `bin/docs` writes `_site/`, and `bin/docs --check`, which CI runs, also runs bearings' checks. The `docs` workflow (run by `release.yml` after a release, or by hand) builds the site without a write token and deploys it to the `gh-pages` branch from a job that runs none of the bundle.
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

- **Syntax**: the [rbs-inline Syntax guide](https://github.com/soutaro/rbs-inline/wiki/Syntax-guide) is the source of truth: defer to it over anything written here (it documents the latest release; we pin `~> 0.14`, so check what 0.14 actually supports before reaching for a newer wiki feature).
- **Coverage**: besides every method, annotate every constant and ivar rbs-inline can't infer (`MY_STRING = "a string"` needs nothing).
- **Interfaces**: `Terminal::_Sessions` is the boundary case, under the terminal's host-API allow-list. For a clock that defaults to `Time`, annotate `singleton(Time)` rather than declaring an interface.
- **Structured data**: never pass fixed-key hashes between methods (an RBS record type such as `{ url: String, headers: Hash[String, String] }`, inline or aliased, is the tell; parsed JSON and settings stay `Hash` until the boundary turns them into objects). For a class whose fields don't change, `Mcp::Declaration` is the template: `attr_reader`s with `#: Type`, an `initialize` that assigns and freezes, plus `to_h`/`==`/`hash` when the object is compared or serialized.
- **Hand-written sigs**: `sig/manual/` also holds `Hosts::_Host`, `Events::_Event` and Zeitwerk-autovivified namespace modules; `sig/_private/` stubs are named by gem or library (`open3.rbs`, `thread.rbs`). Nothing checks `sig/_private`, so delete a stub by hand once the gem or stdlib ships the signature, and re-check the collection when updating such a gem.

## Code style

- Prefer functional style: enumerable / array methods (`map`, `filter`, etc.) over manual loops for building a value.
- Favor immutability: return new values rather than mutating arguments.
- Write pure functions where possible; isolate side effects (I/O, DB, network) behind clear boundaries.
- Use a class only when an instance has identity, lifecycle, or mutable state. Otherwise use a module of pure functions.
- Don't use thrown exceptions for control flow: return an explicit result type, or follow the pattern this repo already uses. Reserve `throw` / `raise` for truly exceptional circumstances: programmer errors, unrecoverable state, framework-level boundaries.
- Fit the code to the rule. When a lint rule or type check fails, restructure the code until it passes. A config exemption is only for code the rule is genuinely wrong about: keep it narrow and rare, and put a comment beside it saying why.
- Ruby idioms: use `partition` rather than `any?` plus `reject`. Inline a single-use constant unless its name explains something. Extract a `let` once it has two users.

### Dependency injection

Don't construct or reach for collaborators inside a function or class: accept them as constructor or function parameters, typed as the **smallest interface** that captures what the function actually uses (`Emailer` with a `send` method, not `SendgridEmailService` with its 40-method API). Wire concrete implementations at the **application edge**: `main`, the entry point, a composition root. Take the field you read, not the record that holds it.

**Smell:** a long parameter list is a sign the unit does too much. Treat it as a question, not a limit: when you add a parameter to a list that's already long, or meet one, work out why it grew. Usually some parameters are only passed through to another call, different parts of the body use different groups of them, or callers always pass some together. Fix the cause: split the unit by responsibility, pass the collaborator that owns the passed-through values, or, if callers already treat a group as one thing, name it as a real concept. Never hide the count in a hash, a `Data` bag or `**options` that exists only to carry the parameters.

**Exempt:** framework globals that ship first-class test seams, such as Rails `ActiveRecord` (`User.find`, `user.save`), `ActionMailer` (`UserMailer.welcome(user).deliver_later`) and `ActiveJob`. The test database, `ActionMailer::TestHelper`, and `perform_enqueued_jobs` already provide the seam DI exists to create, so calling them in place costs none of the testability or swappability the rule protects. The rule still binds collaborators that lack such a seam: third-party clients (`Stripe::Client`, an HTTP or S3 SDK) and this repo's own service objects. Inject those.

## Testing

- Test only our own code, never a third party's: not how a library, framework or tool behaves, nor that our config turns one of its features on.
- Only test what can change. Static code (generated files, constants, trivial accessors) gets at most a smoke test. Generated code is pinned at its generator: test the generator, not each generated output.
- A test that pins a why is a last resort, for when a better name and a better design can't make the code obvious. It's for a fact outside the code that a change could break unseen, such as a caller that relies on the behaviour, and its name states that fact ("keeps in-flight handlers running after the input ends, because embedders rely on it"). Every other test name states the behaviour only.
- A test file tests only the concerns of the unit it's mapped to. If testing X requires driving Y's entry point, either the behaviour belongs in X's own file with collaborators injected, or Y's file is covering for a missing X test. A behaviour belongs to the unit whose contract it is, even when observing it means calling through an object that unit returns. A composer's tests assert the composer's outcomes only, never a collaborator's branches, which are pinned in the collaborator's own file.
- Inside a `describe`, refusals and early returns come first, in the order the code checks them, then the main path, then whole-result tests. Put a new test where its branch sits, not at the end. In Ruby, `bin/ci` prints the order a `describe`'s tests should follow when they differ.
- A branch no input can reach is dead: delete it rather than contrive a test for it.
- A test must fail when you delete the branch it covers: build the input so every earlier guard passes, and give each operand of `a && b` a test where it alone decides.
- When you move behaviour into a new unit, move its tests in the same commit; the old caller keeps one test showing it's wired up.
- In Ruby, to check an error's message, use `assert_raises_with_message`.
- To replace a collaborator in a test, pass the unit a fake through the parameters it already takes its collaborators by.

## Ruby typing

- Constants and `attr_reader`s rbs-inline can't infer take a trailing `#: Type` on the same line; one on the line above is ignored.
- Declare an interface only when different objects satisfy it (two or more implementers, or a contract a consumer implements) or when a boundary forbids naming the one class. When only one class is ever passed, annotate that class; a test fake is not a second implementer. In Ruby, the "smallest interface" from Code style is the concrete class until this two-implementer test passes.
- A `Data` record keeps its own file when its owner has no methods to hold it.
- `sig/manual/` mirrors `lib/` for hand-written signatures rbs-inline can't generate: interfaces, the `extend self` re-declaration every `extend self` module needs (rbs-inline drops `extend self`), and a constant assigned under its namespace without reopening it, such as `version.rb`'s `Riffer::Rig::VERSION = '0.1.0'` (`VERSION: String` inside `module Riffer::Rig`, or `class` for a class namespace). A type alias may instead be declared inline with `# @rbs!` beside the code that uses it. It also declares any stdlib or other gem's type that a shipped signature names and the stdlib and collection signatures don't declare: an interface of the methods used, or an empty module when the signature `extend`s or `include`s that module, in the file of the namespace whose code uses it.
- `sig/_private/` holds stubs for the other gaps in stdlib and third-party signatures, the ones only method bodies use, one file per gem or library (`open3.rbs`). Check the gem's own RBS and gem_rbs_collection before writing one, and delete the stub once real signatures exist. RBS skips `_`-prefixed directories in library mode, so the stubs never reach projects that install this one.

## Comments and documentation

Code should be obvious on its own. When it isn't, fix the code: first a better name, so it says what a thing is or does; then a better design, because code that needs explaining is often a design smell, such as a fact kept in two places, a hidden dependency, or a function doing two things. Only when neither can carry it is a why pinned in a test (see Testing).

The one comment allowed in code documents a workaround for an actual issue in a third party we don't control: a bug, limitation or quirk in a library, API, browser or tool. No name or design of ours can carry that why. Say why the workaround is needed and link the URL of the issue, or of the page that documents the behaviour, never a homepage or general docs. Delete the comment with the workaround once the issue is fixed.

Documentation lives in the guides, not in comments. What a signature can't express (what a method raises, ordering guarantees, what an implementer must honour) is documented there.

## Making a change

Judgement calls no check can decide. Read them before you write and again before you hand back.

- Before adding a constant, regex, formula or helper, search for one that already exists and reuse it. Before writing a loop or helper over a core type or a gem's objects, check for a built-in that does the job.
- Write only what this change uses: no hook, option or config entry for something that doesn't exist yet.
- When you branch on a value a library defines (an RBS type, a parser node), handle every variant, or send it to the documented "unsupported" result.
- Rescue only the failures you expect, by naming their classes; anything else propagates. Never `rescue StandardError` or a bare `rescue` to keep a contract.
- Don't add a fallback (`|| {}`, `&.`, a default) for a case no real input reaches; use `fetch` so a broken assumption fails loudly.
- Docs describe the code as it is: when behaviour changes, make every sentence about it in the README and guides match. What changed and how to upgrade go in the PR title and body, never in a README, guide or comment. A breaking change gets a `!` in its title and a `BREAKING CHANGE:` footer saying what users must do.
- When a review finds a bug, fix its class: search for the same shape and test each instance.
- A follow-up you mention in a PR body is an issue you file before merging.
