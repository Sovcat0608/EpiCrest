EpiCrest beta 20 for WoW Forever (1.60.1, interface 16001) ships three downloads.

- **Core - `Epicast`** provides the shared addon engine and settings. Install this once.
- **Restoration Druid - `Epicast_Druid`** adds the animated Restoration crest and its spell effects.
- **Arcane Mage - `Epicast_Mage`** adds the animated Arcane crest and its spell effects.

Install Core and either or both class packs from this version. Extract each ZIP directly into `Interface/AddOns` so the folders are siblings. When upgrading from the old single-folder addon, replace its `Epicast` folder. Your existing SavedVariables keep your layout. Restart WoW after adding new addon folders and enable Core and your chosen packs.

Beta 20 updates Arcane with the Orbit Seal’s four Arcane Blast stack reactions, Ritual effects and cast warmup improvements. Use matching beta 20 Core and class packs. The Druid and Mage packs use the original Restoration and Arcane pixel-art icons.

This release uses the tested 384-pixel artwork tier for both crests. Individual Arcane effects can use higher source tiers at their authored sizes. Restoration includes the shared spell seals used in its casts. Both child addons declare `Epicast` as a required WoW dependency.

## CurseForge Core publishing

Create a published GitHub Release with a `core-v<version>` tag from a commit that includes the Core workflow, and attach the verified `Epicast-<version>.zip`. GitHub Actions checks the published ZIP digest and WoW version, then submits only Core to project 1806184. CurseForge reviews the file before it becomes available. Use the GitHub-only marker to keep a release on GitHub.

For an existing release, use **Actions > CurseForge Core > Run workflow** with its tag. Leave **Upload** unchecked to verify the ZIP, or select **Upload** to submit it after checking the CurseForge author file list for that version. The Actions run records the new file ID.

After matching Core becomes available, publish the class release using the separate `v<version>` tag described below.

## CurseForge class packaging

Push a version tag such as `v0.1.0-beta.20` after committing the optimized shipping directories and matching Core and class build versions. GitHub Actions packages Restoration and Arcane from the tagged `distribution/Epicast_Druid` and `distribution/Epicast_Mage` directories. It checks the TOCs, class registration, referenced files, texture content and the 200,000,000-byte Arcane limit, both downloaded and unpacked.

Publishing the corresponding GitHub Release submits the two validated class ZIPs to CurseForge. For a GitHub-only release, include the hidden marker `<!-- epicrest:github-only -->` in the release notes. Packaging validation still runs. Publish matching Core separately before releasing the class packs. Each upload declares Core (1806184) as a required dependency. Ordinary commits and draft releases do not publish. Beta 19 was submitted manually and is excluded from automatic uploads.

Use **Actions → CurseForge class packs → Run workflow** with an existing release tag to test the build and check the upload credential without publishing. Configure the repository Actions secret `CURSEFORGE_API_TOKEN` with a dedicated CurseForge author upload token. The CurseForge Source tab links to GitHub. Whole-repository packaging stays disabled because this repository contains Core, both class packs and development assets.

Each upload job records its CurseForge file link in its run summary. If one class fails, rerun only the failed job. After an ambiguous network error, check the project's Files page for that version before retrying. [CurseForge upload API](https://support.curseforge.com/support/solutions/articles/9000197321-curseforge-upload-api)
