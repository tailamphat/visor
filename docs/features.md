# Visor features

Visor lives in the MacBook notch. Closed, the two sides of the notch show small signs: an agent waiting for you, a limit running low, the song playing. Hover the notch to open it: a panel with a header of tabs (Agents, Usage, Music on the left; Clipboard, Plugins and the agents' badge on the right). The [README](../README.md) shows the featured ones; this page has every feature and its details. Visor is native Swift (AppKit + SwiftUI) with no web view; everything is event-driven, and looping animations run as Core Animation layers, so it uses ~0% CPU and ~50 MB at rest.

Every feature below uses the same labels, in the same order. A label is left out when it has nothing to say.

- **Works with**: which agents, tools or apps it supports.
- **What you see**: what shows in the notch.
- **How to use**: clicks and keys.
- **Settings**: switches that change it.
- **Good to know**: limits and edge cases.
- **How it works**: where the data comes from (each links to its section in [how-it-works.md](how-it-works.md)).

## Featured

What Visor is for, in three pillars, a trust line and six highlights. This block is the source: the README, the website and the first-launch welcome copy its wording word for word.

### Pillars

| Pillar | README | Website |
|---|---|---|
| Say yes from the notch | Allow, deny or always allow, with Return / A / Esc. | Approve a command without finding the terminal. |
| Every agent at a glance | Claude Code, Copilot, Codex, Gemini, OpenCode, Antigravity. | Six agent CLIs: who's working, who needs you, what each just did. |
| Know before you run out | Limits, pace and spend; time left in the closed notch. | Every plan's limits and your pace, with the time left in the closed notch. |

### Trust

- README: Stays on your Mac. No account, no AI inside, keys shown only by kind, ~0% CPU at rest.
- Website: Stays on your Mac | No account | No AI inside | Keys shown only by kind | ~0% CPU at rest | Open source
- Welcome: Stays on this Mac · no account · ~0% CPU

### Welcome

The first-launch welcome (shown once; every later launch shows the short hello). Its rows are the pillars, shortened to fit the notch; the trust line is the Welcome line above.

- Title: Hi, I'm Visor
- Sub: I'll open up here when your agents need you.

| Mark | Row | Line |
|---|---|---|
| ! | Say yes from here | Allow or deny with Return or Esc, no terminal hunt. |
| ✓ | Every agent at once | Hover me to see who works, who waits, what's done. |
| % | Before you run out | Limits and pace; time left shows here when it's close. |

- Button: Get started

### Highlights

| Highlight | README | Website title | Website | Entry |
|---|---|---|---|---|
| While you were away | one card on unlock | While you were away | Unlock and one card says who waits, who got stuck and what finished. | [While you were away](#while-you-were-away) |
| Stuck and clash | a peek before it costs you | Stuck and clash warnings | A peek when an agent repeats a failing call, or two edit one file. | [Stuck warning](#stuck-warning) |
| Limit handoff | who has room, and a note | Limit handoff | When Claude is nearly out, see who has room and copy a handoff note. | [Limit handoff](#limit-handoff) |
| Every token | six tools, one chart | Every token, counted | Six tools, one chart, by model and day. | [Tokens](#tokens) |
| Key spotted | a peek, named only by kind | Key spotted | A peek when something shaped like a key shows up in a prompt, a command or a file, named only by its kind. | [Key spotted](#key-spotted) |
| The Office | your sessions at work | The Office | Watch your sessions at work in a night studio, a hangar or a starship. | [Office](#office) |

### Keep it fresh

- Fixed slots: 3 pillars and 6 highlights, never more. A feature joins only by swapping one out, and the swap names which one leaves.
- One source: this block. The README, the website and the welcome copy its wording; `FeaturedTests` checks it against `Featured.swift`, and the release preflight checks the other surfaces.
- Every shipped feature gets an entry on this page in the same commit.

## Contents

- [Featured](#featured)
- [Agents](#agents): [Sessions](#sessions), [Mode pill](#mode-pill), [Model pill](#model-pill), [Cache clock](#cache-clock), [Subagents](#subagents), [Approvals](#approvals), [Questions](#questions), [Office](#office), [Turn summary](#turn-summary), [Clash warning](#clash-warning), [Stuck warning](#stuck-warning), [While you were away](#while-you-were-away), [Limit handoff](#limit-handoff), [Key spotted](#key-spotted), [Provider status](#provider-status), [MCP servers](#mcp-servers), [Harness X-ray](#harness-x-ray), [Tips](#tips)
- [Usage](#usage): [Limits](#limits), [Pace](#pace), [Spend](#spend), [Tokens](#tokens), [Connected accounts](#connected-accounts), [Release radar](#release-radar)
- [Everyday](#everyday): [Clipboard](#clipboard), [Music](#music), [Keep awake](#keep-awake), [Hello](#hello), [One look](#one-look)
- [Plugins](#plugins)
- [Closed notch signs](#closed-notch-signs)
- [Menu bar settings](#menu-bar-settings)

## Agents

### Sessions

See every running agent session and what it is doing right now.

<img src="assets/agents.png" width="496" alt="The Agents tab with three sessions">

- **Works with:** Claude Code, Copilot CLI, Antigravity CLI. Codex CLI, OpenCode and Gemini CLI show too, read-only.
- **What you see:** the Agents tab lists sessions grouped by agent, two to a row, with the current activity ("Bash: npm test", "Edit: Main.swift"), and which ones are waiting for you or have finished. Each Claude Code session has a ring around its icon showing how full its context window is; it turns amber with the percent from 80%, when the session is about to compact. Each Claude Code card also shows its cost so far at API prices (tokens for a model without a price). Small pills show the session's [mode](#mode-pill) and [model](#model-pill), and a finished card shows its [cache clock](#cache-clock).
- **How to use:** click a session to bring its app forward. Connect agents with **Connect your agents** in the notch, or under Agents in the menu bar menu.
- **Good to know:** transcripts don't say whether a session has the 200k or the 1M context window. Visor counts it as 1M once it goes past 200k, or when the `model` setting asks for `[1m]`. Sessions are saved and restored after a restart, minus agents whose process has exited. Codex CLI, OpenCode and Gemini CLI sessions come from their own files: no hooks and no approvals. They show while the agent runs in its folder, or for 30 minutes (working) or 10 minutes (finished) after the file last changed.
- **How it works:** agent hooks send events to a Unix socket owned by Visor. See [Claude Code](how-it-works.md#claude-code-hooks), [Copilot CLI](how-it-works.md#copilot-cli-hooks) and [Antigravity CLI](how-it-works.md#antigravity-cli-hooks) hooks. The context ring reads the last reply in the session's transcript. The cost reads only the new bytes of the session's transcript and its subagents' transcripts, after each hook event, and starts over if the transcript is rewritten. Codex, OpenCode and Gemini sessions are read from their files, see [Codex CLI, OpenCode and Gemini CLI](how-it-works.md#codex-cli-opencode-and-gemini-cli).

### Mode pill

See which Claude Code sessions run without asking you.

- **Works with:** Claude Code.
- **What you see:** a pill on the card's second line: violet "no asks" when permissions are off, "auto-edit" when it accepts edits by itself, "plan" in plan mode; nothing in the default mode. The first time a session runs with permissions off, the closed notch peeks for 6 s with a violet sign and "asks nothing", once per session (a restart does not repeat it).
- **Good to know:** display only: approvals never read the mode. When the card is tight, the host and then the agent's name give way first; a clash or Stuck warning and the cost come before the pill. The peek waits while the screen is locked, the notch is open or a one-time peek shows.
- **How it works:** the `permission_mode` field of the session's own hook events, latest wins. See [Claude Code hooks](how-it-works.md#claude-code-hooks).

### Model pill

See which model each session uses, and when it changes.

- **Works with:** Claude Code; Codex CLI (from its rollout's `turn_context.model`, per its docs, not a live run). Copilot CLI, Antigravity CLI, Gemini CLI and OpenCode show no model pill.
- **What you see:** a small pill with the session's model (opus, sonnet, haiku) beside the mode pill when it fits, as plain text in place of the agent's name when the pill does not, cut short or left out on a narrow card. The card's hover always names the model. If a session switches model, for example from Opus to Sonnet, the closed notch says so once ("opus → sonnet") and the hover keeps the earlier one ("Model: sonnet, was opus").
- **Good to know:** the model peek is the least urgent news: it waits behind approvals, other peeks, the open notch and a locked screen, and never repeats after a restart.
- **How it works:** the model of the session's latest reply, from the same transcript read as the cost. See [Session cost and stuck watch](how-it-works.md#session-cost-and-stuck-watch).

### Cache clock

See whether a finished Claude Code session's prompt cache is still warm, so you know what your next reply costs.

- **Works with:** Claude Code.
- **What you see:** a finished card gets one more line. Warm, in mint with a bar that drains: "Cache warm · about 3m left". Cold, in grey: "Cache cold · 142k · about $0.53"; hover shows the full sentence, "Cache cold · next reply re-reads 142k · about $0.53".
- **Good to know:** the cache lives 5 minutes, or 1 hour when the last reply wrote 1-hour cache. Shown only for a reply from this turn whose model has a price.
- **How it works:** the last reply in the session's transcript and the time it stopped; the cold cost is at the cache-write rate. See [Session cost and stuck watch](how-it-works.md#session-cost-and-stuck-watch).

### Subagents

See the helpers a Claude Code session starts, instead of a stream of their tools.

- **Works with:** Claude Code (full list), Copilot CLI (count only, from its task calls).
- **What you see:** the card says "Waiting on 3 helpers". A ⑂ button with the count (9+ past nine), or a click on that line, opens a trace under the cards: one row per helper, nested under the helper that started it, with a bar on a shared time axis coloured by state. Running bars grow. The critical path is outlined and named, failures are noted, and each row shows its cost. In the office, up to three small copies of the agent sit at its side while helpers run ("+n" past that); a helper that finishes hands over a sheet of paper and walks off. In the closed notch, Claude Code's mark carries a neutral count of running helpers (9+ past nine) and its hover adds "helpers 4 of 6 done". When a helper fails, the notch peeks for 6 s with a red "!" and "perf helper failed"; more failures in the same session add to that peek.
- **How to use:** click the ⑂ button, then a row to open its detail card: type, agent type, time, task, current tool, tool counts, context, cost, model, and what that helper started with (its own [Harness X-ray](#harness-x-ray) split).
- **Good to know:** Visor keeps at most 20 helpers per session (finished ones clear on your next prompt) and redraws the notch at most four times a second, so many helpers can't flood it. A helper finishing or being interrupted never peeks. The full trace is Claude Code only.
- **How it works:** the `SubagentStart` and `SubagentStop` hooks, the `agent_id` on a subagent's own tool events, and each helper's own transcript in the session's `subagents` folder for its stats.

### Approvals

Answer an agent's permission request from the notch instead of its terminal.

<img src="assets/approval.png" width="496" alt="An approval card for git push">

- **Works with:** Claude Code; Copilot CLI for commands, file changes and web fetches. Antigravity CLI always asks in its own terminal.
- **What you see:** the notch opens with who is asking (agent, project, app, task) and Allow / Deny / Always allow, naming the rule (for example `git push`). The closed notch shows an amber "!".
- **How to use:** click a button. With the pointer over the card, Return allows, A always allows and Esc denies; the notch takes the keyboard only then.
- **Settings:** **Approvals in the Notch** in the menu bar menu turns it off for every agent, so each asks in its own terminal. Agents still show in the notch.
- **Good to know:**
  - Visor holds a request for up to ~110 seconds. If you don't answer in that time, answer in the terminal, or interrupt the agent, the card closes and the terminal prompt takes over.
  - Copilot's hooks can't save rules, so **Always** is kept by Visor per project (`copilot-rules.json`), and later matching requests are allowed without a card.
  - Copilot asks the hook even for things it would allow itself (`--allow-all-tools`). Turn Approvals in the Notch off if that gets in the way.
  - If another app (for example Notchy) also registers a `PermissionRequest` hook, both will ask you. Use one at a time.
- **How it works:** [Approvals](how-it-works.md#approvals).

### Questions

Know when an agent asks you a multiple-choice question, and jump to it.

- **Works with:** Claude Code (`AskUserQuestion`).
- **What you see:** the closed notch shows a blue "?" and the app the agent runs in. The Agents tab says which project is asking and what about. The notch does not open by itself.
- **How to use:** click the session's row to bring its terminal forward, where the question waits.
- **Good to know:** Visor lets go of the request at once, so the terminal's own prompt answers the question. When it's answered, the notch shows a short "Answered" peek.

### Office

Watch your sessions as little people at work.

<img src="assets/office-studio.png" width="290" alt="Night Studio office"> <img src="assets/office-galaxy.png" width="290" alt="Galaxy office"> <img src="assets/office-starfleet.png" width="290" alt="Starfleet office">

- **Works with:** all connected agents.
- **What you see:** each tool is a table and each session a person at it, facing each other across it. They walk to the terminal to run commands, the bookshelf to read, the web kiosk to browse, your desk with a "!" or "?" when they need you, and the break corner when done, where they play: darts alone, or a game together that plays in rounds, the winner hopping with a "+1". Tables flow left to right in up to two rows, so any number of tools fits. A bar above the room sums up who is working and waiting.
- **How to use:** switch the Agents tab to the office with the list/office switch on its first line, or click the Agents tab again. Hover someone for what they're doing; click to bring their app forward. The palette button over the office picks a world.
- **Settings:** three worlds, each with a preview tile:
  - **Night Studio**: ping-pong on break.
  - **Galaxy**: Star Wars characters in a hangar, holochess on break.
  - **Starfleet**: Star Trek characters on a starship deck, poker night on break. A ring at each character's feet shows its agent.
- **Good to know:** drawn with Core Animation layers, so it costs nothing while the notch is closed.

### Turn summary

See what an agent did when it finishes.

<img src="assets/turn-summary.png" width="496" alt="A turn summary: files changed, lines, commands and tests">

- **Works with:** all connected agents.
- **What you see:** how long the turn took, files changed, lines added and removed, commands run and whether its tests passed.
- **How to use:** open the notch while the green check shows. **Open** brings the agent's app forward; **View diff** shows the changes.

### Clash warning

Catch two agents editing the same file.

- **What you see:** when two agents edit the same file within ten minutes, the notch peeks with both marks and "same file", and the Agents tab names the file until it goes quiet.

### Stuck warning

Catch an agent that keeps repeating the same failing call.

- **Works with:** hook agents (Claude Code, Copilot CLI, Antigravity CLI).
- **What you see:** the notch peeks once, and the Agents tab shows a "Stuck?" card.
- **How to use:** **Ignore** hides the card; **Open** brings the agent's app forward.
- **Good to know:** it fires when the same call fails 3 times in a row, or runs 4 times with no edit between and no success (Antigravity: 5 runs back to back). It clears by itself on a success, a different call, an edit, a new prompt, Stop, the session ending or the agent exiting. A 15 minute timeout is only a fallback.
- **How it works:** it counts hook tool events per session and subagent. Nothing is stored.

### While you were away

See what changed while you were away from the Mac.

- **Works with:** every agent Visor shows. Approvals, questions and Stuck warnings come from hook agents; finished turns from all of them.
- **What you see:** when you unlock the screen after 10 minutes or more and something changed, the closed notch peeks for 6 s with the top agent's mark, a count and "while you were away". The Agents tab shows one card, "While you were away · 42 min": who waits on you first (approvals, then questions), then Stuck warnings, then finished turns with their files and tests, each with how long ago.
- **How to use:** **Got it** dismisses the card; **Open** brings the top item's app forward and takes it off the list.
- **Good to know:** each row goes by itself once handled (answered, unstuck, or the agent works again). Under 10 minutes, or with nothing new, nothing shows. Only a screen lock counts, not sleep.
- **How it works:** macOS lock and unlock notifications, and the events Visor already gets. Kept in memory only.

### Limit handoff

Move work to another agent when a Claude limit is about to run out.

- **Works with:** Claude limits. Agents with a limit reading (Copilot CLI, OpenCode Go, Antigravity) are offered with their percent left, first. Installed agents Visor reads no limit for (Codex CLI, Gemini CLI, OpenCode) are offered too, marked "limit not tracked"; an Antigravity reading over 15 minutes old shows "checked 40m ago" instead of a percent.
- **What you see:** when a blocking Claude limit runs out within the hour (or is out before its reset), the Agents tab shows which agents have room. The closed notch peeks once per limit window.
- **How to use:** **Later** hides the card; the copy button puts a handoff note on the clipboard. Paste it into the other agent yourself.
- **Good to know:** the note has the project, the task, the files touched and the last test outcome, never commands or tool input. Token-shaped text is redacted. It is copied as concealed and transient, so clipboard history skips it. The card clears by itself on a reset, a recovered pace, extra usage, a takeover or the session ending.
- **How it works:** worked out from current limits, pace and live sessions only. Nothing is stored and nothing is typed anywhere.

### Key spotted

Know at once when something shaped like a key reaches an agent.

- **Works with:** Claude Code, Copilot CLI and Antigravity CLI (hooks): prompts, commands and file writes.
- **What you see:** the closed notch peeks for 6 s, "key in a prompt" (or a command, or a file), and the Agents tab shows a card naming only the kind, for example "A GitHub token is now in this session's transcript and was sent to the model. Rotating it is the safe move."
- **How to use:** Got it drops the card. Show transcript reveals the session's transcript file in Finder (Claude Code only); Visor never opens or reads it.
- **Good to know:** kinds are GitHub, Anthropic, OpenAI, Slack and AWS keys and private keys, matched by their own prefixes and shapes, never by a guess. Each key alerts once per session. Visor never shows, logs or saves a key: anywhere a card would show one (activity, approval preview, Stuck card, turn summary, handoff note), it shows its kind instead, like "[GitHub token]". An approval card still wins; a key peek waits for an unlock and then shows in place of the While you were away peek.
- **How it works:** the same hook events Visor already receives, checked off the main thread. See [Claude Code hooks](how-it-works.md#claude-code-hooks).

### Provider status

Know when the service behind an agent is having an incident.

- **Works with:** Claude Code and the Claude API (status.claude.com), Copilot (githubstatus.com).
- **What you see:** the notch peeks once, the tool's mark gets a red (major) or amber dot, and the Usage tab says what's wrong, with a link.
- **Good to know:** checked every five minutes, only for tools you've connected.

### MCP servers

See which MCP servers your agents use and whether they are failing.

- **Works with:** Claude Code, Copilot CLI, Codex CLI, Gemini CLI, Antigravity CLI, OpenCode (server names); call counts come from Claude Code and Copilot CLI hooks.
- **What you see:** one line under the sessions, for example "MCP 4 · figma failed 3x in web-shop".
- **How to use:** click the line to open a list of every server with the agents that use it, its state and its most called tools.
- **Good to know:** Visor reads only server names from the configs, never their values, and skips protected folders and folders outside your home. A server or tool name shaped like a key is screened where it enters: it shows by its kind when known ("hidden GitHub token"), else as "hidden name", and a key-shaped tool name as "hidden tool". It is still counted, and is never the subject of a tip.
- **How it works:** see [MCP servers](how-it-works.md#mcp-servers).

### Harness X-ray

See what each Claude Code session carries before your first word, and what to trim.

- **Works with:** Claude Code.
- **What you see:** a Harness line under the MCP line, for example "Harness · 41k before your first word · figma unused", ending with "· 3 tips" when there are [tips](#tips). Opening it lists the tips first, then one bar per session with the exact total at its first reply and an "about" split by system and built-in tools, MCP servers, instruction files, skills and your prompt, then skill rows: what each skill's listing costs every session, its runs in 30 days, or a flag.
- **How to use:** click the Harness line. Click a session row to see that project's skills.
- **Good to know:** an MCP server is called unused when at least 3 of the project's 5 latest earlier sessions listed it and at least 80% of those never called it. Read once per session, after its first reply; nothing is polled.
- **How it works:** the session's transcript, plus the project's earlier transcripts in Claude Code's `projects` folder. See [Tips](how-it-works.md#tips).

### Tips

Advice on how you work with your agents, backed by numbers Visor measured.

- **Works with:** Claude Code (cold cache restarts, heavy instructions, unused MCP servers, skills); Copilot CLI (instruction files by size).
- **What you see:** the Harness line ends with "· 3 tips", the number of tips in its list. Opening it lists each tip first, with its number, the project and a next step of up to two lines, for example "Cache went cold 3 times today" over "web-shop · Each restart rewrote 62k tokens. Replies more than 5 min apart start cold." Under the session bars, one row per skill: what its listing costs every session, its runs in 30 days, or a flag (unused, overlaps, too long, no description).
- **How to use:** click the [Harness](#harness-x-ray) line. Got it hides a tip for 7 days; x turns that kind of tip off for good. With more than five tips, "+N more" shows the rest and "Show fewer" folds them. Click a session row to see that project's skills.
- **Good to know:** no peeks, no badges, nothing in the closed notch. A `/skill` command and the Skill call it starts count as one run. Visor only advises: it changes no settings.
- **How it works:** see [Tips](how-it-works.md#tips).

## Usage

### Limits

See how much of each plan you have used and when it resets.

<img src="assets/usage.png" width="496" alt="Claude plan limits and spend in the Usage tab">

- **Works with:**
  - **Claude**: plan limits (5-hour session and weekly), % used and % left, when each resets, and the plan's name (Pro, Max 5x, ...).
  - **Copilot**: premium requests (used, left, reset date) for every GitHub account that `gh`, Copilot CLI or a Copilot editor plugin is signed in to, including company `*.ghe.com` accounts. Copilot Free shows its chat and completions limits in the Usage tab only.
  - **OpenCode Go**: 5-hour session, weekly and monthly limits, when you signed in with a Go key.
  - **Antigravity**: weekly limits for Gemini models and for Claude and GPT models, % left and reset date.
- **What you see:** a meter per limit in the Usage tab, and the most urgent percent in the closed notch.
- **How to use:** open the Usage tab. **Refresh Usage** (⌘R in the menu bar menu) fetches now.
- **Good to know:** switch Copilot accounts with `gh auth switch` or in Copilot CLI and Visor follows within two minutes, or as soon as you open the Usage tab. Antigravity is checked only when the Usage tab opens (it takes a few seconds).
- **How it works:** [Claude limits](how-it-works.md#claude-limits), [Copilot](how-it-works.md#copilot), [OpenCode](how-it-works.md#opencode) and [Antigravity](how-it-works.md#antigravity).

### Pace

Know whether a limit will last until it resets.

- **What you see:** under each limit, "Runs out in ~1h 15m" when it will run out before it resets, or "On pace" with what will be left at the reset. When a limit will run out within the hour, the closed notch shows the time left ("42m") instead of its percent. When a Claude or OpenCode Go limit that had run out, or was at least 90% used, resets, the notch opens for a few seconds on the refilled meter ("Claude limit is back").
- **How it works:** the pace comes from the last half hour of readings, or the average since the window began.

### Spend

See what your usage would cost at API prices.

- **Works with:** Claude Code (today, 7 days, 30 days, and a chart of the last 14 days), OpenCode (today, 7 days, 30 days).
- **Good to know:** this is the API-equivalent value, not what a subscription bills. OpenCode's cost comes from its own records, so free models show $0.
- **How it works:** [Claude spend](how-it-works.md#claude-spend) and [OpenCode](how-it-works.md#opencode).

### Tokens

See every token you've used, across all your agent CLIs, by model.

<img src="assets/tokens.png" width="496" alt="The Tokens overview: totals and a chart per day by model">

- **Works with:** Claude Code, Copilot CLI, OpenCode, Antigravity CLI, Codex CLI, Gemini CLI.
- **What you see:** a headline (all tokens, and without cache reads, the cheap re-reading of the conversation), a stacked chart per day by model, and Overview, Models, Daily and Tools pages, like tokscale.
- **How to use:** the switch at the top of the Usage tab opens Tokens. Pick 7 days, 30 days or all time.
- **Good to know:** Visor keeps its own daily totals (`tokens.json`), so history outlives Claude Code deleting old transcripts.

### Connected accounts

Check and fix each tool's sign-in in one place.

- **What you see:** each tool's status: connected as whom, not signed in, not installed, keychain access denied, or API key.
- **How to use:** the gear on the Usage tab opens it. Each tool has a button to fix it (**Allow access**, **Sign in…** in Terminal, **Refresh**), a switch to hide it from the Usage tab and the notch, and a handle to drag it to a new place in Usage and the closed notch.
- **Good to know:** VS Code keeps its Copilot sign-in encrypted, so VS Code-only users need `gh auth login`. A refused keychain prompt isn't asked again until you press Allow access.

### Release radar

Know when an AI tool on your Mac has a newer release.

- **Works with:** Claude Code, Copilot CLI, Codex CLI, Gemini CLI, OpenCode.
- **What you see:** a peek once per new release, and a "What's new" card with the top changes in the Usage tab until you dismiss it.
- **How to use:** press **Update** on the card. Visor opens a Terminal window that runs the tool's own update command and shows the result.
- **Good to know:** checked every 6 hours. Only tools installed on your Mac are checked, and the update command comes from Visor's built-in list, never from a feed.
- **How it works:** see [Release radar](how-it-works.md#release-radar).

## Everyday

### Clipboard

Find and paste anything you copied.

- **What you see:** everything you copy, newest first, one line each, with a swatch for colours. Pinned items show a pin.
- **How to use:** ⌘⇧V opens it from anywhere. Type to search, ↑/↓ and Return to paste into the app you were in, ⌥Return to paste as plain text, ⌘P (or the pin button on hover) to pin, ⌫ to delete, ⌘Z to undo a delete, ⌘C to copy without pasting, Esc to clear the search or close.
- **Settings:** apps listed in the `clipboardExcludedApps` default are never recorded.
- **Good to know:**
  - Copies that password managers mark as secret are never kept.
  - Deleting the item that's on the clipboard clears it from the macOS clipboard too, with Undo.
  - History stays on this Mac: 200 items or 30 days, pins always.
  - Pasting needs the Accessibility permission; ⌘⇧V itself needs none.
- **How it works:** [Clipboard](how-it-works.md#clipboard).

### Music

See and control what's playing.

<img src="assets/music.png" width="496" alt="The Music tab playing a song">

- **Works with:** Spotify, Apple Music, and browser tabs (YouTube, YouTube Music, SoundCloud, ...). Any browser, Firefox and Zen included, with the Visor Media extension; without it, Chrome, Arc, Brave, Edge, Vivaldi and Safari through AppleScript.
- **What you see:** artwork, title, progress and play/pause/skip.
- **How to use:** open the Music tab. Install the extension from the menu bar menu: **Browser Extension for Music…**
- **Good to know:**
  - The extension reports every media tab and controls the exact tab, with no AppleScript or browser settings.
  - Without it, turn on **Allow JavaScript from Apple Events** in the browser (Chrome: View > Developer; Safari: Develop menu). Otherwise the notch shows the tab title only, with no controls.
  - macOS asks for Automation permission the first time Visor controls a music app.
- **How it works:** [Music](how-it-works.md#music) and [Browser music](how-it-works.md#browser-music).

### Keep awake

Keep your Mac from sleeping while agents work.

- **What you see:** a cup in the Agents tab's bar. While Visor holds sleep off, a small cup shows in the closed notch.
- **How to use:** click the cup to cycle:
  - **On** (the default): holds until you click again.
  - **Auto**: holds only while an agent works, and for two minutes after.
  - **Off**: lets the Mac sleep.
- **Settings:** in the menu bar menu, **Keep the Screen On Too** (on by default, so the screen doesn't lock; turn it off to let the display sleep) and **Only Above 20% Battery** (on battery, lets go below 20%).
- **Good to know:** closing the lid still sleeps the Mac.
- **How it works:** a macOS power assertion, shown as "Visor: agents are working" in `pmset -g assertions`.

### Hello

Visor says hello each time it starts.

- **What you see:** the intro plays, then the notch opens. The first launch shows the full welcome, a taller panel: "Hi, I'm Visor", the three pillars as one line each (the [Welcome](#welcome) wording), the trust line and **Get started**. Every later launch shows a short "Hi, I'm Visor" with the version.
- **How to use:** on the first launch, click **Get started** (or press Return) to close the welcome. The short hello closes by itself after 3 seconds, or on a click.
- **Good to know:** the short hello gives way to an approval, to the pointer over the notch and to a tab click.

### One look

Every tab looks like the same app.

- **What you see:** buttons, badges, bars and text share one design system in every tab, and text on coloured buttons and badges stays readable (white on blue, red and green, black on light tints).
- **Good to know:** plugins build their sections from the same pieces. Every colour, text step and component is on the [design system page](design-system.html).

## Plugins

Put your own things in the notch with small Lua files.

- **What you see:** a section in the Plugins tab, a badge on the closed notch, or a peek when something happens.
- **How to use:** add a plugin folder to `~/Library/Application Support/Visor/Plugins/` (menu bar menu: **Plugins Folder**). Changes reload automatically.
- **Good to know:** three examples ship in [`Plugins/`](../Plugins): **github** (failed Actions runs on the branches your agents are on, and PRs waiting for your review), **focus** (a focus timer with a week of focus time) and **hello**. Plugins run sandboxed and never see your secrets.
- **Build with Visor's pieces:** a plugin can lay out its section with banners, badges, headers and primary or secondary buttons, picking colours and text sizes by name. They look like Visor's own tabs. A plugin accent too dark to read on the notch is lightened until it does. See the [design system page](design-system.html) ([online](https://tailamphat.github.io/visor/design-system.html)).
- **How it works:** [Writing Visor plugins](plugins.md).

## Closed notch signs

<img src="assets/closed-notch.png" width="436" alt="The closed notch with agents, the keep-awake cup and an amber approval sign">

| Sign | Means |
|---|---|
| Amber "!" bubble | An agent is waiting for an approval |
| Blue "?" bubble | An agent asked a question or is waiting for your reply |
| Green check | An agent finished, or a question was answered. Open the notch for the [turn summary](#turn-summary) |
| A percent | The most urgent usage limit |
| A time ("42m") | A limit will run out within the hour |
| Small cup | [Keep awake](#keep-awake) is holding sleep off |
| Red or amber dot on a mark | A [provider incident](#provider-status) |
| Two marks and "same file" | A [clash warning](#clash-warning) |
| Peek, then a "Stuck?" card | An agent is [stuck](#stuck-warning) on the same call |
| Peek with a count and "while you were away" | Things [changed while you were away](#while-you-were-away) |
| Peek "key in a prompt", "a command" or "a file" | A [key was spotted](#key-spotted) |
| Violet sign and "asks nothing" | A session runs with [permissions off](#mode-pill) |
| Count on an agent mark, or a red "!" peek "helper failed" | Running [helpers](#subagents), or one that failed |
| Peek "opus → sonnet" | A session [switched model](#model-pill) |
| Peek about a limit | A [limit handoff](#limit-handoff) is offered |

A local build (not the release) looks like the release when closed. It shows a faint grid at the bottom of the open panel, a pen line under the launch hello, a blueprint app icon and a hatched menu bar icon; its first menu line shows version, commit and worktree.

## Menu bar settings

| Item | Does |
|---|---|
| Restart to Update to *version* | Installs a downloaded update now (shown only when one is ready) |
| Check for Updates… | Checks now |
| Install Updates Automatically | On: updates download in the background and install on quit. Off: Visor asks first |
| Keep the Screen On Too | Keep awake also keeps the display on |
| Only Above 20% Battery | Keep awake lets go below 20% on battery |
| Agents → Claude Code, Copilot CLI, Antigravity CLI | Connects or disconnects each agent's hooks (only installed agents are listed) |
| Approvals in the Notch | Off: every agent asks in its own terminal |
| Launch at Login | Starts Visor when you log in |
| Browser Extension for Music… | Shows how to add Visor Media to your browsers |
| Plugins Folder | Opens the plugins folder |
| Refresh Usage (⌘R) | Fetches all usage now |
