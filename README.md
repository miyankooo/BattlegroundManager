# Battleground Manager

A WoW Forever addon for battlegrounds. Whisper your team, target enemy healers with one click and see how long you have left to enter. Personal.

## Features

- Left-click a teammate's dot on the battlefield map (Shift+M). Their name shows in chat as a link, and a click on it opens the whisper.
- The mates bar shows your team in a battleground. A click on a name opens the whisper.
- The enemy bar lists enemy priests, paladins, shamans, druids and rogues, healers first with the healer icon. Left-click targets, right-click focuses. Hover for the spec.
- The queue bar counts down under the Enter Battle dialog. A warning sounds at 10 seconds, even with sound effects off.
- Type `/bgm` to show sample bars and drag them into place. Type `/bgm` again when done.

## Good to know

- Whispers always open through a name link. The game blocks your typed messages in a battleground if an addon opens the chat box itself.
- Specs show only while the scoreboard still has them, before the gates open. Without a spec, a row still shows by class.
- Health and power show for the enemy you target or focus. The other rows dim after 10 seconds.
- The bars can't change in combat. A new enemy list appears once combat ends.
- For armory links, use PlayerCheck from any player's menu.

## Tests

```bash
pip install lupa
```

```bash
python3 tests/run_tests.py
```
