# Claude Usage (Glass) — KDE Plasma 6 widget

Unofficial desktop widget that shows your Claude plan usage in a liquid-glass style.
Not affiliated with or endorsed by Anthropic.

![Glass (left) and solid (right) style](screenshots/preview.png)

Like macOS widgets, it is monochrome glass while a window is in front and full colour when the desktop has focus.

**Shows:** account email (can be hidden) and plan, session and weekly usage rings (with hours left
in the week), weekly pace, context size of your latest Claude Code session, Fable or other
model-specific limits when your account has them, a weekly breakdown (Claude Code / Chats / Cowork),
the Claude Code version, and a refresh button.

## How it gets the data

`contents/code/usage.py` runs every 2 minutes (configurable):

- Reads the login token Claude Code keeps in `~/.claude/.credentials.json` and sends it **only** to
  `api.anthropic.com/api/oauth/usage`, the endpoint Claude Code's `/usage` uses. It is undocumented
  and may change without notice.
- Reads your email and plan from `~/.claude.json`.
- Reads only the token-usage numbers (never message text) from the newest log in `~/.claude/projects/`.

Requires Python 3 and a signed-in Claude Code.

## Install

```bash
kpackagetool6 -t Plasma/Applet -i .     # first time
kpackagetool6 -t Plasma/Applet -u .     # update
```

Then add **Claude Usage (Glass)** from *Add Widgets*.

## Tests

```bash
python3 -m unittest discover tests
```

## Credits and license

The liquid-glass rendering (`contents/ui/components/`, shaders, appearance settings) comes from
[liquidglass-kde-widgets](https://github.com/jaxparrow07/liquidglass-kde-widgets) by jaxparrow07,
licensed GPL-3.0. This widget is therefore also licensed under the GPL-3.0 — see [`LICENSE`](LICENSE).
