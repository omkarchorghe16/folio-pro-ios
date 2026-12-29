# folio-pro-ios — guide for Claude Code

`README.md` starts with a table of the URLs and commands. Read `docs/INDEX.md` to find the one file that answers a
question (`docs/code-map.md` maps the code to its files, services and endpoints); do not read the whole README.

## Rules

Before any code change, use the `swiftui-coding-standards` skill (`.claude/skills/swiftui-coding-standards/SKILL.md`). It loads the
project rules, which live in `.github/` and are shared with GitHub Copilot:

- `.github/copilot-instructions.md`: product context and the list of rule files.
- `.github/instructions/project.instructions.md`: rules for this repository only.
- `.github/instructions/*.instructions.md` (the rest) and `.github/skills/*/SKILL.md`: shared standards and workflows.

### Where to change a rule

- Rules for this repository only: edit `project.instructions.md` or `copilot-instructions.md` here.
- Shared rules and skills (every file that starts with a `Managed by dev-standards` comment) are copied from
  https://github.com/omkarchorghe16/dev-standards (cloned at `../dev-standards`) and listed in
  `.github/dev-standards.lock`. Do not edit those copies here: change them in `../dev-standards`, run `./sync.sh --all`
  there and commit the result in each repository. `../dev-standards/sync.sh --check .` reports drift.

## Commands

```bash
swift test --filter 'Portfolio|Holding'     # package tests of the changed code (macOS, no simulator); all: swift test
bash scripts/check-coverage.sh              # coverage gate (run swift test --enable-code-coverage first)
bash scripts/check-ios-compile.sh           # compile for iOS and type-check the app files (no simulator needed)
xcodegen                                    # generate FolioPro.xcodeproj from project.yml
bash scripts/check-docs.sh                  # docs match the code (also run by the pipeline)
```

## Safety with the live Dev backends

The Dev stack (`http://<mac>.local:8090`) holds the owner's real data. Use only **GET** calls to check it. Never send a
PUT, POST or DELETE to it from a script or a test without the owner asking; use the stub transport instead.

## Xcode

`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` selects Xcode for a command without `sudo xcode-select`.
The iOS platform (simulator, `xcodebuild -destination`) must be installed in Xcode before `xcodebuild` works; until
then use `scripts/check-ios-compile.sh`.
