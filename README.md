# magsafe-agent-led

Turn your MacBook's MagSafe charging LED into a status light for [Claude Code](https://claude.com/claude-code).
The more agents work, the faster it blinks. When everything is done, it blinks green until you type the next prompt.

![LED patterns](docs/led-patterns.svg)

| State | LED |
| --- | --- |
| 1 agent working | amber, 1 blink per second |
| 2, 3, 4 agents working | amber, 2, 3, 4 blinks per second |
| 5 or more agents working | amber, 5 blinks per second (cap) |
| All done, waiting for your prompt | green blink |
| Idle or disabled | macOS controls the LED as usual |

An "agent" is a working Claude Code session plus each of its running subagents, across all open sessions.

## How it works

![How it works](docs/how-it-works.svg)

1. Claude Code [hooks](https://docs.claude.com/en/docs/claude-code/hooks) call `scripts/hook.sh` on prompt submit, tool use, stop, notification, subagent start/stop and session end.
2. The hook only creates or removes small files in `/private/tmp/claude-led`, so it never slows Claude Code down.
3. A root LaunchDaemon (`ledctl daemon`) counts those files every 0.2 s and writes the LED value to the SMC key `ACLC`.
4. An optional menu bar app switches the feature on or off and shows the current status.

## Requirements

- Apple silicon MacBook with a MagSafe 3 port (the LED does not exist with USB-C charging)
- macOS with Xcode command line tools (`clang`, `swiftc`)
- Python 3 (to edit `~/.claude/settings.json`)

Tested on a MacBook Air (M4). Other models should work if they expose the `ACLC` key, but I haven't tried.

## Install

```bash
make install   # builds, installs the root daemon (asks for sudo), opens the menu bar app
make hooks     # adds the Claude Code hooks to ~/.claude/settings.json
```

Restart open Claude Code sessions so they pick up the hooks. Test the LED itself with `sudo build/ledctl set 4` (amber), `set 3` (green), `set 1` (off) and `set 0` (back to macOS).

## Menu bar app

A bolt icon appears in the menu bar:

- shows whether a charger is connected and how many agents are working
- **Enable LED status** checkbox, greyed out when no charger is connected
- **Launch at login** (off by default)

The app cannot tell a MagSafe cable from a USB-C charger, so it reports "charger connected" for both. Only MagSafe has an LED.

## Uninstall

```bash
make uninstall
```

This stops the daemon, removes it, removes the hooks and deletes the menu bar app. The LED returns to normal immediately.

## Caveats

- **Unofficial.** `ACLC` is an undocumented SMC key. The values used here (`0` auto, `1` off, `3` green, `4` amber) were found by experiment and might change with a macOS or firmware update.
- **Runs as root.** The daemon needs root to write the SMC. It only reads file names in `/private/tmp/claude-led` and ignores everything else, but read `src/ledctl.c` (about 150 lines) before you install it.
- **Only amber and green.** The LED has no other colours, no brightness control, and cannot show both colours at once.
- **One LED for all sessions.** The count is shared across all open Claude Code sessions.
- Stale state expires on its own: working files after 30 minutes, done files after 2 hours.

## Related projects

Others have had the same idea. Worth a look: [pluglight](https://github.com/onelenyk/pluglight), [Bleank](https://github.com/se0nghe0n/Bleank), [northcompile/magsafe-led](https://github.com/northcompile/magsafe-led), [Lamba](https://github.com/productdevbook/lamba).

## License

MIT
