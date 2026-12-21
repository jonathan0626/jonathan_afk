<picture>
  <source media="(max-width: 640px)" srcset="./docs/images/cover-mobile.webp">
  <img src="./docs/images/cover.webp" width="100%" alt="AFK Rewards · FiveM">
</picture>

A FiveM resource for ESX Legacy. Stay in a marked zone to earn **5 points every 30 minutes**. The server verifies each round and the panel shows the time until the next payout.

<p align="center">
  <a href="#install">Install</a> &nbsp;·&nbsp;
  <a href="#controls">Controls</a> &nbsp;·&nbsp;
  <a href="#configure">Configure</a> &nbsp;·&nbsp;
  <a href="#verify">Verify</a>
</p>

<p align="center">
  <picture>
    <source media="(max-width: 640px)" srcset="./docs/images/panel.webp">
    <img src="./docs/images/guide.webp" width="100%" alt="Traditional Chinese AFK panel with countdown, reward and payout count, compact view and entry prompt">
  </picture>
</p>

## Install

1. Use a FiveM server with **OneSync** enabled and **ESX Legacy**. Register `afkreward` in your inventory or select an existing item in [config.lua](config.lua).
2. Place the resource in `resources/[local]/jonathan_afk`. Keep the folder name when extracting a ZIP.
3. Start resources in this order in `server.cfg`. Skip `esx_status` if your server does not use hunger and thirst.

   ```cfg
   ensure es_extended
   ensure esx_status
   ensure jonathan_afk
   ```

4. Walk to an **協會｜掛機區** marker. The first zone is at `2422.55, 3129.96, 48.18`. The default coordinates come from a custom map. Move them to accessible spots on your server.

## Controls

| Input | Action |
| --- | --- |
| **E** | Start on foot inside a zone |
| **−** / **+** | Collapse or expand the panel without interrupting the timer |
| **Esc** / **結束掛機** | End the session and return control to the player |

Leaving the zone, entering a vehicle, dying or changing characters ends the session. Completed rewards stay in your inventory. Unfinished rounds reset on exit, disconnect or resource restart.

<details>
<summary>Original in-game screenshot</summary>

<p align="center"><img src="./docs/images/original.png" width="390" alt="Original AFK interface over the rooftop exercise animation"></p>

The banner artwork is adapted from this screenshot. The guide above shows the current interface rendered with sample data.

</details>

## Configure

Edit [config.lua](config.lua) and restart `jonathan_afk`. The panel reads the same settings as the server.

| Setting | Default | Behavior |
| --- | --- | --- |
| `locations` | Three zones | World coordinates, map label and radius in metres |
| `afktime` | `30` | Minutes per round, from one second to 24 hours in whole seconds |
| `rewards` | `afkreward` × 5 | One entry per item, with a positive quantity and an optional display label |
| `pauseNeeds` | `true` | Preserve the starting hunger and thirst values if both are available from `esx_status` |

**Inventory** · The [server](server/main.lua) checks the player's character, routing bucket, position, health and vehicle while a session is active. It checks capacity on entry and before each grant. A full inventory ends the session. Custom inventories must implement synchronous ESX `getInventoryItem`, `canCarryItem`, `addInventoryItem` and `removeInventoryItem` methods.

**Discord** · Logging is off by default. For start and stop notices, put `set jonathan_afk_webhook "<private webhook URL>"` in a private server configuration before starting the resource. Notices include the player name, server ID, zone and completed rounds. Keep the URL out of shared scripts and replicated settings.

## Verify

Run from the resource directory with Lua 5.4 and Node.js 20 or later. The tests use a simulated clock, ESX inventory and NUI callbacks.

```sh
lua tests/run.lua
node --test tests/nui.test.cjs
```

For a short in-game check, set `Config.afktime = 1` on a development server. Confirm one payout after a minute, then exit before the next payout. Repeat with a full inventory and restart the resource during a session. Check that movement, collision, damage settings and mouse focus return to their prior state. Restore the production interval when done.

<p align="center">
  <a href="https://github.com/jonathan0626#fivem-scripts"><picture><source media="(max-width: 720px)" srcset="./docs/images/j-tech/all-mobile.svg"><img width="100%" src="./docs/images/j-tech/all.svg" alt="J-Tech Scripts — All 12 FiveM scripts"></picture></a><br>
  <a href="https://github.com/jonathan0626/jonathan_items"><picture><source media="(max-width: 720px)" srcset="./docs/images/j-tech/items-mobile.svg"><img width="33.33%" src="./docs/images/j-tech/items.svg" alt="Item Packs — Preview and redeem"></picture></a><a href="https://github.com/jonathan0626/jonathan_storage"><picture><source media="(max-width: 720px)" srcset="./docs/images/j-tech/storage-mobile.svg"><img width="33.33%" src="./docs/images/j-tech/storage.svg" alt="Linked Storage — One safe, many sites"></picture></a><a href="https://github.com/jonathan0626/jonathan_squad"><picture><source media="(max-width: 720px)" srcset="./docs/images/j-tech/squad-mobile.svg"><img width="33.33%" src="./docs/images/j-tech/squad.svg" alt="Squad HQ — Teams and rankings"></picture></a>
</p>
