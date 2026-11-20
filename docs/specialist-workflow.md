# Epicast specialist worktrees

Keep one long-lived **top-level Codex chat** per specialist. Give it an independent Git branch and checkout. The TOML files supply reusable custom agent definitions. A top-level chat adopts its role through the branch rule in AGENTS.md. Its conversation history lives in Codex and its recoverable work lives in Git.

## Repository and ownership

| Primary writer | Owned paths and responsibilities |
| --- | --- |
| Artist | `concepts/**` including registered master paintings, source sheets, masks and design references. `docs/image-generation-style.md` and `docs/segmented-crest-artwork.md` for visual direction. Supplies complete underpaint, attachment guides and design approval references. |
| Desktop Studio | `desktop-studio/**`, `prototypes/renderer/**`, `tools/casc-local.cjs` and its reader test `tools/test-casc-reader.cjs`. Native Qt controls and action bar, Lua host adapter, game data reader, model cameras, GPU compositor, editor imports/exports and parity checks. |
| Animation | `animation-rnd/**`, `prototypes/feather-cels/**`, `prototypes/feather-idle/**`, `tools/Build-RestorationSegments.py`, `tools/Pack-RestorationSegments.cjs`, `tools/restoration_shard_contacts.py` and the Restoration Idle preparation/capture tools. Owns extraction, motion guides, WAN jobs, registered cels, contact variants, atlas candidates and motion review. |
| Integrator (coordinating chat) | Root addon Lua/XML and TOC, shared `tests/**`, `Media/**`, `tools/restoration-segments.json`, `tools/crest-bakes.json`, shipping media manifests, CAS samplers in `tools/artwork/**`, package tooling, `AGENTS.md`, agent configs, this workflow and the interchange contract. Coordinates changes in remaining shared files. |

The addon is the rendering and binding reference. Desktop loads its Lua in TOC order and supplies FrameXML substitutes and a GPU renderer. Restoration's segment and contact tables and its TGA pages form a matched build. Animation develops the packer in its worktree. The integrator runs or promotes its reviewed output as one unit with the source manifest and test evidence. Artist owns new rest paintings. Animation may derive masks and registered moving plates in its own paths. A lasting change to an approved painting goes back to Artist.

## Worktrees and chat launch

On this workstation the sibling directory `F:\Work\WoW Addons\Epicast-worktrees` contains `integration`, `artist`, `desktop-studio` and `animation`. The original Epicast checkout contains ongoing development. The local checkpoint includes the desktop source, addon changes and tests. Existing private backups, scratch renders, caches, dependency environments and installed game files stay at their original locations. Reference an omitted large input by absolute path and SHA-256 when a task needs it.

Open each specialist chat by name in the sidebar. To launch these sessions on another workstation, first ensure the integration baseline and contract commits are available there. Run the following once from the Epicast repository for branches that do not exist yet. If the branches already exist, use `git worktree add <path> <branch>`. Use `git worktree list` first to locate existing checkouts.

```powershell
git worktree add -b specialist/artist ../Epicast-worktrees/artist team/integration
git worktree add -b specialist/desktop-studio ../Epicast-worktrees/desktop-studio team/integration
git worktree add -b specialist/animation ../Epicast-worktrees/animation team/integration
```

In Codex Desktop, open each existing worktree folder as a project, start a local chat there and name it **Epicast Artist**, **Epicast Desktop Studio** or **Epicast Animation**. Alternatively run each command in a separate terminal:

```powershell
codex -C ../Epicast-worktrees/artist "Act as the Epicast Artist. Read AGENTS.md and your branch role."
codex -C ../Epicast-worktrees/desktop-studio "Act as Epicast Desktop Studio. Read AGENTS.md and your branch role."
codex -C ../Epicast-worktrees/animation "Act as Epicast Animation. Read AGENTS.md and your branch role."
```

Record each chat ID or keep its sidebar entry. Reopen that entry or run `codex resume <session-id>` from its worktree. Creating another chat starts fresh conversation history. For ongoing tasks use one writer per checkout, and agree on a single editor for the same Figma frame, local Studio settings file or shared generated artifact. Keep working files under the assigned checkout and run build scripts with it as the working directory. Ownership is a collaboration agreement; Git worktrees share branch refs and do not enforce filesystem permissions.

## Handoff, review and integration

1. Commit a coherent change on the owner's branch. Hand off the commit ID, affected crest/layer IDs, manifest or source hashes, what to review and how to reproduce it. Send a path plus digest for large local evidence.
2. Artist checks the static composition and attachment overlay. Animation checks alpha edges, silhouette, pivot drift, contact shading, loop seam, one-shot return and Channel interruption at game display sizes. Desktop checks import/export, z order, placement, camera, scaling and state transitions where affected. Compare outputs at identical registered sizes.
3. In the integration worktree, inspect `git diff team/integration...specialist/<role>`. Merge reviewed commits, or cherry-pick a self-contained approved change. Resolve shared files once there. Review any contract change with both producers and consumers. Preserve stable layer IDs and existing bake formats through a compatible reader or an explicit migration.
4. Run `npm ci` when dependencies are absent, then `npm test` and `npm run audit` at integration. Validate affected handoff manifests as described in [the contract](asset-interchange.md). For desktop changes use the [native GPU integration test](../desktop-studio/README.md); use a private test session and the verified renderer build matching that checkout. Follow that guide for per-checkout dependencies. Do not rebuild into another specialist's vendor/cache or share a writable virtual environment. Check representative PNGs, decoded TGA frames and actual in-game rendering when the change depends on client behavior.
5. The integrator promotes reviewed commits to `main` after the combined checks. Merge the accepted baseline back into active specialist branches between tasks. Keep branches and chats for the next assignment. Package, install, push or publish only within the user's requested scope. Test reports distinguish automated checks, desktop GPU observation and actual game review.

## Shared RTX 5090 and local inference

Use the existing media gateway on loopback port 9092. Animation submits `POST /v1/videos/jobs`, records the returned ID, polls `GET /v1/videos/jobs/{id}` and verifies the downloaded `/artifact` against the reported SHA-256. Keep credentials in the existing local environment. The gateway owns the persistent queue and the machine-wide reservation at `E:\Local LLM\data\gpu-reservation.lock`. HTTP 409 means the requested operation conflicts with the active workload. Wait for release and retry. Check an existing job before resubmission after a disconnect. The gateway documents interrupted jobs and cancellation in its README.

Coordinate heavy desktop GPU tests and Artist image inference against the same GPU. Schedule an exclusive GPU review window with Animation, or have a cooperating local runner acquire the gateway's existing `GpuReservation` for the duration of the independent GPU process and release it on exit. Desktop's interactive renderer does not acquire that lock automatically. Keep the reservation around direct local inference; a client submitting a queued gateway job must let the gateway acquire it. CPU work can continue in all three checkouts. Use the installed models and existing service; never delete the lock file to displace another job.
