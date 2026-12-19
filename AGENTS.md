# LockMute maintenance

Keep this a user-level, background-only Swift utility. Preserve unrelated work. No power assertions, preference edits, network access, microphone capture, private frameworks or elevated installation. Never lock, log out, reboot or make an already muted workstation audible during unattended tests.

- Review README.md for the installation, approval, recovery, limitations and acceptance procedures. main.swift owns session checks, serialized Core Audio listeners, snapshots, CLI and registration. Tests.swift exercises the same planner. Keep reads and writes off real-time audio threads.
- Preserve atomic write-before-mute, stable UID matching, volume-before-mute restoration, readback and disconnected-device recovery. Migrate old Codable data before schema changes. Do not commit private state, device IDs or diagnostics.
- Validate with plutil, zsh -n on each script, optimized swiftc and the test command. Keep preconditions enabled. Test actual behavior separately with consent for disruptive scenarios. Revalidate undocumented session keys after OS updates.
- Run ./uninstall.sh using the installed revision before changing identifiers. It unregisters and restores first. For a new ad hoc binary increment CFBundleVersion and the local.lockmute.v2 bundle suffix, and update local.lockmute.agent.v2 in the plist filename, Label, Swift, scripts and docs together. Keep the state directory stable. Prefer a stable signing identity if available in future.
- Run ./install.sh and verify SMAppService, launchctl PID, signature, journal permissions and idle use. If startup fails check approval and launchctl exit reason. Never bypass signing checks. Check duplicate rejection and restart only the identified job. Report untested routes and scenarios explicitly.
