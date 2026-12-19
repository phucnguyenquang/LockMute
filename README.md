# LockMute

LockMute silences the current default output and system alert output during screen lock. It leaves power, network, applications, notification settings and microphones alone. It cannot keep a sleeping computer awake.

## Install and manage

From this directory on this Apple silicon Mac with Swift command line tools, run `./install.sh` as the desktop user. The script builds optimized arm64 Swift, signs locally with an ad hoc hardened-runtime signature, tests the control logic, installs in `~/Applications/LockMute.app`, and registers an embedded Aqua LaunchAgent using SMAppService. No separate login launcher is needed. Leave the bundle in place. Opening it manually only runs diagnostics.

Check System Settings → General → Login Items & Extensions → Allow in the Background for LockMute or its local developer entry. Allow it if macOS requires approval. Disabling the item stops automatic recovery too. **Unlock and let audio restore before disabling.**

```sh
bin="$HOME/Applications/LockMute.app/Contents/MacOS/LockMute"
"$bin" status
launchctl print "gui/$UID/local.lockmute.agent.v2"
"$bin" test
```

Check for enabled and a running PID. Numeric service values 0, 2 and 3 indicate unregistered, approval required and missing respectively. Status lists default media and system IDs in order, then writable readable controls per output. A single value can represent a master control. Empty arrays mean no usable control of that kind was found. Partial channel coverage with no full alternative is unsupported. Only MacBook Pro Speakers were present at installation. Both master controls were available.

## How it works

A main run loop serializes distributed screen lock/unlock notifications, workspace wake events and Core Audio device, default route, mute and volume callbacks. The session dictionary is checked on reconciliation, including at startup, so a notification alone cannot command an unmute. Display sleep alone is ignored. Unknown session initialization is retried. Audio events coalesce briefly and incomplete device changes get bounded retries. There is no periodic audio scan during normal idle operation.

Before changing a supported route, LockMute atomically records its stable Core Audio UID, writable mute/volume values and chosen method in `~/Library/Application Support/LockMute/state.json`. The user-only directory also contains an advisory instance lock. Existing snapshots survive duplicate events and process death. The agent prefers mute and falls back to zero volume with complete master or channel coverage. Unlock restores volume before mute, verifies by reading back and removes restored entries. It never switches your selected route. Disconnected devices retain pending settings until available. A later reconnection can therefore restore older values. Changes made during lock can be overwritten.

launchd KeepAlive restarts an unexpectedly terminated agent with throttling. Cold starts can take several seconds during Core Audio initialization. A stopped or disabled service cannot restore audio until restarted or manually restored.

## Limits

The distributed notification names and CG session dictionary keys are undocumented conventions and can change. Missing lock keys in a logged-in session are interpreted as unlocked. Missed events, fast user switching, driver resets, changing channel layouts and transient route changes can cause delays or missed muting. Audio already buffered may play. Hardware-only outputs, some HDMI or digital devices, independent app routes, calls using a separately selected device and sounds generated on another device can bypass this utility. Zero volume depends on driver behavior. Reported writable controls do not prove audible silence. A rejected mute write is retried without forcing a different method. A device without a readable UID cannot be tracked. No call interception or notification filtering is performed.

## Acceptance tests

Use low levels, a non-sensitive audio sample and a second person or device for listening if needed. Save your starting settings. Wait for each restore before the next test.

1. Set speakers to a low audible level. Play audio, press Control–Command–Q, verify silence and unlock. Verify exact prior volume and mute.
2. Repeat with mute on. Verify it stays muted.
3. Repeat several cycles and change volume during lock. Verify the first saved values return.
4. Let the display sleep. If the session remains unlocked, audio should continue. If macOS locks immediately this test is inconclusive. Leave security settings unchanged.
5. Record AirPods settings first. Connect during lock, disconnect, unlock and reconnect. Check both devices independently.
6. Repeat with each USB, Bluetooth or HDMI device. Check status and listen for leakage on switches. Include a separate alert route if already configured.
7. With consent, arrange a notification, FaceTime and relayed iPhone call during lock. Listen at the Mac and headset. Check normal sounds after unlock.
8. During lock, from an existing remote session run `launchctl kill SIGKILL gui/$UID/local.lockmute.agent.v2`. Verify a new PID, unchanged journal and restoration after unlock.
9. When work can be interrupted, log out and in, then restart separately. Check startup and audio each time.
10. Observe an existing agent's timestamped progress and network heartbeat across a lock while the Mac is awake. Check for gaps.
11. Verify the Settings entry and running job after login without manually opening LockMute.

## Troubleshooting, removal and updates

Run `./uninstall.sh` while unlocked. It unregisters, waits for launchd removal, restores audio, moves the bundle to Trash and removes its state files. If restoration is pending, reconnect missing devices and rerun. Running removal while locked may make sound audible. For recovery with the service stopped, use `"$bin" restore` while unlocked. Use `"$bin" register` to resume. If JSON is damaged, preserve a copy and recover prior values manually before moving it aside. Never erase a live journal.

After a code change uninstall the old build first, then install and check the PID. An enabled item with OS_REASON_CODESIGNING may reflect a cached ad hoc signing hash. Verify with `codesign --verify --strict ~/Applications/LockMute.app`. For changed local builds use a fresh matching bundle and job identifier revision as described in AGENTS.md. Avoid resetting system login databases. Recheck the acceptance tests after macOS updates.
