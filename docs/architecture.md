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
        `----> Herdr lifecycle and raw pane staging
```

The public API coordinates two independent capabilities:

- A context provider renders templates and presents prompt choices.
- The Herdr module discovers or starts an agent, stages text, and focuses its pane.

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
3. Find matching agents in the live workspace.
4. Reuse one, ask the user to choose among several, or split and start a new one.
5. Focus the agent, or stage context and then focus it.

The live pane lookup is intentional. Herdr keeps launch-time environment variables in a process after a cross-workspace
pane move, while `--current` resolves the caller's current pane and workspace.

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
