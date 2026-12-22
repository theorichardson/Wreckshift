# Wreckshift Online · Mac playtest

Press **O** in **Wreckshift Online.app**. A configured build offers **Create online room** and a short code. The LAN build uses local network invites. All players need 0.11.1. See [the playtest guide](PLAYTEST.txt).

The host simulates five trucks and sends 30 snapshots per second. Each guest predicts their own driving, then replays unacknowledged inputs after host updates. A damped correction keeps late updates from jerking the chase camera. Prediction stops after 350 ms without acknowledgements. Other trucks follow a short buffer of timestamped poses and coast for up to 67 ms or two metres across packet gaps. Damage, other trucks, weapons, wrecks and rollovers stay under host control. The guest's ms reading measures input to host acknowledgement. Visible corrections can occur during crashes. LAN traffic is unencrypted.

## Epic setup for developers

Run `./setup-epic` before opening the project. It downloads the pinned [EOSG Mac plugin](https://github.com/3ddelano/epic-online-services-godot/releases/tag/3.1.0), checks its digest and puts it under the ignored `game/addons/` directory. The required autoloads are already configured. The [Epic developer portal](https://dev.epicgames.com/portal/) needs a Wreckshift product, sandbox, deployment and an **untrusted player client** with lobby and P2P permissions. See [Epic's client policy guide](https://dev.epicgames.com/docs/epic-online-services/eos-fundamentals/client-and-client-policy/client-policy-guide).

Store the five game client values in the ignored file `game/eos_client.json`. This file ships inside the app and its contents can be extracted. Never put a trusted server credential, personal password or admin token in it.

```json
{
  "product_id": "",
  "sandbox_id": "",
  "deployment_id": "",
  "client_id": "",
  "client_secret": ""
}
```

With the client configured, run `"$GODOT" --headless --path game --script res://tests/epic.gd -- --live` to sign in with Device ID, create a real test lobby and close it. Test joining from a second Mac with a distinct device ID. Test a rematch and guest disconnect, then close the room. The normal test suite makes no live Epic requests.

## Local modes

Drive the orange Brawler against four rivals, or press **Triangle** or **2** on the title screen for two players. In three-life rounds, the last truck running wins. Keep the front bumper pointed at a rival’s side, then back off to line up another run. A head-on hit damages both trucks. You can drive up every steel jump from any direction.

On the start screen, press **D-pad up or down** or **Q / E** to preview the arenas. **Cinder Bowl** has four jumps in a tight circle. **Switchyard** has six jumps, long straights and rounded ends, with about 80% more driving space. Both maps support solo and two players. Rematches keep the selected map and player mode.

Solo and limited two-player rounds give each driver **three lives**. The dots beside your gauges show how many remain. After the first two wrecks, you respawn in the outer lane after three seconds with full health, a repaired truck and no weapon. You keep your knockouts. Your third wreck eliminates you. Flipping upright costs no lives.

The high cab rocks on long springs, with the weight carried low so the truck can corner hard on level ground. Big hits and sideways ramp landings can still flip you. In the air, hold the throttle to keep the nose up, release it to level out, or tap the brake to dip the nose.

## PS5 DualSense controllers

Use one controller in solo, two controllers together, or a controller and keyboard. On the two-player start screen, press **D-pad left** for P1 (orange) or **D-pad right** for P2 (teal). This swaps assignments if the other truck already has a controller. With one controller on P2, the keyboard player can use WASD.

| Action | DualSense |
| --- | --- |
| Toggle unlimited or three lives on the two-player start screen | Square |
| Choose map before starting | D-pad up / down |
| Choose P1 or P2 before starting | D-pad left / right |
| Accelerate | R2 |
| Brake, then hold to reverse | L2 |
| Steer | Left stick |
| Fire | Cross (×) or R1 |
| Flip upright when prompted | Circle |
| Hold for wide view in solo | L1 |
| Pause or resume | Options |
| Mute or unmute while paused | D-pad up |
| Restart from pause or play a rematch | Square |
| Switch between solo and two players from a menu | Triangle |

The triggers and steering respond to pressure and stick position. If an assigned controller disconnects mid-round, the game pauses. Reconnect and press Options, or press Esc to continue on the keyboard.

## Two players

The orange Brawler and teal Viper compete against each other and three computer drivers. Either player can start by accelerating. Two-player mode defaults to **unlimited lives**. All five trucks respawn three seconds after every wreck. Knockouts stay on the scoreboard until you restart. Press Options and then Square to start a new round.

Press **Square** or **L** on the two-player start screen to switch between unlimited lives and three lives. With three lives, the other player can keep driving after the first is eliminated.

| Action | P1 · Brawler | P2 · Viper |
| --- | --- | --- |
| Accelerate | W | ↑ |
| Brake, then reverse | S | ↓ |
| Steer | A / D | ← / → |
| Fire | Space | Enter / Return |
| Flip upright when prompted | R | Backspace (Delete on Mac) |

The shared camera keeps the whole arena in view. The arrow on your roof points forward. Orange and teal brackets mark each driver's target. Check the lower corners for health, speed and ammo.

Press Esc or P to pause, or M to toggle sound. From pause or the results, press R for another round in the same mode. Press **1** to switch back to solo. Changing modes during a pause starts a new round.

## Single player

| Keys | Action |
| --- | --- |
| W or ↑ | Start driving and accelerate |
| S or ↓ | Brake, then hold to reverse |
| A / D or ← / → | Steer |
| Space | Fire the equipped weapon. Hold for repeated fire. |
| Tab | Hold to see more of the arena |
| R | Right an overturned truck when prompted, or restart from pause or the result screen |
| Esc or P | Pause or resume |
| M | Toggle sound |

Health and any equipped weapon appear beside the speed readout. Damaged rivals have a thin bar above them. Only the current target shows a name. The number beside the minimap counts your remaining rivals. Pause to see your time and knockouts.

Drive through a crate to load three rockets (orange) or 24 autocannon rounds (mint). The new weapon replaces any remaining rounds. Brackets around a rival’s name indicate aim assist. Crates return after 11 seconds. The radar shows the player as an arrow, opponents as dots and available crates as squares.

Mud tracks last until restart. Each grounded tire prints its tread into the surface texture. The ruts are visual and leave traction unchanged. Panels and glass break off as the truck loses health. Wheels break loose on knockout and disappear after about two seconds. The tires can roll over the striped chassis left behind. The frame clears when the driver respawns, and the final wreck stays in play.

## Development

Open `game/project.godot` in Godot 4.8. For the commands below, run from the repository root with the Godot 4.8 editor at `.tools/Godot.app` and the matching macOS export template at `.tools/macos.zip`. Both are local dependencies excluded from Git.

```sh
./setup-epic
GODOT=.tools/Godot.app/Contents/MacOS/Godot
"$GODOT" --path game --headless --import
"$GODOT" --path game
for test in drive impacts mud stance ram two_player lives controllers arenas online prediction epic; do
    "$GODOT" --path game --headless --fixed-fps 60 --script "res://tests/$test.gd"
done
"$GODOT" --path game --fixed-fps 60 --disable-vsync --script res://tests/charge.gd
./build-online
```

The online test runs three game scenes with independent loopback sockets. Close any local test room on port 27481 first. The build script exports a universal Mac app, verifies its signature and puts a copy with the playtest guide in a zip under `dist/`.

The editable model is in `art/Brawler.blend`. Use Solid shading with Vertex colors. Running Blender with `--background --factory-startup -P art/make_wreckshift.py` replaces the blend and `game/Brawler.glb`. Keep the panel names, wheel pivots and paint swatches when exporting by hand.

The previous colorful project and model are archived together in `archive/Wreckshift-Colorful-source.zip`. Extract into a separate directory to keep this version intact.
