# Documentation index

Open the one file that answers your question; do not read the whole README.

| Question | File |
|---|---|
| Where is the code for X, and what does it call? | `docs/code-map.md` |
| Which web screens exist on iOS, which are planned, which are out of scope? | `docs/screens.md` |
| How do I install it on my iPhone, set the backend address, or fix a build error? | `docs/setup-and-run.md` |
| Why is it built this way (package and app, environments, no login)? | `docs/architecture.md` |
| What is done, and what is built next? (start a session here) | `docs/roadmap.md` |
| What about Android? | `docs/android-later.md` |
| What rules must code follow? | `.github/instructions/*.instructions.md` and `.github/skills/*/SKILL.md` |

## Keeping them current

| Change | Update |
|---|---|
| Screen, service, model or endpoint | `docs/code-map.md` and `docs/screens.md` |
| Commands, URLs, ports | `README.md` quick start |
| Setup or signing steps | `docs/setup-and-run.md` |
| Design decision | `docs/architecture.md` |

`bash scripts/check-docs.sh` (also run by the pipeline) checks the code map and the links.
