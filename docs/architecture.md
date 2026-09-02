# Architecture

herdr-agent-bridge.nvim has one narrow job: render editor context and stage it in an agent input owned by Herdr.

## Module boundaries

```text
Neovim command or keymap
        |
        v
public API (lua/herdr_agent/init.lua)
        |
        +----> context provider ----> built-in Neovim context
        |                       `----> optional Sidekick adapter
        |
        `----> Herdr lifecycle, live view state, and raw pane staging
```

The public API coordinates two independent capabilities:

- A context provider renders templates and presents prompt choices.
- The Herdr module discovers or starts an agent, reads live layout state, switches views, stages text, and focuses the
  agent pane.

Neither capability knows about LazyVim keymaps or plugin-manager configuration. The `plugin/` entrypoint only registers
commands, and `keymaps.lua` only installs explicitly configured mappings.

## Context-provider contract

A provider is a table with these functions:

```lua
---@class HerdrAgentContextProvider
---@field name? string
---@field render fun(template: string): string?, string?
---@field select_prompt fun(callback: fun(text: string?)): boolean?, string?
```

The built-in provider is the compatibility baseline and has no plugin dependency. The Sidekick adapter delegates to
the public `sidekick.cli.render` and `sidekick.cli.prompt` interfaces. Its first-load `sidekick_visit` compatibility
shim is deliberately isolated in that adapter because it is not a documented Sidekick API.

## Agent lifecycle

Each action follows the same sequence:

1. Confirm that Neovim inherited a Herdr caller context.
2. Resolve the live pane with `herdr pane current --current`.
3. Find matching agents in the live tab and workspace.
4. Reuse one, ask the user to choose among several, or split and start a new one.
5. Focus the agent, or stage context and then focus it.

The live pane lookup is intentional. Herdr keeps launch-time environment variables in a process after a pane move,
while `--current` resolves the caller's current pane, tab, and workspace. Agent reuse is scoped to both `workspace_id`
and `tab_id`, so a sibling tab cannot capture an action from the caller tab. Herdr requires names to be globally
unique, so default bridge names are derived from the live tab ID rather than only the workspace ID.

The caller scope is resolved again after agent discovery or selection and before focus, staging, or pane creation. If
the Neovim pane moved to another tab during that asynchronous window, the action fails closed and asks the user to
retry. Automatically generated names are disambiguated when an agent moved from its original tab still owns the base
name; configured names remain strict and report the global conflict.

## View-state contract

The public interface keeps three caller intents distinct:

- `open()` restores the unzoomed layout and focuses the agent.
- `toggle()` creates and focuses an agent when none exists. With an existing agent, it enters Code View from an
  unzoomed layout, or restores the layout and focuses the agent from Code View.
- Context-staging actions restore the layout and focus the agent after staging editable text.

Every `toggle()` invocation reads view state from the live `herdr pane layout --pane <caller-pane-id>` response. The
bridge uses `result.layout.zoomed` as the source of truth and explicit `pane zoom --on` / `--off` operations; it does
not cache a plugin-owned hidden flag or expose a visibility-policy setting. Deterministic open and staging paths use an
explicit `--off` operation to reveal the layout without consulting plugin state.

Code View is Herdr's tab-local pane zoom. Only Neovim is rendered while zoomed, so every sibling pane in the current
tab is temporarily hidden. Their processes continue running, and Herdr retains the underlying panes, splits, and
geometry so the layout can be restored.

Open, toggle, and staging operations share one in-process FIFO. This preserves invocation order across rapid or mixed
actions and prevents duplicate starts while an earlier discovery is still running. Pane splits and zoom operations
target explicit pane IDs rather than mutable server focus. After a multi-agent picker returns, the bridge refreshes the
agent list and caller layout before focusing a pane or sending terminal input.

## Staging and trust boundary

The bridge stages editable text through `herdr pane send-text` with bracketed-paste markers. It does not synthesize
Enter. Herdr's higher-level `agent prompt` command is not used because it submits the prompt immediately.

Before raw terminal transport, the bridge:

- limits context size;
- normalizes carriage returns;
- rejects terminal control bytes, including an embedded bracketed-paste terminator;
- avoids sending when the latest Herdr discovery snapshot reports the agent as blocked.

The blocked-state check is not atomic with terminal input. Herdr and the agent remain the authority for approvals,
directory trust, and interactive questions.

## Dependency direction

Core modules may depend on shared configuration and utilities. The Sidekick adapter may depend on Sidekick; no other
module may do so. Herdr transport does not depend on context-provider details, and providers do not invoke Herdr.

This separation keeps Sidekick removable, makes the built-in provider independently testable, and leaves room for
future providers without changing the public workflow.
