# 🥷 abw — the AI bunshin workspace you can hand more to, the more you use it

[日本語](README.md) | English

[![tests](https://github.com/citruscosmos/abw/actions/workflows/tests.yml/badge.svg)](https://github.com/citruscosmos/abw/actions/workflows/tests.yml) [![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE) ![Platform: Linux | macOS](https://img.shields.io/badge/platform-Linux%20%7C%20macOS-blue) ![Harness: Claude Code | OpenCode | Codex | Antigravity](https://img.shields.io/badge/harness-Claude%20Code%20%7C%20OpenCode%20%7C%20Codex%20%7C%20Antigravity-8A2BE2)

**a**i-**b**unshin-**w**orkspace. Like the ninja art of *bunshin* (making copies of yourself), abw sets up an AI that acts in your place, one for each piece of work. Every time you hand over a job, the range your bunshin can carry on its own grows.

> 🥷 → 🥷🥷🥷　Work you used to carry alone goes to your bunshin.

You ask the harness you use (Claude Code, OpenCode, Codex, Antigravity) in plain words to carry out a piece of work — development, research, analysis, writing (called a "work" below). The background, the decisions and the progress stay in the work folder, so you can stop at any time and pick up where you left off, from another PC (Linux / macOS) or another harness.

> 🌐 **Language**: the rules, the skills and the output of the scripts are written in Japanese. The agent reads them and works with you in the language you choose ([details](#-the-language-of-a-work)), so you do not need to read Japanese to use abw. This README is kept in both languages.

| 📚 Contents | |
| --- | --- |
| 🚀 **Start** | [What abw aims for](#-what-abw-aims-for) · [How to use it](#-how-to-use-it-by-prompt) · [First setup (for agents)](#-for-agents-first-setup) · [Approval on first open](#-approval-on-first-open) |
| 🏃 **Run** | [Retrospectives](#-retrospectives-the-loop-that-grows-autonomy-with-use) · [The list of works](#-the-list-of-works-which-work-is-waiting-for-what) · [Unattended runs](#-unattended-runs-making-progress-while-nobody-is-there) · [Environment knowledge](#-environment-knowledge-facts-kept-across-works) · [Environment memory](#-environment-memory-looking-up-the-past-when-works-grow-many) |
| 🔧 **Adapt** | [The language of a work](#-the-language-of-a-work) · [The model of a work](#-the-model-of-a-work) · [Kinds of work and quality criteria](#-kinds-of-work-and-quality-criteria) · [Adding roles and skills](#-adding-roles-and-skills) |
| 🔍 **Look closer** | [Layout](#-layout) · [How abw deals with harnesses](#-how-abw-deals-with-harnesses) · [What a work contains](#-what-a-work-contains) · [Reference: skills and commands](#-reference-skills-and-commands) · [Tests](#-tests) |
| 🔐 **Use it safely** | [Handling secrets](#-handling-secrets) · [License and responsibility](#-license-and-responsibility) |

## 🎯 What abw aims for

| | |
| --- | --- |
| 🌱 **More autonomy with use** | The more work you do together with the AI, the wider the range it carries on its own. In the end the AI carries everything out by itself. |
| 🧅 **Two tiers** | What works in every environment goes into abw and the `common` role. What belongs to one environment goes into a role added to that environment's clone. |
| 🔄 **Stop and continue** | The information of a work (background, premises, inputs and outputs, progress) lives in the work folder. You can stop and resume freely, and switch the harness as the situation asks (supported now: Claude Code, OpenCode, Codex and Antigravity). |
| 🎓 **High criteria, free methods** | Every kind of work, from development (requirements and design, implementation, verification, operations) through research, planning and documents to the practical work of a company (money and records, rules and procedures, dealing with people), has quality criteria. How to do it is not fixed: the more capable agents become, the more a fixed method holds them back. |

Changes to abw are judged against these four.

- The same problem is first prevented by a mechanism (script, hook, template). Next it is stated as a quality criterion. Adding a rule comes last.
- A rule says what must hold, not how to do it. What everyone has to share for stop, resume and switching to work (where state lives, the folder layout, the handling of secrets) is fixed as a convention.
- Rules that a mechanism now covers, and rules no longer needed, are removed.

## 💬 How to use it (by prompt)

abw is not something you use by learning commands. **You ask the harness you use, in words**, and the agent carries it out, asking what it needs to confirm. This holds from making your own environment, through creating works, to daily operation.

Any harness abw supports will do. The same words work in each.

| Harness | Support |
| --- | --- |
| Claude Code | ✅ Supported |
| OpenCode (2.0 or later) | ✅ Supported |
| Codex | ✅ Supported (unattended runs where Codex's sandbox works) |
| Antigravity | ✅ Supported (unattended runs are not) |

> [!NOTE]
> So far, abw has been checked and used for day-to-day work mostly on Claude Code. OpenCode, Codex and Antigravity are implemented and have passed basic checks, but have little track record in real use yet. If something does not work, please open an issue.

To see which harnesses are supported and which are on this PC, ask "show me the supported harnesses" in the environment folder (`scripts/ws harness`). How abw treats a harness is in [How abw deals with harnesses](#-how-abw-deals-with-harnesses).

The whole flow has three tiers. abw itself is not kept on your PC. You make your own environment straight from abw, and create roles and works inside it.

```
abw (this repository; the foundation; not kept on your PC)
  └─ your environment (your own private repository, based on abw)        … made in 1
       ├─ roles (rules and skills per kind of work, under roles/)          … the first one made in 1
       └─ works (one independent repository per work, under workspaces/)  … made in 2
```

The boxes below are prompts you can paste as they are. Replace only what is inside `〈 〉`.

### 0. What you need

- A supported harness (signed in)
- A GitHub account (your environment and works are kept as private repositories)

The agent checks the other tools (git, gh, gitleaks, pre-commit, python3 and so on) and tells you what is missing.

### 1. Make your environment and its first role

> [!WARNING]
> **Do not use GitHub's Fork button.** A fork of a public repository is public: your list of works, your roles and your environment knowledge would be open to everyone. The request below makes a separate private repository.

Start the harness in the folder where you want to keep things (for example `~/dev`) and ask:

```
Make a work environment of my own, based on the repository below. Name it 〈abw-xx〉.
As its first role, also make a role for works that 〈write proposals and quotes for clients〉.
Follow "For agents: first setup" in README.en.md.
https://github.com/citruscosmos/abw
```

The agent checks that the tools are there, confirms the repository name, its visibility (private by default), the location and the language of the environment (Japanese by default; [the language of a work](#-the-language-of-a-work)), and the name of the first role, the works it is for and any rules to put in from the start (none is fine), and then makes the environment and the role. If a tool is missing, it tells you how to install it. The finished environment is connected like this:

| Remote | Points to | Used for |
| --- | --- | --- |
| `origin` | a private repository on your GitHub account (`〈abw-xx〉`) | saving changes to your environment |
| `upstream` | abw | taking in updates; set so that it cannot be pushed to |

You do not change abw. Rules and skills of your own go into your environment ([how upstream and environments are divided](#how-upstream-and-environments-are-divided)).

**About the first role**: a new environment has only the `common` role, which applies to every work (and `example`, a sample of how to write one). So one role that fits the kind of work you want to hand over is made together with the environment (`roles/<name>/`; [Adding roles and skills](#-adding-roles-and-skills)). It may start out nearly empty.

Roles are attached when a work is created. With a role attached, the rules and skills that a retrospective finds (so that you need not be asked next time) can be kept in that role, and they apply from the next work with the same role. Without a role, they can only go into `common`, which applies to every work, or stay with that one work. Facts useful across works are kept apart from roles, in the environment knowledge ([Environment knowledge](#-environment-knowledge-facts-kept-across-works)). When a new kind of work comes up, ask in the environment folder: "Please make a role for this environment. It is for works that 〈…〉." (the table in 4).

To keep environments apart by kind of work or by organisation, ask the same with another name. You can make as many environments as you like.

**From here on, reopen the harness in the folder of the environment you made** (the agent tells you which folder at the end).

### 2. Create a work

Start the harness in the environment folder and ask:

```
I want to start a new work: 〈write a proposal for a client〉.
```

The agent confirms the name of the work, the roles to attach (the one made in 1, or others), the harness to use and whether to make a private repository on GitHub, and then creates the work folder (`workspaces/YYYY-MM-DD_<name>/`) (`ws-new` skill). If you wish, it starts a session for that work on the spot and gives you a URL to open it from outside.

### 3. Carry the work forward

Open the harness in the work folder and say what you want done. At the start of a session the state of the work, the decisions so far and the instructions of its roles are passed in automatically, so you do not have to explain again where you left off.

```
〈The client's requirements are in the documents I put in input/. Start with a draft outline.〉
```

| What you want | What to say, for example | What happens |
| --- | --- | --- |
| Pick up where you left off | "Please continue." | Goes on from "次にやること" (what to do next) in `.ai/status.md` |
| Stop for today | "That's all for today." | Updates the state and the log, commits and pushes (`session-end`) |
| Keep going while you are away | "Carry on unattended from here." | Writes down what remains and starts an unattended run as the continuation of this conversation (`run-unattended`; Claude Code only; [unattended runs](#-unattended-runs-making-progress-while-nobody-is-there)) |
| Finish the work | "This work is complete." | Checks that the completion conditions hold and leaves the state behind. Closing is asked for in the environment folder (4) |

The agent writes what needs your answer under "ユーザー待ち" (waiting for the user) in `.ai/status.md` and goes ahead with whatever does not depend on the answer. What you have answered once stays in `.ai/decisions.md` and is not asked again.

### 4. Operate the environment

Open the harness in the environment folder and ask. At the start of a session, what to do now (a retrospective that is due, works waiting for your answer, updates upstream) is shown automatically.

| What you want | What to say, for example | What happens |
| --- | --- | --- |
| See the overall picture | "Show me the list of works." | Tells you the state of each open work, what waits for you, and works that have stopped. When you answer, it delivers the answer to that work (`ws-list`) |
| Make progress while nobody is there | "Run 〈work〉 unattended." | Carries that work forward until nothing is left to do (`ws-run`; Claude Code only) |
| Allow more in unattended runs | "Allow push in unattended runs of 〈work〉." | Adds the permission to the environment's role (`ws-run`) |
| Close a work | "〈work〉 is complete. Please close it." | Checks for anything left undone and closes it (`ws-close`) |
| Look back | "Please run a retrospective." | Picks up where a person had to step in and sorts it into roles, knowledge and upstream, so that it is not asked next time (`ws-retro`) |
| Keep going after the PC restarts | "Open the sessions I had open again whenever the PC restarts." | Sets this PC up to start the harness sessions that were open on it again at startup, going on with the conversations they had open: those of the works, and also those in the environment's folder or any other (`ws-sessions`) |
| Continue on another PC | "Fetch the works I don't have here." "Bring all works up to date." | Clones works, brings them up to date (`ws-clone`, `ws-pull`) |
| Rename, tidy up | "Rename 〈work〉 to 〈new name〉." "Remove 〈work〉 from this PC." | `ws-rename`, `ws-remove` |
| Take in updates of abw | "Take in the updates from upstream." | Takes them in and does what is needed on the side of the environment, the PC and existing works (`ws-update`, [MIGRATION.md](MIGRATION.md)) |
| Add a role | "Please make a role for this environment. It is for works that 〈write internal research reports〉, with the rule 〈deliverables always come as PDF too〉." | Creates `roles/<name>/` ([adding roles and skills](#-adding-roles-and-skills)) |
| Use a skill made in a work elsewhere | "Promote the 〈skill〉 skill of 〈work〉 to the 〈role〉 role." | `ws-promote` |
| Check consistency | "Check that nothing is wrong with the environment." | `ws-check` |

To start using your environment on another PC, start the harness on that PC and ask:

```
The repository below is my environment, based on abw. Follow "For agents: first setup" in README.en.md, make it usable on this PC, and fetch the works I don't have here.
〈URL of your environment's repository〉
```

## 🤖 For agents: first setup

This section is for the agent asked by the prompts above. It states the state to reach. You were asked for one of two things:

- **Make a new environment**: you were given the URL of abw and asked to make an environment for the user.
- **Make an existing environment usable on this PC**: you were given the URL of the user's own environment.

**Before you start, this holds**

- These tools work. For any that is missing, tell the user how to install it on that PC and wait for the user to do so (do not install on your own).
  - git, bash (works with the 3.2 that ships with macOS)
  - gitleaks 8.21 or later (required to detect secrets and to mask conversation records)
  - pre-commit
  - python3 (required to save and mask conversation records, for the hooks and for the retrospective)
  - jq (optional; python3 stands in when it is missing)
  - gh (signed in, per `gh auth status`; used to make repositories for environments and works on GitHub)
  - tmux (optional; for starting a work's session on the spot)
  - OpenCode 2.0 or later, if OpenCode is used (the work plugin does not run on 1.x)
- The folder for the environment does not exist yet.

**A new environment is done when**

- The only thing on the PC is the environment folder under the name the user chose. No clone of abw itself remains.
- The environment carries the history of abw (so updates can be taken in later).
- `origin` is a repository of that name made on the user's GitHub account (visibility as the user decided; private by default), and `main` is pushed.
- `upstream` is abw and is set so that it cannot be pushed to.
- The language of the environment is the one the user decided (`scripts/ws language`; when it is not Japanese, the change is committed and pushed).
- The first role (for the kind of work the user asked for) is in `roles/<name>/`, committed and pushed. If the user decided to leave it for later, none is made and the user has been told so.
- `pre-commit install` has been run in that folder, and `scripts/ws check` returns OK.
- The user has been told: the URL of the repository made, the environment folder, the tools that were missing, the role made, and what to do next (reopen the harness in that folder and create a work).

What to confirm and the steps are in `.claude/skills/personalize-workspace/SKILL.md` of abw.

**An existing environment is usable on this PC when**

- The environment is cloned, `pre-commit install` has been run in its folder, and `scripts/ws check` returns OK.
- `upstream` is abw and is set so that it cannot be pushed to (a clone does not carry it; if the upstream URL is unknown, ask the user).
- Works that are not on this PC have been fetched (`scripts/ws clone`). The "PC" items of [MIGRATION.md](MIGRATION.md) are done.
- The user has been told: the environment folder, the tools that were missing, and what to do next.

**Do not**

- Change abw itself or push to abw. Works, and roles and skills of one environment, are made inside the user's environment.
- Make a repository on GitHub, push, or do anything else that reaches outside before confirming the name and the visibility with the user.

OpenCode 2 reads a work's `AGENTS.md` and the `instructions` of `opencode.json` and does not read `CLAUDE.md`, so `OPENCODE_DISABLE_CLAUDE_CODE_PROMPT`, recommended for 1.x, is not needed. Do not set `OPENCODE_DISABLE_CLAUDE_CODE` (the skills in `.claude/skills/` would no longer be read).

## 🧱 Layout

There are two layers.

- This repository (the template): shared instructions, skills and plugins (`roles/`), the template of a work (`templates/project/`), the management script (`scripts/ws`), and the list of works (`workspaces.txt`)
- Each work: an **independent git repository** (not a submodule) under `workspaces/YYYY-MM-DD_<name>/`. What is inside `workspaces/` is not tracked by this repository (the works can also be kept elsewhere, as folders of another repository: "Keeping the works elsewhere")

Settings in the home directory (`~/.claude` and the like) are not used. Everything a work needs is reached through **relative symbolic links** that `scripts/ws` makes inside the work.

```
roles/
  common/        shared by all works (instructions.md, skills/, plugins/, references/)
                 instructions.md has three parts: how to proceed, quality criteria, conventions
                 references/quality/<kind>.md hold the quality criteria per kind of work
                 harness/<name>/ holds what differs per harness (settings placed in a work, hooks, unattended runs, reading saved conversations)
  <role>/        roles per industry or field (example is a sample)
  skills-catalog.md
scripts/ws
templates/project/
templates/home/   the check at a commit put in another repository for the works inside it (--in-repo)
retro/           records of retrospectives (YYYY-MM-DD.md; made in each environment's clone)
knowledge/       environment knowledge (facts kept across works; pages are made in each environment's clone)
MIGRATION.md     what to do on the side of the environment, the PC and existing works after taking in upstream
workspaces.txt
ws.conf          the settings of this environment (the language and the models of works made from now on, whether the memory is used)
workspaces/
```

### How upstream and environments are divided

This repository is the foundation of work environments (upstream). An environment is a private repository under another name that carries upstream's history and takes in upstream's updates as needed. To avoid conflicts:

- `roles/common/` and `templates/project/` are updated upstream and not edited in an environment
- Rules and skills of one environment go into `roles/<your role name>/`
- The lines of works in `workspaces.txt`, the records in `retro/` and the pages in `knowledge/` live only in the environment (they do not go upstream)
- Changes to `templates/project/` do not reach existing works by themselves. What a work needs is written in `MIGRATION.md` (added in the same PR as the upstream change)
- Files both sides change are merged so that both stay: `ws.conf` (the values are the environment's), `roles/skills-catalog.md` and `.gitleaks.toml` (the lines of both)

What to do on the side of the environment, the PC and existing works after taking in an update is collected in [MIGRATION.md](MIGRATION.md), in the form "when this holds, do that". The conditions are judged from the present state, so asking any number of times gives the same result.

### Keeping the works elsewhere (works inside another repository)

For a setup where a business system keeps the works in a repository of each business and uses the roles, scripts and templates from an environment that is only read. Not needed in ordinary use.

- **`WS_HOME=<place>`**: puts the place of the works (`workspaces/` and `workspaces.txt`) somewhere other than the environment. The roles, scripts, templates, `knowledge/`, `retro/` and `ws.conf` are the environment's. The links of a work (`.roles/`, `.knowledge`) become relative links from that place to the environment. When it is not set, the works are in the environment as before. What runs from inside a work of such a place (the hooks of a session) finds the place without `WS_HOME` (a place with `workspaces.txt` and no `scripts/ws`).
- **`scripts/ws new <name> <role> --in-repo`**: makes the work a folder of the repository that holds `workspaces.txt` (no repository per work). Its URL column in `workspaces.txt` is `.`. The work's folder and its line in `workspaces.txt` are committed together, and nothing else (for the first such work, also the check at commit time below).
  - Unattended runs, the list, links, closing and saving transcripts work on the work's folder only (commits, uncommitted changes, the "no longer moving" check). The lock and the last output are per work: `.git/ws-run.<folder>.lock` and `.last`.
  - A session is told at its start to keep git to the folder (`git add -- .`, `git commit -m … -- .`).
  - The check at commit time is that repository's (the work's `.pre-commit-config.yaml` is not used). When that repository has no `.pre-commit-config.yaml`, abw's gitleaks check (`templates/home/.pre-commit-config.yaml`) and a copy of the environment's `.gitleaks.toml` are put there, committed with the work, and `pre-commit install` is run. The allowlist is the `.gitleaks.toml` at the top of that repository. When a configuration is already there without gitleaks, it is not rewritten; the lines to add are shown. `ws check` reports when there is no gitleaks check, and when the clone has no hook (after cloning it on another PC or in a container, run `pre-commit install` there).
  - Before and after an unattended session, that repository's `.pre-commit-config.yaml`, `.gitattributes`, git configuration and hooks are compared too.
  - `ws pull` and `ws clone` leave such works alone (taking in the repository brings them). After `ws remove` or `ws rename`, commit in that repository.

## 🔌 How abw deals with harnesses

abw is not a tool that wraps a harness and presents it as something else. It places in the work folder the settings each harness officially reads (instructions, skills, hooks) and then uses the harness as it is.

- It starts the CLI you installed, unchanged.
- It does not read credentials (tokens, auth files, keyrings).
- It does not switch accounts.
- Where the provider of a harness restricts a way of using it by kind of plan, abw does not support that way of using it.

Which plan allows which use is decided by the provider of the harness. In particular, running a harness with nobody present ([unattended runs](#-unattended-runs-making-progress-while-nobody-is-there)) is not always permitted on plans for individuals. Check the terms of your own plan before you use it.

What differs per harness is collected in `roles/common/harness/<name>/`; `scripts/ws` and the shared scripts do not know the name of any harness. What adding a harness must satisfy is in [roles/common/harness/README.md](roles/common/harness/README.md).

## 🔁 Retrospectives (the loop that grows autonomy with use)

This turns what a person had to step in for (answering a question, correcting, having something redone) into something that is not asked next time. So that it runs without anyone remembering, the trigger is mechanical at all three levels.

| Level | Trigger | What happens |
| --- | --- | --- |
| On the spot | An answer, instruction or permission from the user; something the agent notices | One line is written under "未整理" (unsorted) in the work's `.ai/decisions.md`. It is read from the next session on, and the same thing is not asked |
| Session | The end of a session (`session-end`) | What was missed is added, and what belongs only to this work moves to "この作業だけ" (this work only) |
| Environment | A work was closed, five or more unsorted records across all works, or twenty or more sessions since the last retrospective | At the end of `ws new` / `ws pull` / `ws close` and at the start of a session in this repository, a notice says a retrospective is due. At the start of a session in a work folder, the notice uses the conditions other than the session count (counting sessions reads the conversation records of all works, too heavy for every session start). The `ws-retro` skill sorts the records into the work, the environment's roles, the environment's knowledge and upstream issues |

- `scripts/ws retro` takes only the user's turns out of the conversation records (`roles/common/plugins/user-turns`). Interventions in sessions that ended without `session-end` are picked up from here too.
- The number of user turns per session is shown by month. It is a rough measure of whether autonomy is growing (the turns include the first request, so it is only a guide).
- Records of retrospectives go in `retro/YYYY-MM-DD.md`. The "材料の時刻:" (time of the material; the UTC time `ws retro` prints) written in the newest record is "the last retrospective". A record without that line counts as the end of its day.
- "Since the last retrospective" is decided by the time of each turn. For a conversation started before a retrospective and continued after it (`--continue` and the like), only the turns after the retrospective count. A turn without a time counts as the end of the day in the record's file name.
- The thresholds can be changed with `WS_RETRO_AFTER` (default 5) and `WS_RETRO_SESSIONS` (default 20). `0` turns that condition off.
- When the "未整理" (unsorted) section of one work reaches `WS_UNSORTED_MAX` entries (default 30; `0` turns this off), the start of that work's sessions and `scripts/ws status` say so. The section is read in every session, so it is kept to what still applies: one-time permissions that were used, for example, are removed.
- The trigger for taking in upstream updates appears in the same place. In an environment with an `upstream` remote, it shows how many commits `upstream/main` is ahead.
- When this repository is opened in Claude Code, the SessionStart hook in `.claude/settings.json` runs `scripts/ws status`.

## 📋 The list of works (which work is waiting for what)

This lets you see the whole picture without opening works one by one, however many there are. The state lives in each work's `.ai/status.md` and in git, not inside a conversation (session). The list is built from there, so it looks the same whether or not a session has ended and whichever harness was used.

- Each work writes what it is waiting for from the user — an answer, a decision, an action — under "ユーザー待ち" (waiting for the user) in `.ai/status.md` (what is needed, and how it goes on meanwhile). While waiting, it goes ahead with whatever does not depend on the answer.
- `scripts/ws list` lists the works that are open and present on this PC. Works waiting for the user come first. It looks at the local state (progress made on another PC shows after `scripts/ws pull`).
- "ユーザー待ち" is picked up whether written as bullets, numbers or plain text. A line that says only "なし" (none) or the like is not counted.
- While a long job runs (training, evaluation, a batch run and so on), it is written under "動いている処理" (running jobs) in `.ai/status.md`: what, where, how to check it, and when it is expected to end. The list shows it, marks those past their expected end (`YYYY-MM-DD HH:MM`; a date alone means the end of that day), and `scripts/ws status` reports how many there are.
- Those jobs are started and watched with `.roles/common/plugins/job`, on this PC or on another one over ssh. The job runs apart from the session and leaves its exit code in a file. The watch (`job wait`) ends, and so tells the agent, when the job ended, failed, has not changed its log for a while (30 minutes by default), is gone without an exit code, or cannot be reached. A lost watch can be started again without touching the job; the start of the next session asks for it. An unattended run cannot use it unless it is added to what is allowed.
- A work that still has an entry under "作業中" (in progress) and no commit for `WS_STALLED_DAYS` or more (default 2 days; `0` turns it off) is shown as stalled (the end-of-session steps were missed, or it stopped midway).
- `scripts/ws status` reports, in one line, the number of works waiting for the user and of stalled works when there are any (at the start of a session in this repository, and at the end of `ws new` / `ws pull` / `ws close`). It is not shown at the start of a session in a work folder.
- When you ask for "the list of works" in this repository, the `ws-list` skill sums up the situation and delivers the answers it receives to "未整理" in that work's `.ai/decisions.md`. The next session opened in that work goes on without asking again.

## 🌙 Unattended runs (making progress while nobody is there)

The state of a work lives outside the conversation (`.ai/status.md`, `.ai/decisions.md`, git), and what needs an answer has a place of its own, "ユーザー待ち". So you can give instructions, leave, and look at the result in the list when you come back.

```bash
scripts/ws run 2026-01-15_sample                          # carry out "次にやること" until nothing is left
scripts/ws run 2026-01-15_sample "fix the typos in the estimate"   # hand over a request
scripts/ws run 2026-01-15_sample --from <session id>      # go on as the continuation of the conversation where you gave instructions
scripts/ws run 2026-01-15_sample --max 2 -- --model claude-haiku-5-5   # change the number of sessions; what follows -- goes to claude
```

- **Instruct first, then leave.** Give instructions in the work's session and ask to "carry on unattended"; the `run-unattended` skill writes the remaining work into `.ai/status.md` and starts an unattended run as the continuation of that conversation (`--from`). The unattended session keeps the instructions it received in the conversation. When no conversation is carried over (cron and the like), the request and the work's files (`status.md`, `decisions.md`, `AGENTS.md`) are all that gets across.
- **It goes on until nothing is left to do.** After each session it looks at "次にやること" (what to do next); if something remains, it starts the next session as the continuation of the same conversation. It stops when nothing remains, when no progress was made (no new commit), when a session did not finish properly, or at the session limit (default 5; `--max` or `WS_RUN_MAX`).
- The session is told that nobody is there to answer. It does not ask; it writes the question under "ユーザー待ち" and goes ahead with whatever does not depend on the answer.
- The harness is chosen with `--harness` or `WS_HARNESS` (default `claude`). `scripts/ws harness` shows which harnesses can be used for unattended runs (Claude Code, Codex and OpenCode for now). "What an unattended session may do" below describes Claude Code. OpenCode follows the same idea, with what is allowed passed as OpenCode's own permission rules ([roles/common/harness/opencode/README.md](roles/common/harness/opencode/README.md)). Codex works differently: every command of the session runs inside its sandbox, and the run itself commits and pushes. On a PC where the sandbox does not start, the run does not begin and shows how to change the OS setting ([roles/common/harness/codex/README.md](roles/common/harness/codex/README.md)). The work's hooks (state and role instructions at the start, write protection, saving the conversation record) run just as in a session with a person present.
- At the end it shows why it stopped, the report of the last session, the operations that were refused, and what waits for the user (the same is kept in the work's `.git/ws-run.last`). It adds one line per session to the work's `.ai/runs.tsv` (time, result, turns, cost, seconds, refused operations, reason for stopping) and commits it. A run that stopped with work left also appears in `scripts/ws list`.
- It does not start in a closed work, a work with an entry under "作業中", or a work where another unattended run is going. If the end-of-session steps did not finish and an entry stays under "作業中", the next run does not start either until a person has checked and removed the entry.
- No cost limit is set. When you need one, pass it to `claude`, as in `-- --max-budget-usd 2`.

### What an unattended session may do

| Action | Unattended session |
| --- | --- |
| Read (inside and outside the work folder, the web) | Allowed |
| Create and change files inside the work folder (Write, Edit), move and delete them (`work-files`) | Allowed (except "what it cannot change" below) |
| Commit inside the work folder, take in from the remote | Allowed (listed in `roles/common/unattended.allow`) |
| Change files outside the work folder, push, run programs, use MCP tools | **Not allowed.** Only what was written in an `unattended.allow` beforehand |

- What is allowed is written in a role's `unattended.allow` (`roles/<role>/unattended.allow`). A work is allowed the sum of those of its roles. The one in `roles/common` is upstream's default; what an environment adds goes into the environment's role.

  ```
  # this command only
  run git push
  # commands that start like this
  run npm test *
  # changes to files in this place, outside the work folder
  write ~/dev/some-repo
  # a tool of the harness
  tool mcp__jira__getJiraIssue
  ```

- Lines that let anything through (`run *`, a line with `*` in the middle, `write /`, the whole home directory, a place that contains this environment, `tool Bash` and the like) have no effect and are reported at run time and by `scripts/ws check`.
- **Settings are passed from outside the work folder.** The hooks are taken directly from this environment's `roles/common`, and no settings file is read (neither the user's own `~/.claude/settings.json` nor the work's `.claude/settings.json`). Operations allowed in a session with a person present do not carry over to unattended sessions. Only the model set for the work is read by the run and passed on ([The model of a work](#-the-model-of-a-work)).
- **What it cannot change.** An unattended session cannot change what decides what is allowed and what runs by itself: `.claude/`, `.git/`, `.roles/`, `.knowledge/`, `.opencode/`, `opencode.json`, `.mcp.json`, `.gitattributes`, `.gitmodules`, `.pre-commit-config.yaml`, `.husky/`, `.gitleaksignore`, `.ai/runs.tsv`, `.ai/sessions/.skip`, and existing files in `input/`. These are compared before and after each session, and the run stops as an error if any changed.
- Shell commands that change files (`mkdir`, `cp`, `mv`, `rm`, `sed -i`, `git mv`, `git rm` and so on) are refused unless listed. Moving and deleting are done with `.roles/common/plugins/work-files` (which handles only regular files in places that may be written).
- Arguments that lift the limits (`--permission-mode`, `--settings`, `--allowedTools`, `--add-dir`, `--dangerously-skip-permissions` and so on) cannot be passed after `--`.
- Whether a refused operation is allowed from next time is the user's decision. What was refused stays in the output of `ws run` and in `.ai/runs.tsv`.
- **The permissions are a fence against straying, not containment.**
  - Reading is not restricted, so an unattended session can read whatever can be read on this PC. It can also use the web, so what it read leaving in a URL cannot be prevented. Keep this in mind when running unattended a work that reads received files or text from the web.
  - If you allow commands that run files of the work folder (tests, scripts), the session can run what it wrote itself.
  - `git commit *` also lets `--no-verify` through, so the check for secrets at commit time can be skipped. Keep this in mind when you allow push.

### Running on a schedule

What starts the run is left to things outside abw (cron, systemd timers and so on). A cron example:

```
# at 2 a.m. on weekdays; output goes to a log outside the environment
0 2 * * 1-5  cd ~/my-workspace && scripts/ws run 2026-01-15_sample >> ~/ws-run.log 2>&1
```

This assumes that `claude`, `git`, and the `gitleaks` and `pre-commit` used at commit time are on the PATH and that Claude Code is signed in (cron's PATH is short; set it at the top of the crontab if needed). The exit code is 0 only when the run ended with nothing left to do. To stop it (`timeout` and the like), send TERM to `ws`; the running session stops too, and a record is kept.

### Calling it from another program

Options for when another program, such as a business system, calls `ws run`.

```
scripts/ws run 2026-01-15_sample "read this document" --only --timeout 1800 --recover --json
```

- `--only`: does the request alone, in one session. What was already in "次にやること" is left untouched (what the request brings up is added).
- `--timeout <seconds>` (`WS_RUN_TIMEOUT`): a session that runs longer is stopped and recorded in `.ai/runs.tsv` as out of time.
- `--recover`: a "作業中" entry and uncommitted changes left by an earlier run that stopped partway are put away (committed as they are) before starting. Without it, the run does not start, as before.
- `--json`: prints the result as one line of JSON on stdout (everything else goes to stderr): why it stopped (`done`, `still`, `limit`, `timeout`, `unfinished`, `error`; `not_started` with the reason when it did not start), the number of sessions and the session ID, total turns, cost and seconds, the refused operations, the last report, "ユーザー待ち" and "次にやること", what was put away, whether the record was committed, whether it was pushed, and the commit it ended at. It works without jq or python3.

## 🧠 Environment knowledge (facts kept across works)

A place for what was learned in a work (about the target systems, tools, counterparts and fields; the causes of stumbles and their fixes; ways that worked), so that the next work can use it without finding it out again. Role instructions are "what to follow every time" and are read every time; knowledge is "facts needed only when relevant" and is read when needed.

| Layer | Place | Written | Read |
| --- | --- | --- | --- |
| Records | the work's `.ai/sessions/` (conversation records), `.ai/log/` | automatically, at the end of a session | in retrospectives, when the course of events is needed |
| Notes | "未整理" in the work's `.ai/decisions.md` | on the spot | every session of that work |
| Knowledge | the environment's `knowledge/<topic>.md` | in retrospectives | in a related work, when needed |
| Read every time | role instructions, `AGENTS.md`, the list of knowledge (names and descriptions) | in retrospectives | every session |

- A work reads it as `.knowledge/` (a link made by `ws link`). At the start of a session, the list of page names and their `description` is shown (`work-state start`).
- When the list exceeds `WS_KNOWLEDGE_BYTES` (default 3000 bytes; `0` hides it), only names are shown, and when the names do not fit either, only the number of pages. In the Claude Code hook, the role instructions go in first and what remains is the limit.
- It cannot be changed from inside a work (the hook and the plugin refuse). A work writes to "未整理", and the retrospective brings it into the pages. Having a single writer prevents contradictions and duplicates.
- The form of a page is in [knowledge/README.md](knowledge/README.md); what a page must satisfy is under "知識" (knowledge) in the quality criteria (the source can be traced, confirmed facts and guesses are kept apart, what the user decided is not rewritten by guesswork, what is out of date is removed).

## 🗃️ Environment memory (looking up the past when works grow many)

It gathers what works decided, did and found out as single records in one place, so that a session of any work can look them up. **It is off by default.** The tool is [abw-memory](https://github.com/citruscosmos/abw-memory); the data is a private repository of your own, apart from the environment.

- **It fits** when there are so many works that you want to take some off your PC, or when the originals are spread over work folders, GitHub and other places.
- **It does not fit** when the works are at hand and few. Compared with 17 works (about 4 MB of Markdown), an agent that read the folders directly was more accurate. Start with environment knowledge (the section above), and turn to this when that is not enough.

**To start**, ask "I want to use the memory" in the environment's folder. The `ws-memory` skill asks which works to bring in and sets it up. It needs [uv](https://docs.astral.sh/uv/).

| What | Command | When |
| --- | --- | --- |
| Use it, stop using it | `scripts/ws memory on` / `off` | once, at first |
| Bring in | `scripts/ws memory import [<work folder>]` | at the end of a session, when a work is closed or removed from the PC (that work only), in a retrospective (all) |
| Look up | `.roles/common/plugins/memory search "<question>"` and others | by the agent, before asking you or finding something out again |

- **What goes in**: of the works named in the memory's `sources.toml`, the files `AGENTS.md` and `.ai/decisions.md`, `.ai/log/`, and the documents under `input/`, `work/` and `output/`; and the environment knowledge (not when `WS_HOME` keeps the works elsewhere). Conversation records do not. A work that is not named there does not go in even when asked for by name.
- **Who can look it up**: every work of this environment. Leave a work that must not mix out of `sources.toml`.
- **A session of a work only reads.** The memory is written by importing alone, without an LLM. What was imported is checked with gitleaks, then committed and pushed. When something looks like a secret, the whole import is taken back. Nothing is pushed to a remote found to be readable by anyone.
- **Network**: the tool (a fixed version) comes from GitHub and PyPI, the search models from Hugging Face at the first search. Records and questions are not sent.
- **Harnesses**: looking up is an ordinary command, the same in every harness. Codex, however, stops writing outside the work folder and the network (the tool and the index need them): with you present it needs your approval to run outside the sandbox, and in an unattended run it cannot look things up. To use it through MCP, register `.roles/common/plugins/memory mcp` as an MCP server in the harness of the work (read only).
- **It is made for Japanese records**: the search models are for Japanese, and other languages have not been checked.
- **Renaming a work** makes it another work to the memory: the records under the old name stay, and it comes in again under the new one.

## 🌐 The language of a work

Each work has a language the agent uses. The default is Japanese.

- **How it is set**: the environment's default is `language` in `ws.conf` (changed with `scripts/ws language <language>`; the agent confirms it when the environment is made). When a work is created, that value (or `scripts/ws new … --language <language>`) is written to the work's `.ai/language`. By prompt, "create a work to be carried out in 〈English〉" is enough.
- **Which languages**: there is no fixed list. Write the name of the language as it is (`English`, `Español`, `Deutsch` and so on). The scripts do not interpret the name; they hand it to the agent.
- **What is in that language**: the agent's replies and the records of the work (`.ai/status.md`, `.ai/decisions.md`, `.ai/log/`, the text of `AGENTS.md`). Headings and the word for "none" are written in that language too. In a session opened in the environment folder, the agent replies in the environment's language and writes the records of retrospectives (`retro/`) and the environment knowledge (`knowledge/`) in it.
- **What stays in Japanese**: the rules, the skills and the output of `scripts/ws`. The agent reads them and tells you in the language of the work.
- **How the scripts read the records**: the headings of the records carry a mark that does not depend on the language (`## 次にやること <!-- ws:next -->`). The scripts find a section by its mark, so `## Next steps <!-- ws:next -->` and `## Siguiente tarea <!-- ws:next -->` read the same. "Nothing here" is an empty section or a line that is all in parentheses (`- (none)`, `- (ninguno)`).
- **Existing works**: a heading without a mark is read by its Japanese name. `scripts/ws link` puts the marks on the Japanese headings.

## 🧩 The model of a work

You can set, per harness, which model new conversations start with. Without it they start with the model in your own settings of the harness.

- **How it is set**: write the environment's default in `ws.conf`, as in `model.claude=opus`. For one work only, `scripts/ws new … --model claude=opus`. By prompt, "start the works I make from now on with Opus in Claude Code" is enough.
- **Names**: written the way the harness writes them. `opus` and `sonnet` in Claude Code are aliases for a recent model of that family, so there is nothing to rewrite when a new one comes out.

| Harness | Where it is written (in the work) | Example |
| --- | --- | --- |
| Claude Code | `model` in `.claude/settings.json` | `model.claude=opus` |
| Codex | `model` in `.codex/config.toml` (read once the work folder is trusted) | `model.codex=<model>` |
| OpenCode | `model` in `opencode.json` | `model.opencode=<provider>/<model>` |
| Antigravity | Cannot be set per work. Set it in `agy` itself (`/model`) or with `--model` when starting | - |

- **It applies to new conversations**: a conversation you go on with keeps its model. To change it, use `/model` in that conversation.
- **Unattended runs**: a run that starts a new conversation uses the work's model too (`scripts/ws run … -- --model <model>` goes before it).
- **Existing works**: they do not change by themselves. `roles/common/harness/<harness>/model <work folder> <model>` writes it (without a model, it shows the current one).

## 🏅 Kinds of work and quality criteria

How an agent works is not fixed; what the result must satisfy is given to it as quality criteria. The criteria common to every work are in the common rules, and the criteria per kind of work are one file per kind in `roles/common/references/quality/`.

| Kind | Works it applies to |
| --- | --- |
| 調査・分析 (research and analysis) | Finding an answer, aggregating and comparing data, evaluating a model |
| 方針・計画 (strategy and planning) | Weighing a strategy or policy; business plans, budgets, schedules, estimates |
| 要求・設計 (requirements and design) | Deciding what to build and how |
| 実装・構築 (implementation) | Making or changing software, automation, settings, spreadsheets and tools |
| 検証・レビュー (verification and review) | Testing, reviewing deliverables and documents, reconciling and checking records |
| 運用 (operations) | Keeping things running, releases and migrations, fixing incidents, managing accounts and devices |
| 文書・連絡 (documents and communication) | Proposals, reports and materials; mail, notices and other text that goes out |
| お金と記録の実務 (money and records) | Bookkeeping, invoicing and payments, payroll calculation, monthly and year-end materials, ledgers |
| 決まりと手続きの実務 (rules and procedures) | Contracts, legal, labor, tax and government filings, internal rules |
| 相手のある実務 (dealing with people) | Sales and quotes, customer support, hiring and HR, dealing with suppliers |
| エージェントへの指示 (instructions to agents) | Making or changing rules, skills and prompts |
| 知識 (knowledge) | Writing or fixing facts kept across works |

- **Kinds are decided per work**: the agent writes the kinds that apply (one or more) in "作業の種類" of the work's `AGENTS.md`. While it is empty, the session is told so at the start, with the list of kinds.
- **The criteria arrive at the start**: the criteria of the work's kinds are passed in full at the start of each session (up to `WS_QUALITY_CHARS` characters, default 1,600; what does not fit is named by file). Whether to open a file is not left to the agent.
- **How coarse they are**: abw's kinds stay coarse enough to fit every environment. Criteria specific to a country's systems, a trade, internal rules or a type of deliverable are added in a role of the environment (`roles/<role>/references/quality/<name>.md`). Written in the same form, they can be chosen as kinds in the same way. They grow through retrospectives, and those that do not help are removed.
- **Criteria, not restrictions**: criteria are for the agent to judge and meet by itself. What must always be stopped (where not to write, what an unattended run may do) is not put in criteria but in mechanisms such as hooks and scripts.

## 📂 What a work contains

- `AGENTS.md`: the instructions of the work (purpose and completion conditions, target repositories, rules of this work only). The `ws:roles` block at the top is rewritten by `ws link` (the rest is free to edit). `CLAUDE.md` only loads `@AGENTS.md`
- `input/`: information from outside that the work is made from (files a person placed, material received in chat, material the AI looked up and saved; the AI may only add, and cannot change or delete once placed) / `work/`: what the AI is in the middle of making / `output/`: finished products only (the whole work is under git, so overwriting is fine; always commit after writing so changes are tracked; for separate versions use another name such as `YYYY-MM-DD_<content>_v2`)
- `.ai/decisions.md`: what the user entrusted and what the user decided. It is loaded from `AGENTS.md` and `opencode.json`, and the agent does not ask the same thing twice. An answer is added to "未整理" on the spot (so are observations likely to help other works), and the retrospective either keeps it under "この作業だけ" or moves it to the environment's role, the environment's knowledge or abw itself. For existing works, `ws link` creates it
- `repos/`: where clones of the repositories this work changes are kept (outside git; in existing works, add `repos/` to `.gitignore` or use `work/tmp/`)
- `.ai/status.md`: the present state. `.ai/log/`: the work log. `.ai/sessions/`: conversation records (`_<id>.jsonl.gz`). Before saving, attachments such as images and PDFs (long base64) are replaced with `REMOVED:base64:<length>` and secrets with `REDACTED:<rule name>`, and the record is compressed with gzip. Above 20 MiB before compression it is split by line into `_<id>.part01.jsonl.gz`, `.part02…` (reading them in order with `zcat` restores it; only the end is appended to, so earlier parts do not change when saved again and the repository does not swell)
- `.knowledge/`: a link to the environment's knowledge (`knowledge/`). Read only
- `.claude/settings.json`: hooks (checking the state at the start, saving the conversation record, protecting `input/` (adding is allowed, changing existing files is refused), protecting `.knowledge/`, a reminder of what is left undone)
- `.codex/hooks.json`: the hooks for Codex (checking the state and passing the role instructions at the start, refusing changes to input/ and `.knowledge/` made with `apply_patch`, saving the conversation record and a reminder of what is left undone at the end of a turn). `.agents/skills/`: where Codex reads skills from (links to the skills of the roles and of the work)
- `.agents/hooks.json`: the hooks for Antigravity (they do what the ones for Codex do). `.agent/skills/`: the skill pointers Antigravity reads (real files that carry the name and the description and say where the text is; made by `ws link`)
- `.opencode/plugins/workspace.ts`: the equivalent protection for OpenCode 2 (write / edit / patch; in either harness, changes made by shell commands cannot be stopped) and saving of the conversation record (saved at the end of every turn, on failure and on interruption; older messages summarised by compaction are carried over from the previous save). For automatic runs such as `opencode run`, close standard input (`</dev/null`)

The "state at the start" and "what is left undone" that the hooks pass are found by `roles/common/plugins/work-state`. In a harness without hooks, the `session-start` / `session-end` skills call the same script, so what is checked is the same in every harness.

- `work-state start`: the branch, the difference from the remote, uncommitted changes, changes to or deletions of files that were in `input/`, the state of the target repositories (clones and submodules inside the work folder), what to do in the environment (the output of `scripts/ws status --no-fetch`), `.ai/status.md`, and the list of environment knowledge (also shown by `work-state knowledge`).
- `work-state stop`: shows only what is left undone. Uncommitted changes (not limited to `output/`), commits that are on no remote (including the target repositories), changes to or deletions of files that were in `input/`, and `.ai/status.md` being five or more commits old (changed with `WS_STATUS_STALE_COMMITS`; `0` turns it off).
- Not counted: `.ai/sessions/` (conversation records are saved after the last commit too), moves of submodule pointers, and the clones inside the work folder themselves. A change to `.ai/status.md` alone does not stop the turn.

The start hook also passes the text of the role instructions (`.roles/<role>/instructions.md`), because Claude Code does not load with `@` a file whose real location is outside the work folder (the links to roles point to `roles/` of this repository). A hook can pass up to 10,000 characters at a time, so to stay within 9,000 characters (changed with `WS_CONTEXT_CHARS`) the instructions go in first and the state of the work gets what is left. When `.ai/status.md` does not fit in that, only its first lines that fit are passed, and the agent reads the rest itself first. With Claude Code, instructions that do not fit are passed as a continuation, in up to two more texts (the limit of 10,000 characters is per hook). Instructions that still do not fit (such as a single one over 8,800 characters), and those that do not fit with another harness, are passed as a file name in place of the text, and the agent reads them itself first. OpenCode loads them from `instructions` in `opencode.json`, so the hook is not involved.

The Stop hook returns a reminder when something is left undone, so Claude may go on for one extra turn (`stop_hook_active` prevents an endless loop). The same holds for Codex and Antigravity. No end-of-turn notice is built in for OpenCode, so the check is made inside the `session-end` skill.

## 🔑 Approval on first open

When a work folder is opened for the first time in Claude Code or OpenCode, you may be asked to approve running the hooks (`.claude/settings.json`) and plugins. Approve after checking what they are (the scripts under `.roles/common/harness/` and `.roles/common/plugins/`). In Codex, trust the work folder and then check and approve the hooks of the work (`.codex/hooks.json`) one by one in `/hooks` ([roles/common/harness/codex/README.md](roles/common/harness/codex/README.md)). In Antigravity, the hooks (`.agents/hooks.json`) run once the work folder is trusted ([roles/common/harness/antigravity/README.md](roles/common/harness/antigravity/README.md)). Without approval, the protection and recording by hooks do not run. So that Claude Code does not ask each time it reads inside `.roles/` or `.knowledge/`, `scripts/ws link` adds the environment's `roles/` and `knowledge/` to the work's `.claude/settings.local.json` (git-ignored; the paths are this PC's) as places it may read, with rules that deny changing them.

### How to tell that it works

- When the first reply of a session opened in a work folder starts with `[common 読込済]` ("loaded"; and `[<role> 読込済]` for each role), the rules have arrived.
- When it does not, the hooks are mostly not approved or the folder is not trusted. Give the approval above and open the session again.
- If that does not help, ask in the environment folder: "Check that the environment has no problems" (`scripts/ws check`). For broken links: "Make the links of the works again" (`scripts/ws link --all`).

## 🔐 Handling secrets

- Real keys and passwords are not written into files; use `.env` (outside git) or a password manager
- gitleaks runs at commit time (`gitleaks git --pre-commit --staged --redact`). `.gitleaks.toml` is shared by all works; allowances for false positives are added there. A work finds it as `.roles/common/../../.gitleaks.toml`, so works in a `WS_HOME` place use the same one
- Before a conversation record is saved, `roles/common/plugins/strip-attachments` removes attachments and `roles/common/plugins/redact` replaces secrets with `REDACTED:<rule name>`. When gitleaks cannot be used, the record is not saved. Saved records are compressed, so gitleaks at commit time does not inspect their contents (the masking before saving is the only defence). Text read from `input/` stays in the conversation record
- When a conversation is saved again, what was masked in the earlier save (on disk and committed) stays masked (`roles/common/plugins/keep-masks`; also values replaced with `REDACTED` by hand). For a conversation the user decided not to keep, a line with its id in `.ai/sessions/.skip` means no harness saves it and it is not material for a retrospective
- In Claude Code, a session kept open for days is saved again at the end of a turn once `WS_SAVE_INTERVAL` seconds (default 1800; `0` turns it off) have passed since the last save (the other harnesses save at the end of every turn)
- Claude Code's save runs apart from the hook, so that the hook's time limit does not cut it off (a large conversation takes tens of seconds to save). How far each conversation was saved is noted in the work's `.git/ws-save/`. `ws close`, `ws retro` and `ws run` first finish what is behind, for conversations whose original is still on this PC, and say so when they cannot

## 📖 Reference: skills and commands

When you ask by prompt, the agent uses the skills and commands below. Running them yourself gives the same result.

### Skills of the environment

They are in `.claude/skills/` at the top of the repository and are used in sessions opened in the environment folder. `ws-new` also asks which harness to use. For OpenCode it starts the TUI in tmux. Whether it can be opened from outside is asked separately; if you agree, it shows a link to connect with `opencode pair --remote` (the PC's OpenCode server can then be reached from the internet, for your other works too; to stop, run `opencode service set remote false`). For Claude Code it asks whether to start in tmux, and if so starts it with `--remote-control` and shows the URL.

| Skill | What it does |
| --- | --- |
| `personalize-workspace` | Makes an environment of your own from abw (first setup) |
| `ws-new` / `ws-clone` / `ws-link` / `ws-pull` / `ws-promote` / `ws-check` | Guided runs of the `scripts/ws` commands of the same names |
| `ws-close` / `ws-rename` / `ws-remove` | Close or reopen a work, rename it, remove it from this PC |
| `ws-list` | The list of open works. Reports what waits for the user and which works have stalled, and delivers the user's answers to each work |
| `ws-run` | Unattended runs. Carries a work forward with nobody present until nothing is left to do. Adds what unattended sessions may do, as the user decides |
| `ws-sessions` | After the PC was restarted, opens the harness sessions that were open on this PC again, going on with the conversations they had open. Sets up or removes doing so automatically at startup |
| `ws-update` | Takes in updates from upstream (abw itself) and does what is needed on the side of the environment, the PC and existing works |
| `ws-memory` | Starts using the environment's memory, brings records in, looks after it, stops using it |
| `ws-retro` | Retrospective. Picks up each work's records and the points where a person stepped in, and sorts them into the work, the environment's roles, the environment's knowledge and upstream |

In sessions opened in a work folder, the skills of its roles are used (`roles/skills-catalog.md`; the common role has `session-start`, `session-end` and `run-unattended`).

### ws commands

| Command | What it does |
| --- | --- |
| `scripts/ws new <name> <role>[,<role>...] [--remote \| --in-repo] [--language <language>] [--model <harness>=<model>]...` | Creates a work. `--language` sets the language of the work, `--model` the model its conversations start with (the values in `ws.conf` when left out). `name` is lowercase letters, digits and hyphens (with a target system or phase, `<system>-p<phase number>-<content>`). `--remote` makes a private repository with gh and pushes. `--in-repo` makes it a folder of the repository that holds `workspaces.txt` ("Keeping the works elsewhere") |
| `scripts/ws clone [<folder>]` | Clones works that are in `workspaces.txt` but not on this PC, and makes their links |
| `scripts/ws link <folder> \| --all` | (`--all`: every open work on this machine) Regenerates the symbolic links (roles, skills, plugins, environment knowledge) and the role entries in AGENTS.md / opencode.json, and places the files a harness keeps in a work where they are missing (the same result however many times it runs) |
| `scripts/ws pull` | `git pull --ff-only` in every work (works with uncommitted changes are skipped and listed) |
| `scripts/ws promote <folder> <skill> <role>` | Promotes a skill of one work to `roles/<role>/skills/` |
| `scripts/ws check` | Checks skill definitions, duplicates, catalog entries, broken links (only links that git tracks or would track; places under `.gitignore` are not looked at), `workspaces.txt`, and the form of knowledge pages (name and `description`) |
| `scripts/ws close <folder> [--force]` | Closes a work (records the date in the fourth column of `workspaces.txt`). Does not close while something is left undone (uncommitted changes, items left under "次にやること" and the like, processes running in the work folder). Says so when the records point into a temporary place. Ends the tmux sessions of that work, commits the remaining conversation records and pushes |
| `scripts/ws reopen <folder>` | Reopens a closed work |
| `scripts/ws rename <folder> <new-name> [--remote]` | Renames a work (the date stays). Fixes the folder, the line in `workspaces.txt` and the links. `--remote` also renames the remote repository with gh |
| `scripts/ws remove <folder> [--forget] [--force]` | Removes the work folder from this PC. Does not remove it while something exists only in this environment. The line in `workspaces.txt` stays (`--forget` removes the line too). The remote is not deleted |
| `scripts/ws list` | Shows the works that are open and on this PC. Per work: the present state, what waits for the user, what to do next, entries under "作業中", days since the last commit, and the number of uncommitted changes. Works waiting for the user come first |
| `scripts/ws run <folder> ["request"] [--only] [--from <session id>] [--max <n>] [--timeout <seconds>] [--recover] [--json] [--harness <name>] [-- <args>]` | Carries a work forward with nobody present (the harness is chosen with `--harness`; default `claude`). Continues sessions until nothing is left to do (up to 5). `--from` starts as the continuation of the conversation where instructions were given. It may read, change things inside the work folder, and do what its roles' `unattended.allow` lists. Each session is recorded in `.ai/runs.tsv`. For another program calling it: `--only`, `--timeout`, `--recover`, `--json` ("Calling it from another program") |
| `scripts/ws sessions [save\|restore\|autostart on\|off]` | Records the harness sessions that are open on this PC, with their folder and conversation (`save`; also those outside the works and outside tmux, but not unattended runs), and after the PC was restarted starts the recorded ones that are not running again in tmux, going on with the same conversation (`restore`). `autostart on` makes this PC run `restore` a minute after it starts and `save` every 5 minutes (systemd user units, or cron where there are none). Without arguments: the record, and whether each is running |
| `scripts/ws language [<language>]` | Shows the language of this environment. With a name, sets it (used for works made from then on) |
| `scripts/ws memory [on [<folder>] \| off \| import [<work folder>\|.] [--status] \| amem <argument>...]` | The memory of the environment. Without an argument: whether it is used, where it is, how many records. `on` / `off` start and stop using it, `import` brings in what is new, commits and pushes, `amem` runs the tool as it is |
| `scripts/ws harness` | Shows the supported harnesses: name, whether it is on this PC and its version, and whether unattended runs can use it |
| `scripts/ws status [--no-fetch]` | Shows what to do in this environment (nothing when there is nothing): a retrospective that is due, the number of works waiting for the user or stalled, updates upstream |
| `scripts/ws retro [<folder>]` | Shows the material for a retrospective: the unsorted records of each work, the number of sessions and user turns since the last retrospective, the trend by month, what unattended runs were stopped from doing, the number of knowledge pages and the size of their list. With `<folder>`, the user's turns in that work |

The `common` role always applies. `workspaces.txt` has the form `folder<TAB>URL<TAB>roles`, and `ws new` appends to it. The URL of a work without a remote is `-`. A closed work has the closing date in the fourth column.

### What happens when a work ends

- **Close** (`ws close`): records the closing date on a work that has reached its purpose. It does not close while uncommitted changes or unpushed commits remain. On closing, it also ends the tmux sessions started for that work (`ws-<name>-claude` and the like), and commits and pushes up to the conversation record the harness saved on exit. A closed work triggers a retrospective and is left out of `ws clone` (all). When a session starts in it, a notice says the work is closed.
- **Rename** (`ws rename`): fixes the folder, the line in `workspaces.txt` and the links together. In another environment, running the same command after taking in `workspaces.txt` changes only the folder name.
- **Remove** (`ws remove`): removes the folder from this PC. If there is no remote, or there are uncommitted changes, unpushed commits, stashes or unsorted records, it shows the reason and does not remove (the target repositories are checked the same way). `--force` skips this check. The tmux sessions of that work are ended too.
- `ws check` warns about folders that are not in `workspaces.txt` and about lines with neither a folder nor a remote. The former is settled with `ws rename` or `ws remove`, the latter with `ws remove <folder> --forget`.

## 🧰 Adding roles and skills

1. Make `roles/<role>/` (copy `roles/example`). At the top of `instructions.md`, put the instruction to write `[<role> 読込済]` (loaded)
2. A skill is `roles/<role>/skills/<name>/SKILL.md` (with `name` and `description` in the frontmatter)
3. Add it to `roles/skills-catalog.md`
4. If works with that role should be allowed something in unattended runs (`scripts/ws run`), write it in `roles/<role>/unattended.allow`
5. Check that `scripts/ws check` passes, and run `scripts/ws link --all` so that the works get it

## 🧪 Tests

```bash
bash tests/run.sh
```

`gitleaks` is replaced with a stub for the tests, so neither gitleaks nor the network is needed.

## 📄 License and responsibility

MIT License ([LICENSE](LICENSE)). This repository is provided as is, without warranty of any kind. The author is not liable for any malfunction or damage arising from its use.

- The roles, knowledge and works you add to an environment made from abw are yours. What comes from abw stays under the MIT License; keep [LICENSE](LICENSE) with it when you distribute it.
- Claude Code, Codex, Antigravity, OpenCode, GitHub and other names belong to their owners. abw is a personal project, not affiliated with or endorsed by any of them.
- Report security problems as [SECURITY.md](SECURITY.md) says.

In abw, agents run commands, change files, commit and push by themselves. Unattended runs keep going while nobody is watching. What to hand over, how far, and how to check the results is for the person using it to decide and to take on.

### What to watch out for

The points below are the main examples of what to be careful about. They are not a list that makes things safe once followed. Depending on the environment, the information handled and how much is handed over, there is more to watch. Understand what can happen and judge for your own situation.

**Keep information from getting out**

- Keep the repositories of the environment and of the works private (abw's steps create them private). Managing who can see them is yours, including not switching them to public later and checking, before adding a collaborator, that the content may be seen.
- A work's repository holds not only files but also the transcripts (`.ai/sessions/`). What you write in the chat, the contents of files the agent read, and the output of commands are kept too. Do not write secret values in the chat, and do not have them displayed.
- The masking of transcripts and the gitleaks checks find only values that match a detection rule. A password that is an ordinary word, a value in a format used only in your organization, credentials in a URL (`https://user:pass@…`) or the value of `Authorization: Bearer …` may stay as it is.
- If the harness allows it, the agent can search and fetch from the web and send to external services. Choose what it reads with in mind that it may get out.

**Decide what the agents may do**

- The harness's permissions (modes that go on without asking, allowed commands) and `unattended.allow` for unattended runs: the wider they are, the more happens without a person checking. Allow only what is needed.
- Check the agents' changes before using them or letting them out, above all pushes and merges in target repositories, production environments, operations that cost money, and deletions that cannot be undone.
- After an unattended run, check what was done (the commits, `scripts/ws list`, the operations that were stopped).

**Know where what runs comes from**

- After you take in updates from upstream, abw's scripts and hooks run on your PC (also in the tests that follow). When in doubt, ask "show me what would change" before taking them in.
- When you clone and open a work someone else made, its settings (the checks at a commit, the harness's settings) may run. Use only works you control.
- Files you receive and text on the web can carry instructions meant for the agent. An unattended session can also write `AGENTS.md` and `.ai/decisions.md`, so an instruction that ends up there affects the next sessions too.

**Do not rely too much on the safeguards**

- abw has safeguards such as hooks that limit writes (`input/` add-only, `.knowledge/` and the roles not changed from a work, no writes outside the work folder in unattended runs) and checks for secrets. They are aids that reduce accidents, not a complete defense.
- The hooks look at the harness's tools that write files. Changes made by shell commands are governed by the harness's permission settings. The allow lists of unattended runs are not a confinement like an OS sandbox either (for example, they cannot stop information that can be read from being sent to the web).
- The safeguards rely on how the harness's hooks and settings behave. An update of the harness can change that and make them stop working. They have been checked mostly with Claude Code; the other harnesses have little track record.

**Terms and costs**

- Follow the terms of the harness used (Claude Code and others) and of the services behind it. What they cost is also borne by the person using it.
