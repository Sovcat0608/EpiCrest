EpiCrest beta 20 for WoW Forever (1.60.1, interface 16001) ships three downloads.

- **Core - `Epicast`** provides the shared addon engine and settings. Install this once.
- **Restoration Druid - `Epicast_Druid`** adds the animated Restoration crest and its spell effects.
- **Arcane Mage - `Epicast_Mage`** adds the animated Arcane crest and its spell effects.

Install Core and either or both class packs from this version. Extract each ZIP directly into `Interface/AddOns` so the folders are siblings. When upgrading from the old single-folder addon, replace its `Epicast` folder. Your existing SavedVariables keep your layout. Restart WoW after adding new addon folders and enable Core and your chosen packs.

Beta 20 updates Arcane with the Orbit Seal’s four Arcane Blast stack reactions, Ritual effects and cast warmup improvements. Use matching beta 20 Core and class packs. The Druid and Mage packs use the original Restoration and Arcane pixel-art icons.

This release uses the tested 384-pixel artwork tier for both crests. Individual Arcane effects can use higher source tiers at their authored sizes. Restoration includes the shared spell seals used in its casts. Both child addons declare `Epicast` as a required WoW dependency.
