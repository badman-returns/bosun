# bosun

bosun is my personal setup for a fleet of Claude Code agents. It runs on top of
[firstmate](https://github.com/kunchenguid/firstmate). You talk to one agent, the first mate.
The first mate splits the work into tasks and gives each task to a worker in its own clean copy of
the repo. Each change goes through a review gate, and you get a pull request with evidence.

bosun solves the problems that I found when I ran this fleet every day on more than one Claude
account. Agents spent tokens when they polled status commands in a loop. Workers started their own
sub-agents. Every task ran on the most expensive model. One account ran out of quota while the other
account had room. bosun adds the scripts, hooks, dispatch rules and standing rules that stop these
problems, and the docs that tell you when to use the fleet and when to work directly.

## Credit

bosun is a personal setup on top of **firstmate** by Kun Chen
(<https://github.com/kunchenguid/firstmate>, MIT licence). bosun does not contain firstmate's code.
Install firstmate from its own repo. firstmate keeps its own licence. The licence of this repo
(see [LICENSE](LICENSE)) covers only the content of this repo.

The prompt in `share/bp/correct.md` is adapted from the `correct` skill of **pstack** by Lauren Tan
(<https://github.com/cursor/plugins>, folder `pstack`, MIT licence). Its notice is in
[share/bp/LICENSE-pstack](share/bp/LICENSE-pstack).

## What is in the repo

| Folder or file | What it holds |
|---|---|
| `bin/fm` | Starts a first mate on a Claude account, with a named session and its own home. |
| `bin/claude-acct` | Picks the account with the most quota left, and shows the use of every account. |
| `bin/claude-nm` | The `claude` binary for the no-mistakes gate. It puts each new gate session on the account with the most room. |
| `bin/wt` | Lists the worktrees of a project and shows the changes of one worktree as a pull-request page. It only reads. |
| `share/wt/review.html` | The page template that `wt` uses. It has a VS Code look, in light and dark. |
| `bin/gn` | Starts a gnhf overnight loop with caps on iterations, tokens and the wait for a rate limit. It does not start when every account is near its weekly limit. |
| `bin/bp` | Runs backpass in a repo on the account that owns that repo, so each account learns only from its own sessions. With `BP_LESSON_MODE=correct`, it also turns each lesson into a proposed ship task for a check (see "Lessons as checks" below). |
| `share/bp/correct.md` | The prompt for `bp` in lesson mode `correct`. It is adapted from the pstack `correct` skill. `share/bp/LICENSE-pstack` holds its MIT notice. |
| `test/bp.test.sh` | The tests for `bp`. Run `bash test/bp.test.sh`. They use stub `backpass` and `claude` programs, so they read no sessions and spend no tokens. |
| `bin/lavish-axi-session-hook` | A SessionStart hook for Lavish users. It lists only the Lavish sessions that wait for you, so the hook output stays under the 10,000-character limit. |
| `test/lavish-session-hook.test.sh` | The tests for `lavish-axi-session-hook`. They use a stub `lavish-axi`. |
| `gnhf/config.example.yml` | The gnhf config. It sends each loop step through `claude-nm` on Sonnet. |
| `hooks/agent-poll-guard` | A PreToolUse hook. It stops an agent that polls a status command in a loop. |
| `hooks/crew-tool-guard` | A PreToolUse hook. It stops a worker that tries to start sub-agents or workflows. |
| `hooks/settings.example.json` | The hook wiring to merge into the `settings.json` of each account. |
| `statusline/statusline-command.sh` | The status line. It shows the branch, the model, the context use and the quota of every account. It also writes the quota file that `claude-acct` reads. |
| `firstmate/crew-dispatch.example.json` | Dispatch rules. They give each task a model and an effort level. |
| `firstmate/brief-include.example.md` | Standing rules that go into the brief of every worker. |
| `firstmate/stow-guard.example` | The stow guard setting. It asks the first mate to /stow before a compaction, so you can restart it. |
| `agent-instructions.example.md` | An example of global agent preferences, for `~/.agents/AGENTS.md`. |
| `docs/setup.md` | The setup blueprint: the system diagram, the decisions, a prompt for your Claude, the install steps and the checks. |
| `docs/workflow.md` | How I use the fleet: when to use it, a day of work, where knowledge lives, proof, and lessons. |
| `docs/diagrams/` | The diagrams. Each `.py` file makes one `.svg` and one `.excalidraw` file. |

## How it works

**One first mate per session.** `fm <account> <session>` starts a first mate. Each session name gets
its own firstmate home under `$BOSUN_FM_SESSIONS/<name>`, because two first mates cannot share one
home. If the name matches a project, the session works only on that project and takes over the
queued tasks of that project from the main task list. A name that matches no project gets all
projects. The same name always brings back the same session, on any account. The account decides
only which quota pays.

`fm <account> <session> --subagents` lets that one first mate start harness sub-agents. Use it
when the work is not on a registered project, for example a browser task with no git repo, because
firstmate cannot make a worker worktree there. It sets `FM_ALLOW_SUBAGENT=1` for that session only.

**A worktree per worker.** firstmate gives each worker its own worktree, so tasks that run at the
same time never touch the same files. Workers build from what is on GitHub, not from your local
folder. Push first. `wt` lets you look at the changes of a worker before the pull request exists,
and it never writes to the worktree.

**Dispatch rules pick the model and the effort.** `crew-dispatch.example.json` has three rules. A
mechanical edit with no judgement runs on Sonnet at low effort. Simple work with a full
specification runs on Sonnet at medium effort. Work that needs judgement (architecture, security,
data migrations, a bug with an unknown cause) runs on Opus at high effort. The default is Sonnet at
high effort. The first mate itself runs on Opus with a 160k compact window, and no session gets the
1M window.

**Stow, then restart, before a compaction.** A compaction leaves the first mate at 85k to 110k
tokens, so it compacts again after about 15 model calls. A fresh first mate starts near 60k. So
bosun turns on firstmate's stow guard at 100k tokens (`firstmate/stow-guard.example`). The guard asks
the first mate to run /stow. The first mate then tells you it is ready, and you restart it with the
same `fm` command. `fm` links the setting into every session home.

**Hooks stop polling and sub-agents.** Each turn re-reads the whole context, so a turn that only
waits is expensive. `agent-poll-guard` counts status calls by class in a 10-minute window and blocks
a loop around a status command at once. It tells the agent the one blocking command to use instead
(`no-mistakes axi run`, `gh pr checks <pr> --watch` or `gh run watch`). `crew-tool-guard` blocks the
Agent, Task, Workflow, TaskCreate and SendMessage tools in every session whose working directory is
in a crew worktree. Direct sessions keep these tools. Both hooks block with exit code 2 and give the
reason.

**Lessons as checks (opt-in).** `bp` runs backpass, which reads your recent sessions in a repo and
proposes lessons as prose for AGENTS.md. An agent can skip prose. `BP_LESSON_MODE=correct` adds one
step after a full pass. Claude reads the proposal and puts each lesson on the ladder of the pstack
`correct` skill: architecture first, then a type, then a lint whose error names the fix, then a test
or hook, and prose last. For each lesson, it names the session or commit that shows the mistake and
writes a proposed ship task. The task asks for proof that the new check fails on that past mistake.
`bp` shows the rung for each lesson and writes the tasks to `.backpass/correct.md`. It files no
task, it edits no file in the repo, and it refuses `bp <repo> apply`, so it never writes AGENTS.md.
The default is `prose`: `bp` then runs backpass exactly as before. To go back, unset
`BP_LESSON_MODE` or set it to `prose`.

**Quota-aware account choice.** The status line of each session writes the live rate limits of its
account to `<config dir>/.quota-cache.json`. `claude-acct pick` reads these files and prints the
account with the most room. It skips an account at 97% or more of its 7-day limit. A reading older
than 45 minutes counts as unknown. `fm auto <session>` uses `claude-acct pick`. `claude-nm` does the
same for every new session of the review gate. A resumed session stays on the account that holds
it.

## Install

[docs/setup.md](docs/setup.md) is the blueprint of the whole setup. It has the system diagram, the
decisions to make, a prompt that you give to your own Claude, the install steps, the env vars and
the checks.

## Diagrams

The sources are in `docs/diagrams/`. To change a diagram, edit its `.py` file and run
`python3 <file>.py` in that folder. You can open each `.excalidraw` file at <https://excalidraw.com>.

![The whole system](docs/diagrams/0-the-whole-system.svg)

![A day of work](docs/diagrams/1-a-day-of-work.svg)

![Where knowledge lives](docs/diagrams/2-where-knowledge-lives.svg)

![Proof of done: before and now](docs/diagrams/3-proof-before-and-now.svg)

![Where the code lives](docs/diagrams/4-where-the-code-lives.svg)

## Related tools

- [watchkeeper](https://github.com/badman-returns/watchkeeper): a read-only viewer for the work of
  coding agents in every git worktree on your machine.
- [janus](https://github.com/badman-returns/janus): my earlier delivery workflow, a Claude Code plugin
  with orchestrated agents, approval gates and proof of done. bosun replaces it. `docs/workflow.md`
  tells why.
- [claude-kit](https://github.com/badman-returns/claude-kit): a toolkit of shared skills and plugins,
  and a bootstrap that links them into every Claude account.

## Licence

MIT. See [LICENSE](LICENSE). firstmate keeps its own licence.
