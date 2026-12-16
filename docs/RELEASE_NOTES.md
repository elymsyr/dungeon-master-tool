# Release Notes

## Dungeon Master Tool v20.0.1 — Table Helpers

**Release date:** December 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/stable-v20.0.1) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

A small release for the table. The battle map can show chessboard-style grid coordinates, copies of the same monster in an encounter are numbered, and the session event log can be hidden on desktop. A `.dmtz` export of a synced world now carries all its images. Your data is not changed, so this version installs over v20.0.0.

---

### Battle map and combat

#### Grid coordinates
A new **Coordinates** switch next to **Grid** in the battle map toolbar labels the grid like a chessboard: letters (A, B… Z, AA…) along the top edge and numbers along the left edge. The DM map and the player view show the same labels, so everyone names the same cell. The labels stay on screen while you pan, and they are hidden when cells are too small to read. Off by default.

#### Numbered monster copies
Adding the same card to an encounter twice now numbers the copies: the first one becomes *Cultist 1* and the new one *Cultist 2*. The numbers show in the combat tracker, on the map tokens and in the event log. Numbering continues after the highest number still in the encounter, so names do not repeat after a deletion. Player characters are never numbered.

#### Event log toggle on desktop
The show/hide button for the event log in the Session tab now appears on desktop too, so the log no longer has to cover the corner of the battle map.

---

### Smaller improvements

- **l10n** — new keys for the coordinates switch and the export messages in English, Turkish, German and French.

---

### Bug fixes

- **`.dmtz` export** — exporting a synced world from a device that had not opened every image yet left most images out of the file. Missing images are now downloaded during the export, with progress shown on the export card; any that cannot be downloaded are counted in the message at the end instead of being dropped silently.

---

### Upgrade notes

- **App version bump:** `20.0.0` → `20.0.1`.
- **No data migration.** Installs over v20.0.0.
- **iOS and macOS:** iOS builds are still not signed with an Apple developer account and macOS builds still need the `xattr` command; the steps are on the website.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Free templates (beta)** — no multiplayer or marketplace; the character creation guide is not translated; item charges are not a pool resource.
- **Map pin labels and the combat log are not translated**: a map pin keeps the name it had when it was placed, and combat log lines stay in English.
- **The 3D dice can be slow on some phones**: the dice use a lighter look on phones, but this has not been checked on a real device yet. The first roll from the character sheet, without opening the dice menu first, can pause briefly.
- **Links inside a copied package point to the original**: in a copy of a package, a link to another card written inside text still opens the card in the source package.
- **A player's mind map does not reach their second device**: a player's own mind map in a world stays on the device where it was made.
- **Battle map display toggles are inconsistent**: helpers such as *Show all HP* and *Clean tokens* each behave in their own way. They will be moved to a single standard.
- **Banning is not possible**: you cannot hide SRD content from players ("there is no Fireball in this world"). Sharing marks only add content. They cannot take it away.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v20.0.0 — Your Own Rules

**Release date:** 8 December 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/stable-v20.0.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

This is the first stable release of Dungeon Master Tool. You can now build your own game system and run a world on it, with character sheets, level up and rests that follow your rules. Players who join an online world are approved by the DM, the help is now a wiki inside the app, and supporters get badges next to their names. Your data is not changed, so this version installs over v19.1.1 and over the v20.0.0 release candidates.

---

### Highlights

- **Your own templates (beta)** — define your own categories, fields, layouts, tables and level tables, and build worlds and packages on them.
- **Custom Character sheets for your system** — grants, a resource pool, level up, rest buttons and a step-by-step creation guide, all from your template.
- **SRD 5.2.1 as a free template** — a ready-made template and package you can copy and change.
- **Join requests** — the DM approves each player who joins with an invite code.
- **Help wiki** — the in-app help is now a wiki with a contents tree and linked pages.
- **Supporter badges** — a badge next to your name for starring the project on GitHub or supporting it on Patreon.

---

### Your own rules (beta)

#### Templates
Open **Templates**, then copy the SRD free template or start from an empty one. Worlds and packages built on your template follow its categories and fields. Rules are not applied automatically: the app moves cards and numbers the way the template says, and you read the rest.

#### Characters and combat
The character sheet, level up, rests and encounter columns come from your template. Each class-like category can level on its own or together with the character. Dice fields on a card roll with the 3D dice when you tap them.

#### SRD 5.2.1 free template
The ready-made template and package carry the SRD 5.2.1 content. Copy them and change anything, or play them as they are. No account or network needed.

#### Beta limits
Worlds and packages on your own template stay on your device: no multiplayer, and the packages cannot go to the marketplace. The format may still change; your templates, worlds and packages will be carried over, never dropped.

---

### Online play and the second screen

#### Join requests
Entering an invite code now sends a request. The player joins after the DM accepts it.

#### Casting and projection
Battle maps now show on a cast screen, and the projection window on Linux no longer stays black.

---

### Help and notifications

#### Help wiki
The help dialogs are replaced by one wiki with a contents tree and linked pages. It is in English and Turkish; German and French show the English pages.

#### Notifications
You can read notifications without an account, and they can show banners and images.

---

### Supporters and badges

- **GitHub badges** — *Stargazer* for starring the repository, *Pathfinder* for forking it, *Contributor* for two of your issues closed as completed. You can hold several. Link your GitHub account in the app (signing in with GitHub links it already); if you have no linked account, a public email that matches works too.
- **Patreon badge** — every tier, Free included, earns one. Link your Patreon account, or use the same email, and the badge is added automatically. Tiers unlock no features.
- **Profile** — choose which badges show next to your name in **Profile settings**.

---

### Smaller improvements

- **Copy a card** — a new **Copy** button in edit mode makes your own copy of a card.
- **SRD and package cards** — editing one in a world now changes that card instead of making a copy. Package updates no longer reach an edited card.
- **Support screen** — a section for promoted links, and the Patreon tiers and badge steps in one place.
- **Mind map** — node text now picks a readable color for its background.
- **Android** — a Play-ready `.aab` is built alongside the `.apk`.
- **Website** — the site is now at dungeon-master-tool.com.
- **l10n** — new keys in English, Turkish, German and French.

---

### Bug fixes

- **Scrolling** — character sheets, cards and the marketplace no longer jump or change speed while scrolling.
- **Casting** — battle maps not showing on a cast screen is fixed.
- **Linux** — a black screen in the projection window is fixed.
- **Privacy** — moderation and presence details are no longer visible on public profiles.
- **Security** — fixes from a security audit: stricter checks on the asset server's sign-in tokens and size limits on imported files.
- **Guest accounts** — signing in no longer takes over a guest database that only holds the starting data.

---

### Deprecations & removals

- **Help dialogs** — replaced by the help wiki.

---

### Upgrade notes

- **App version bump:** `19.1.1` → `20.0.0`. The app is stable from this version on; it no longer says Beta.
- **Release candidates:** the app did not offer v20.0.0 to the release candidate builds. If you run one, download v20.0.0 manually.
- **Back up first:** export your worlds as `.dmtz` before you install, as you would before any big update.
- **iOS and macOS:** iOS builds are still not signed with an Apple developer account and macOS builds still need the `xattr` command; the steps are on the website.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Free templates (beta)** — no multiplayer or marketplace; the character creation guide is not translated; item charges are not a pool resource.
- **Map pin labels and the combat log are not translated**: a map pin keeps the name it had when it was placed, and combat log lines stay in English.
- **The 3D dice can be slow on some phones**: the dice use a lighter look on phones, but this has not been checked on a real device yet. The first roll from the character sheet, without opening the dice menu first, can pause briefly.
- **Links inside a copied package point to the original**: in a copy of a package, a link to another card written inside text still opens the card in the source package.
- **A player's mind map does not reach their second device**: a player's own mind map in a world stays on the device where it was made.
- **Battle map display toggles are inconsistent**: helpers such as *Show all HP* and *Clean tokens* each behave in their own way. They will be moved to a single standard.
- **Banning is not possible**: you cannot hide SRD content from players ("there is no Fireball in this world"). Sharing marks only add content. They cannot take it away.

---

### Support the project

Dungeon Master Tool is free and open source, and it stays that way. If it saves you prep time:

- **Star it on GitHub** — stars help other DMs find it. Link your GitHub account in the app and you get the *Stargazer* badge.
- **Help put it on the App Store** — Patreon pledges go first to the $99 a year Apple developer account, so the app can be installed from the App Store on iPhone, iPad and Mac. Tiers unlock no features; the only extra is a badge.
- **Also:** [thanks.dev](https://thanks.dev/u/gh/elymsyr) · [GroupFinder library](https://groupfinder.eu/library/dungeon-master-tool)

[Star on GitHub](https://github.com/elymsyr/dungeon-master-tool) · [Patreon](https://www.patreon.com/elymsyr)

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v19.1.1 — Copies That Keep the Original (Beta)

**Release date:** October 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v19.1.1) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

This is a bug-fix release. Copying a world no longer empties the original, and downloading the same world or package twice no longer empties the first download. Card edits made in quick succession are no longer lost. Your data is not changed, so this version installs over v19.1.0.

---

### Bug fixes

- **Copying a world** — copying a world moved its cards and sessions to the copy and left the original empty. This is fixed. The copy now also takes the world's images, PDFs, attachments and package links, and links inside text point to the copy's own cards.
- **Downloading a world twice** — downloading the same world from **Marketplace** or **Marketplace → Official** a second time emptied the first download. This is fixed: each download is its own world.
- **Downloading a package twice** — downloading the same package a second time renamed the first one and moved its cards to the new one. This is fixed. Installing an official package as a copy is covered too.
- **Lost card edits** — a second edit made right after the first (typing a name, then the description) could replace the first edit. This is fixed: both are kept.
- **Editing SRD and package cards** — the first edit of an SRD or package card makes your own Homebrew copy. An edit made at that moment could overwrite the copy's first edit and set its source back to the original. This is fixed.
- **Images in an imported world** — images inside text could break when a `.dmtz` world was imported on another device. This is fixed.

---

### Upgrade notes

- **App version bump:** `19.1.0` → `19.1.1`.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Map pin labels and the combat log are not translated**: a map pin keeps the name it had when it was placed, and combat log lines stay in English.
- **The 3D dice can be slow on some phones**: the dice use a lighter look on phones, but this has not been checked on a real device yet. The first roll from the character sheet, without opening the dice menu first, can pause briefly.
- **The asset server accepts a sign-in token that names no issuer**: it rejects a token from the wrong issuer but lets one with no issuer through. The risk is low, because the token's signature is still checked and forging one needs the sign-in provider's signing key.
- **Links inside a copied package point to the original**: in a copy of a package, a link to another card written inside text still opens the card in the source package.
- **A player's mind map does not reach their second device**: a player's own mind map in a world stays on the device where it was made.
- **Battle map display toggles are inconsistent**: helpers such as *Show all HP* and *Clean tokens* each behave in their own way. They will be moved to a single standard.
- **Banning is not possible**: you cannot hide SRD content from players ("there is no Fireball in this world"). Sharing marks only add content. They cannot take it away.

---

### For developers

- **Ids across worlds** — `world_entities` and `world_sessions` stay keyed by `id` alone; any path that opens a world from foreign content must call `CampaignRepository.claimIds` first, or the new world loses those rows.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v19.1.0 — Pictures in Your Notes (Beta)

**Release date:** October 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v19.1.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

This release lets you put images inside any text field, between the lines you write. The battle map token menu can now add conditions and remove a token, and the encounter panel can be resized. Worlds open faster, and the app's fonts now come with the app instead of being downloaded. Your data is not changed, so this version installs over v19.0.0.

---

### Notes and descriptions

#### Images inside your text
Type `@image` in any text field (`@resim` in Turkish, `@bild` in German) and pick **Add image**. You can take an image from any card that has one (its portrait, header or other image fields) or upload one from your device. The image sits on its own line, between the paragraphs around it.

- In edit mode each image has a width slider under it and a delete button in its top right corner.
- An image you embed this way counts as in use, so cleaning up unused media does not delete it.
- When you project a card, images inside its description are left out.

---

### Session and battle map

#### More actions on a token
Right-click a token (long-press on a phone) to add a condition to it or to remove it from the encounter. The condition picker is the same one the encounter panel uses, and a removal can be undone.

#### A resizable encounter panel
Drag the edge of the encounter panel to make it wider or narrower.

---

### Smaller improvements

- **Character builder** — moving to the next or previous step, or tapping a step's title, now scrolls the new step to the top in one smooth move instead of jumping into empty space.
- **Faster world opening** — opening a world takes much less time, and the SRD content is prepared during the splash screen.
- **Fonts** — the app's fonts now ship with the app and work offline from the first launch. Their licence is on the licence page.
- **Player screen** — the fog of war is drawn once per change instead of on every frame, so the player's map is smoother.
- **Smoother typing** — the character editor no longer redraws the whole sheet on every key press, and searching the card sidebar is faster.
- **Images** — images from the web in text fields and player avatars use less memory.
- **Offline worlds** — a world that is not online no longer prepares online media when it opens.
- **l10n** — new keys for adding images to text fields, in English, Turkish, German and French.

---

### Bug fixes

- **Battle map** — a token dragged to the left of or above the map could not be clicked or dragged back. This is fixed.
- **Player screen** — a fog of war change could fail to reach the player's screen when it did not change the size of the fog data. This is fixed.

---

### Upgrade notes

- **App version bump:** `19.0.0` → `19.1.0`.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Map pin labels and the combat log are not translated**: a map pin keeps the name it had when it was placed, and combat log lines stay in English.
- **The 3D dice can be slow on some phones**: the dice use a lighter look on phones, but this has not been checked on a real device yet. The first roll from the character sheet, without opening the dice menu first, can pause briefly.
- **The asset server accepts a sign-in token that names no issuer**: it rejects a token from the wrong issuer but lets one with no issuer through. The risk is low, because the token's signature is still checked and forging one needs the sign-in provider's signing key.
- **Copying a world empties the original**: after a copy, the cards move to the copy and the source world is left empty. Until this is fixed, export the world to `.dmtz` instead of copying it.
- **A player's mind map does not reach their second device**: a player's own mind map in a world stays on the device where it was made.
- **Battle map display toggles are inconsistent**: helpers such as *Show all HP* and *Clean tokens* each behave in their own way. They will be moved to a single standard.
- **Banning is not possible**: you cannot hide SRD content from players ("there is no Fireball in this world"). Sharing marks only add content. They cannot take it away.

---

### For developers

- **Markdown images** — stored as `![alt](dmt-img:<encoded ref>)` with an optional width percentage in the title (`"50%"`); the unused-media sweeper counts these refs.
- **Fonts** — theme and dice fonts are subsetted into `assets/fonts/` by `tool/fonts/bundle_fonts.py`; `GoogleFonts.config.allowRuntimeFetching` is off.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v19.0.0 — In Your Language (Beta)

**Release date:** October 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v19.0.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

This release brings the whole SRD 5.2.1 into Turkish. Spells, monsters, magic items, classes, species, feats and rules can now be shown in Turkish, with a new setting that is separate from the app language. Movement trails on the battle map now stay for the whole round. Your data is not changed: cards are still stored in English, so this version installs over v18.5.1.

---

### Highlights

- **SRD content in Turkish** — all 6,404 texts of the SRD 5.2.1 pack can be shown in Turkish.
- **A separate SRD language setting** — choose the language of SRD content in **Settings → SRD Content Language**, apart from the app language.
- **Trails for the whole round** — every token moved this round keeps its trail and distance until the next round, for the DM and every player.

---

### SRD content in Turkish

#### The whole SRD, in your language
Set **Settings → SRD Content Language** to **Türkçe** and every SRD card shows in Turkish: names, descriptions, field labels, monster actions and spell text. Terms follow the official Turkish Baldur's Gate 3 and Baldur's Gate: Enhanced Edition translations, so they match what Turkish players already know. Your data is not changed: cards are still stored in English, and switching back to English shows English at once.

#### A setting of its own
The SRD content language is separate from the app language and defaults to English. You can use the app in Turkish and keep SRD content in English, or the other way round.

#### Every player sees their own language
Each device shows SRD content in its own SRD language. If the DM reads SRD in Turkish and a player reads it in English, the player sees the shared cards and the battle map in English, and the DM sees them in Turkish. The DM's second window and screencast follow the DM's language.

#### Where it shows
Card lists and cards, the card picker and preview, the character sheet (ability scores, saving throws, skills, class resources, header chips), the character builder, level-up choices, the combat tracker and battle map tokens, conditions, the mind map, and everything projected to players.

- Search finds a card by its English or its Turkish name ("Fireball" and "Ateştopu" both work).
- Only original SRD cards are translated. A homebrew copy of an SRD card, a card from another pack, or a name you typed yourself (a renamed monster like "Goblin 2") stays as you wrote it.

---

### Battle map

#### Trails for the whole round
Every token moved this round, by the DM or by a player, keeps its dashed trail and its distance until the next round starts, or until combat starts or ends. The DM and every player see the same trails. Undo takes back the last drag of the token that was moved most recently.

- A new **Clear Trails** button removes all trails, on desktop and on phones. **Clear All** also clears the trails.

---

### Smaller improvements

- **Codex** — the **Database** tab is now called **Codex** (Kodeks in Turkish, Kodex in German).
- **Character builder** — the help text now says "character builder" instead of "wizard", so it is not confused with the Wizard class.
- **Level-up choices** — "Pick 2 spells", "Choose a subclass" and the other level-up labels, plus the spell summary in the level-up window, are now translated.
- **Character list** — the HP and AC chips are labeled in your language.
- **Turkish headings** — upper-case headings now write "İ" correctly in Turkish ("KABİLİYET", not "KABILIYET").
- **Turkish terms** — the Turkish app text now uses the same terms as the SRD translation (for example Öncelik, Kısa/Uzun Dinlenme, Yetkinlik Katkısı).
- **Battle map, player** — the player's `ft · m` label sits on a dark box like the DM's.
- **Battle map color button** — on phones it lines up with the other tool buttons. On desktop it has no caption, like the buttons next to it.
- **Settings** — Settings opens faster: the dice theme list no longer draws a 3D d20.
- **l10n** — new keys for the SRD content language setting, Clear Trails, level-up choice labels, the level-up spell summary and the HP / AC / proficiency bonus labels in English, Turkish, German and French.

---

### Bug fixes

- **Cards** — closing a card right after typing could lose the last edit, including a change to a schema field. This is fixed.

---

### Deprecations & removals

- **Dice preview in Settings** — the 3D d20 above the dice theme list is gone. Pick a theme and roll to see it.

---

### Upgrade notes

- **App version bump:** `18.5.1` → `19.0.0`.
- **SRD in Turkish:** SRD content stays in English until you pick **Türkçe** in **Settings → SRD Content Language**. Each device keeps its own choice.
- **Online groups:** the DM and the players should all update. A player on an older version does not see the round's trails.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Map pin labels and the combat log are not translated**: a map pin keeps the name it had when it was placed, and combat log lines stay in English.
- **The 3D dice can be slow on some phones**: the dice use a lighter look on phones, but this has not been checked on a real device yet. The first roll from the character sheet, without opening the dice menu first, can pause briefly.
- **The asset server accepts a sign-in token that names no issuer**: it rejects a token from the wrong issuer but lets one with no issuer through. The risk is low, because the token's signature is still checked and forging one needs the sign-in provider's signing key.
- **Copying a world empties the original**: after a copy, the cards move to the copy and the source world is left empty. Until this is fixed, export the world to `.dmtz` instead of copying it.
- **A player's mind map does not reach their second device**: a player's own mind map in a world stays on the device where it was made.
- **Battle map display toggles are inconsistent**: helpers such as *Show all HP* and *Clean tokens* each behave in their own way. They will be moved to a single standard.
- **Banning is not possible**: you cannot hide SRD content from players ("there is no Fireball in this world"). Sharing marks only add content. They cannot take it away.

---

### For developers

- **Display-only translation** — tables live in `assets/srd_l10n/<lang>/<scope>.json` (English text → translation); `ContentTranslator` applies them at render time, only to cards where `isSrdCard` holds. Data, refs and the rules engine never see a translation. The language is `UiState.srdLanguage`.
- **Projection** — payloads stay English and carry scopes (`EntitySnapshot.parts` / `srd`, `TokenSnapshot.nameScope`); each receiver translates. `BattleMapSnapshot` v6 replaces `trail` with `trails` (one per token moved this round).
- **CI guard** — `test/tool/srd_l10n_coverage_test.dart` fails on any SRD text without a translation and on any table key no longer in the source; `tool/srd_l10n/bin/check_pairs.dart` validates every pair. After changing SRD text, run `dart run tool/srd_l10n/bin/extract.dart` and translate the new keys.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v18.5.1 — Shared Trails (Beta)

**Release date:** October 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v18.5.1) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

This release makes movement trails on the battle map the same for everyone at the table, and makes drawing on the battle map feel like drawing on the mind map. When the DM moves a token, players now see its trail too. A player's quick moves keep their real shape on every screen, and undo works the same way on both sides. Your data is not changed, so this version installs over v18.5.0.

---

### Battle map

#### Everyone sees the same trail
When the DM moves any token, the dashed trail and its `ft · m` distance label now appear on every player's screen, not only the DM's. When a player moves their own token on their turn, the trail follows the exact path they dragged. A circle drawn quickly stays a circle instead of turning into a triangle. A hidden token's trail is never shown to players.

#### Undo stays in step
A player's undo button now takes back their last drag, the same step as the DM's undo button, instead of jumping back to where the turn started. When either side undoes a move, both screens show the same result. A player's screen no longer keeps showing its own position after the DM has undone the move.

#### Drawing like the mind map
On the battle map, two fingers now pan and zoom in every tool, including the pen, fog, rulers, area templates and shapes. A second finger on the screen cancels the stroke you started and moves the map instead. A pen stroke starts exactly where you touch, and its line is smoothed like a mind map stroke. Players see the same smooth lines.

- After you draw with a stylus, a finger only pans and zooms, so your palm does not draw.
- A single tap no longer leaves an empty stroke or a zero-length ruler behind.

---

### Smaller improvements

- **Battle map color button** — the color circle is smaller and has a **Color** label under it, on desktop and in the phone tool sheet.
- **Trails** — trails are drawn as smooth curves and follow the drag more closely.
- **Dice preview** — the dice preview in the settings loads faster.
- **l10n** — new key for the color label in English, Turkish, German and French. The "Back to where your turn started" tooltip is replaced by "Undo move".

---

### Bug fixes

- **Battle map, online** — trails of tokens the DM moved did not appear on players' screens. This is fixed.
- **Battle map, online** — a player's quick moves showed up on the DM's screen as straight lines between a few corners. This is fixed.
- **Battle map, online** — when the DM undid a player's move, the player could keep seeing their own position for a few seconds, and their next drag could continue from the wrong place. This is fixed.

---

### Upgrade notes

- **App version bump:** `18.5.0` → `18.5.1`.
- **Online groups:** the DM and the players should all update. Mixed versions still play together, but smooth player trails and the shared undo only work when everyone is on v18.5.1 and the server has been updated.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **The 3D dice can be slow on some phones**: the dice use a lighter look on phones, but this has not been checked on a real device yet. The first roll from the character sheet, without opening the dice menu first, can pause briefly.
- **The asset server accepts a sign-in token that names no issuer**: it rejects a token from the wrong issuer but lets one with no issuer through. The risk is low, because the token's signature is still checked and forging one needs the sign-in provider's signing key.
- **Copying a world empties the original**: after a copy, the cards move to the copy and the source world is left empty. Until this is fixed, export the world to `.dmtz` instead of copying it.
- **A player's mind map does not reach their second device**: a player's own mind map in a world stays on the device where it was made.
- **Battle map display toggles are inconsistent**: helpers such as *Show all HP* and *Clean tokens* each behave in their own way. They will be moved to a single standard.
- **Banning is not possible**: you cannot hide SRD content from players ("there is no Fireball in this world"). Sharing marks only add content. They cannot take it away.

---

### For developers

- **Trail broadcast** — `BattleMapSnapshot` v5 adds `trail` (per-drag RDP-simplified, stops kept exact) and `moveAck`; `ProjectionController.updateBattleMapTrail` patches both.
- **Turn moves** — `move_turn_token` now takes the points walked (`p_path`), a step kind (`p_kind`: move / new drag / undo) and a sequence number (`p_seq`). The DM acks the last applied number in `moveAck`, and the player drops its optimistic state once acked. `TurnMoveSender` steps down to older server signatures on `PGRST202`.
- **Pen input** — battle map drag tools use raw pointer events like the mind map pen; `buildStrokePath` / `simplifyStroke` moved to `presentation/utils/stroke_path.dart`.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v18.5.0 — One Table (Beta)

**Release date:** October 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v18.5.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

This release turns the Session tab into one screen: the battle map fills it, and the encounter panel and event log sit on top. Online players' dice rolls now show up in the DM's event log. When a player moves their token on their turn, the dashed trail now appears on the DM's screen and the player's screen too. Players can view the world's settings without being able to change them. Your data is not changed, so this version installs over v18.4.0.

---

### Session

#### The session is the battle map
The Session tab no longer has the Notes / Battle Map / Player / Stats sub-tabs. The battle map takes the whole screen, and the encounter panel opens from the left. On a desktop or tablet it starts open; on a phone it starts closed so it does not cover the map. The combat buttons sit above the map. The event log sits in the bottom right corner like a game chat.

- Drag a card from the sidebar onto the map: it joins the encounter, and its token is placed where you dropped it.
- The player screen preview is now a window. Open it from the projection menu or from the **View** button on the snackbar.
- On a phone, a button in the combat bar shows or hides the event log.

#### Dice rolls in the event log
Every dice roll now goes into the session's event log. The DM's own rolls go in directly. An online player's rolls reach the DM's log too. Ability checks and saving throws are labelled with the character's name, for example *Dexterity saving throw*.

---

### Online play

#### Players see their turn's trail
When a player moves their own token on their turn, the same dashed trail and `ft · m` distance label appear on the DM's screen and on the player's screen. **Back to where your turn started** removes the trail along with the move.

#### World settings for players
A player in an online world can now open the world's settings from the info button in the top bar. They can see the name, description, cover and packages, but cannot change anything. The marketplace panel is not shown to them.

---

### Smaller improvements

- **Player screen** — the theme and language menus in the player's top bar are replaced by an **App settings** entry, which opens the same settings as the hub.
- **Battle map on phones** — the mobile toolbar and its sheet take less space.
- **l10n** — new keys for the dice log labels and the event log button, in English, Turkish, German and French; 13 unused session keys were removed.

---

### Deprecations & removals

- **Session Notes tab** — removed together with the other session sub-tabs. Notes you already wrote are kept with the session, but they are no longer shown. Use the event log or a card for notes.
- **Session Stats tab** — removed. You can still change HP and other stats from the encounter panel rows.

---

### Upgrade notes

- **App version bump:** `18.4.0` → `18.5.0`.
- **Online groups:** v18.5.0 works with v18.4.0. A player's dice rolls reach the DM's log only when the player is on v18.5.0.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **The 3D dice can be slow on some phones**: the dice use a lighter look on phones, but this has not been checked on a real device yet. The first roll from the character sheet, without opening the dice menu first, can pause briefly.
- **The asset server accepts a sign-in token that names no issuer**: it rejects a token from the wrong issuer but lets one with no issuer through. The risk is low, because the token's signature is still checked and forging one needs the sign-in provider's signing key.
- **Copying a world empties the original**: after a copy, the cards move to the copy and the source world is left empty. Until this is fixed, export the world to `.dmtz` instead of copying it.
- **A player's mind map does not reach their second device**: a player's own mind map in a world stays on the device where it was made.
- **Battle map display toggles are inconsistent**: helpers such as *Show all HP* and *Clean tokens* each behave in their own way. They will be moved to a single standard.
- **Banning is not possible**: you cannot hide SRD content from players ("there is no Fireball in this world"). Sharing marks only add content. They cannot take it away.

---

### For developers

- **Dice log** — the seventh subscribed table `world_dice_rolls`; a player writes through the `log_dice_roll` RPC and only the DM reads it (`dice_log.dart`).
- **Session screen** — `session_screen.dart` is now map + overlays; the sub-tab and splitter state in `ui_state_provider.dart` is gone. `CombatState.sessionNotes` is still saved but has no editor.
- **Remote trail** — `_applyTokenDelta` treats a token that lands somewhere other than its state position as a remote move and extends the trail.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v18.4.0 — Your Turn (Beta)

**Release date:** October 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v18.4.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

This release lets online players move their own token on their turn. A dragged token now leaves a trail that shows how far it walked, and the last move can be undone. The battle map pen gets the same colour picker as the mind map pen. Your data is not changed, so this version installs over v18.3.0.

---

### Online play

#### Players move their own token on their turn

When you show a battle map to your online players and the encounter reaches a character that a player owns, that player can drag their own token. There is no request to approve: the move appears on your screen and on every player's screen as it happens.

- The player sees a **Your turn** band and a green ring on their token. **Back to where your turn started** puts the token back where it stood when the turn began.
- Only the token whose turn it is can be moved, and only by its owner. When the turn passes, the player can no longer move it.
- A hidden token cannot be moved by its player, because the player cannot see it.
- If grid snapping is on, the player's move snaps to the grid like yours.

---

### Battle map

#### Movement trail

While you drag a token, it leaves a dashed trail behind it: green for players, amber for NPCs, red for monsters. A label next to the token shows the distance walked in feet and metres, with diagonals counted the same way as the grid's distance rule.

- Moving the same token again continues the count. Moving another token or starting a new round starts again.
- **Undo move**, next to **Navigate** in the toolbar, takes back the last drag.

#### Pen colour

The battle map now has a colour button next to **Draw**, with the same colours and colour picker as the mind map pen. The colour is used for pen lines, area templates and shapes.

---

### Smaller improvements

- **l10n** — new keys for the battle map pen colour, *Undo move*, *Your turn* and *Back to where your turn started*, in English, Turkish, German and French.

---

### Bug fixes

- **Battle map** — a token drag interrupted by the system (for example a cancelled touch) now ends the drag instead of leaving it stuck.

---

### Upgrade notes

- **App version bump:** `18.3.0` → `18.4.0`.
- **Online groups:** v18.4.0 works with v18.3.0. A player needs v18.4.0 to move their own token; on v18.3.0 they still see the map as before.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **The 3D dice can be slow on some phones**: the dice use a lighter look on phones, but this has not been checked on a real device yet. The first roll from the character sheet, without opening the dice menu first, can pause briefly.
- **The asset server accepts a sign-in token that names no issuer**: it rejects a token from the wrong issuer but lets one with no issuer through. The risk is low, because the token's signature is still checked and forging one needs the sign-in provider's signing key.
- **Copying a world empties the original**: after a copy, the cards move to the copy and the source world is left empty. Until this is fixed, export the world to `.dmtz` instead of copying it.
- **A player's mind map does not reach their second device**: a player's own mind map in a world stays on the device where it was made.
- **Battle map display toggles are inconsistent**: helpers such as *Show all HP* and *Clean tokens* each behave in their own way. They will be moved to a single standard.
- **Banning is not possible**: you cannot hide SRD content from players ("there is no Fireball in this world"). Sharing marks only add content. They cannot take it away.

---

### For developers

- **Turn control** — the sixth subscribed table `world_turn_control` holds one grant per world; the player writes only through the `move_turn_token` RPC, the DM applies moves to the encounter (`turn_control_provider.dart`).
- **Trail distance** — `gridPathFeet` counts diagonals along the whole path, so 5-10-5 stays correct across drags.
- **Pen colour** — `PenColorButton` / `kPenColors` in `pen_color_picker.dart`, shared by the mind map and the battle map.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v18.3.0 — Draw and Combine (Beta)

**Release date:** October 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v18.3.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

This release lets you draw freehand on the mind map and join two maps into one battle map. Settings for a world, package or character now open from a single button, and the screens themselves have a button for them. Aegis Act 1 moves to `0.22.0` with the sea chapter: two ships, 23 new cards and a battle map for each ship. Your data is not changed, so this version installs over v18.2.0.

---

### Mind map

#### Freehand drawing

A pen button now sits above the **Center** button on the mind map. With the pen on, you draw freehand on the map; press **Move** to go back to moving and selecting.

- Pick a colour from the list, or make your own with the colour picker. There are three line widths.
- The eraser removes a whole line when you touch it. One erase drag is undone in one step.
- Lines get thicker and thinner as you zoom, within limits, so they stay readable.
- On a touch screen, a resting palm is ignored and two fingers still zoom.
- Drawings are saved with the map. In an online world they reach your other devices too.

---

### Battle map

#### Add Map

Next to **Open Map** there is now **Add Map**. Pick a second map from the same picker, drag it into place, set its size with the slider or the ±1% buttons, and choose whether it goes above or below the current map. The two are joined into one map image.

- If the new map makes the battle map grow up or to the left, tokens, drawings, measurements, shapes and fog move with it and stay in place on the map.

---

### Settings

#### One settings dialog per world, package and character

The settings for a world, a package or a character now open in one dialog, the same one from the hub and from inside. The world screen and the package screen have buttons for the world or package settings and for **App Settings**.

---

### Aegis

#### Aegis Act 1 0.22.0

The party now goes to sea. **Maren'in Rotası** opens the voyage, and on the open sea two ships meet: the merchant ship **Dürüst Terazi** and the orc warship **Kara Yelken**, led by **Ork Kaptan — Mordha**. The fight on deck is the encounter **Borda Borda**, with three more scenes around it.

- The world grows from 239 to 262 cards: the two ships, two named NPCs, four scenes, five enemies with six actions and a trait, a trinket and a lore card on the Black Fleet.
- Each ship has one battle map with all its decks side by side.
- Every new card has artwork.

---

### Smaller improvements

- **Dice theme** — the dice style list in Settings is laid out as a grid that fits the screen width.
- **l10n** — new keys for the mind map pen, Add Map and *App Settings*, in English, Turkish, German and French.

---

### Bug fixes

- **Characters** — after switching worlds, the character opened in the previous world no longer stays open in the sidebar.
- **Characters** — when a world is deleted, its characters' class levels are now moved to the matching SRD classes, so their levels are kept.

---

### Upgrade notes

- **App version bump:** `18.2.0` → `18.3.0`.
- **Online groups:** v18.3.0 works with v18.2.0. Players do not need to update at the same time.
- **Aegis:** download Aegis Act 1 (`0.22.0`) again from **Marketplace → Official** to get the sea chapter, battle maps and artwork.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **The 3D dice can be slow on some phones**: the dice use a lighter look on phones, but this has not been checked on a real device yet. The first roll from the character sheet, without opening the dice menu first, can pause briefly.
- **The asset server accepts a sign-in token that names no issuer**: it rejects a token from the wrong issuer but lets one with no issuer through. The risk is low, because the token's signature is still checked and forging one needs the sign-in provider's signing key.
- **Copying a world empties the original**: after a copy, the cards move to the copy and the source world is left empty. Until this is fixed, export the world to `.dmtz` instead of copying it.
- **A player's mind map does not reach their second device**: a player's own mind map in a world stays on the device where it was made.
- **Battle map display toggles are inconsistent**: helpers such as *Show all HP* and *Clean tokens* each behave in their own way. They will be moved to a single standard.
- **Banning is not possible**: you cannot hide SRD content from players ("there is no Fireball in this world"). Sharing marks only add content. They cannot take it away.

---

### For developers

- **Mind map strokes** — stored in `mind_maps[mapId].strokes` and carried across devices by the `world_settings` mirror (`mind_map_strokes_sync_test.dart`).
- **Add Map** — both images are baked into one PNG that becomes `mapPath`; growth up or left shifts every overlay by the same offset.
- **Settings dialogs** — `showWorldSettingsDialog`, `showPackageSettingsDialog`, `showCharacterSettingsDialog`; `SettingsTab(appearanceOnly:)` for a focused dialog.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v18.2.0 — Find It Faster (Beta)

**Release date:** October 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v18.2.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

This release makes it easier to find the card you want when you add one to another card: search now reads tags, categories and card text, and cards that fit the character are suggested at the top. Dice get ten new named styles with a 3D preview in Settings. Aegis Act 1 moves to `0.19.0` with a new side job, **Maskeli İş**, its own battle map, and artwork for every card. Your data is not changed, so this version installs over v18.1.0.

---

### Cards

#### Smarter search when adding a card

When you press **+** on a field to add a card (an item to an inventory, a spell, a feat), the search now looks at more than the name. A word also matches the card's tags, its category and its text, so "evocation", "beast" or "heavy armor" find what you expect. Cards that match more of your words, and match them in the name, come first.

- Cards that fit the character's class, species or background are listed under **Suggested** at the top and are ranked higher in search. Giving a Wizard an item no longer means scrolling through every item in the game.
- This works for your own content too: a card that links to the class, or names it in its text or tags, counts as a fit.
- About 1,290 built-in SRD cards (items, spells, monsters, animals and feats) now carry 2–5 tags each, such as school, type or habitat, so they can be searched and suggested.

#### Line breaks in card text

Pressing Enter in a card's text field now starts a new line when the text is shown. Before, a single line break was joined into a space.

---

### Dice

#### Named dice styles

**Settings → Dice theme** now has ten named styles next to the theme colours: gold, silver, marble, wood, bone, galaxy, infernal, crystal, dragon-eye and arcane. The choices are split into **Themes** and **Others**, and each one is drawn in its own look. A 3D d20 above the list shows the style you picked, facing its 20. Each style has its own font for the numbers; without a network connection the numbers use a plain serif font.

---

### Aegis

#### Aegis Act 1 0.19.0

The Customs Governor in Elymsyr now has a job for the party, **Maskeli İş**. The Military Law Guild has bought a house on one of the upper terraces and is turning it into a guild room. The job is to go in masked, take a small locked chest from the cellar for the Governor, and burn the building. The Governor's aide, a red dragonborn with no name, guides the party through it. The pay is 50 gold per person and an item the DM picks.

- The house has one battle map with all three floors: ground floor and upper floor side by side, and the cellar below.
- The world grows from 227 to 239 cards. New: the quest, the Governor's aide, the location **Askeri Hukuk Odası**, the encounter **Gece Şantiyesi**, three enemies (**Şantiye Bekçisi**, **Kiralık Pala**, **Bekçibaşı**) and five of their actions.
- Every card now has artwork, including the ten cards from 0.17.0 that had none.

---

### Smaller improvements

- **Floating buttons** — the buttons in the bottom-right corner (dice, mind map zoom and others) now line up in one column with the same margins and size on every screen.
- **l10n** — new keys for the *Suggested* section and the *Themes* / *Others* dice style groups, in English, Turkish, German and French.

---

### Upgrade notes

- **App version bump:** `18.1.0` → `18.2.0`.
- **Online groups:** v18.2.0 works with v18.1.0. Players do not need to update at the same time.
- **Aegis:** download Aegis Act 1 (`0.19.0`) again from **Marketplace → Official** to get the new job, battle map and artwork.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **The 3D dice can be slow on some phones**: the dice use a lighter look on phones, but this has not been checked on a real device yet. The first roll from the character sheet, without opening the dice menu first, can pause briefly.
- **The asset server accepts a sign-in token that names no issuer**: it rejects a token from the wrong issuer but lets one with no issuer through. The risk is low, because the token's signature is still checked and forging one needs the sign-in provider's signing key.
- **Copying a world empties the original**: after a copy, the cards move to the copy and the source world is left empty. Until this is fixed, export the world to `.dmtz` instead of copying it.
- **A player's mind map does not reach their second device**: a player's own mind map in a world stays on the device where it was made.
- **Battle map display toggles are inconsistent**: helpers such as *Show all HP* and *Clean tokens* each behave in their own way. They will be moved to a single standard.
- **Banning is not possible**: you cannot hide SRD content from players ("there is no Fireball in this world"). Sharing marks only add content. They cannot take it away.

---

### For developers

- **Picker search** — ranking and suggestions live in the pure-Dart `entity_search.dart` (`rankEntities`, `suggestedEntityIds`, `EntityRanking`). Worst whole-SRD keystroke is ~11 ms on desktop AOT, under the dialog's 150 ms debounce. See `vault/10-Files/world-content/entity_search.md`.
- **SRD pack 1.8.0** — `srd_tags.dart` adds curated tags; `srdCorePackVersion` 1.6.0 → 1.8.0.
- **Dice looks** — `DiceLook` covers the theme resins and the ten named styles on the same resin material; the preview builds one `DiceKit` at a time and die meshes are cached per shape.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v18.1.0 — Dice on the Table (Beta)

**Release date:** October 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v18.1.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

This release adds a 3D dice roller. A dice button sits in the bottom-right corner of every world screen and of the character sheet, and the dice tumble across your screen and land on the result. Skills and saving throws on a character sheet roll with one tap. Aegis Act 1 moves to `0.17.0` with three quests and ten new cards, and the mobile battle map toolbar is easier to use on a touch screen. Your data is not changed, so this version installs over v18.0.0.

---

### Dice

#### 3D dice roller

Tap the dice button in the bottom-right corner to open the dice menu. Tap a die to roll just that one, or build a set with **+** and **−** and press **Roll**. The dice are thrown in 3D over a lightly dimmed screen, and a card at the top shows each result and the total. Tap while the dice are moving to skip to the result, and tap again to close.

- The button is on every tab of a world, for both the DM and players, and on the character sheet.
- Dice available: d4, d6, d8, d10, d12, d20 and d100. Up to 30 dice per roll; a d100 counts as two.
- Rolls only show on your own screen. They are not saved, not written to the combat log and not sent to players.
- Phones use a lighter look so the throw stays smooth: each die gets a soft shadow on the floor, and the dice are not glossy. Desktop keeps full shadows and the glossy finish.
- On a device that cannot draw the 3D dice, you get the result card on its own.

#### Roll from the character sheet

Tap a row in a character's skills or saving throws to roll a d20 with that row's bonus added. The result card shows the skill name and the total with the bonus. The proficiency dots and the misc box keep working as before. A row with no total yet does not roll.

#### Dice themes

**Settings → Dice theme** picks the colour of your dice. Each app theme has its own dice colours. **Auto** (the default) follows the app theme you are using.

---

### Aegis

#### Aegis Act 1 0.17.0

Orvan's offer now opens three quests at once. **Nereden Geldiler** is still his job, but the player-facing part only says what he wants and what he pays. **İyi Yazı** is now only about the travel paper. The new quest **Ufuktaki Kıta** is about boarding a ship, crossing the sea and reaching Vorstrand; it ends when land comes into view (**Kara Göründü**), which closes the act. Orvan's signature is now paid up front.

The travel paper is now issued by name at the counter, and the counter-signature is given in the signers' rooms (in the Council Building, the Divanhanesi and Elymsyr). Corin's promotion has been removed. Radenhall's elder druid and path scout now have names, **Halder** and **Addluin**.

The world grows from 217 to 227 cards. New: the quest **Ufuktaki Kıta**, the scene **Kara Göründü**, the location **Açık Deniz**, Radenhall's healer **Iven** and bard **Tamsin**, **Aysel**, **Rüstem** and **İğne** at Mavnacılar Hanı, Captain **Maren** and the signer **Selvi**. These ten cards do not have artwork yet. Every card can now be reached from the Fihrist and from at least one other card.

---

### Smaller improvements

- **Mobile battle map toolbar** — bigger buttons, icons and text, a taller tool panel that scrolls, and the dice button sits inside the bar's right end.
- **Mobile layouts** — the session's quick-log row and the soundpad's volume row are taller, and leave room for the dice button at their right end.
- **Floating buttons** — the dice and other floating buttons use your theme's main button colour and corner shape.
- **Mind map** — the zoom controls are stacked right above the dice button, at the same size.
- **Conditions** — the built-in template no longer has a separate *Applied Condition* category. **Conditions** is listed with the DM's own categories in the sidebar, where you can add your own, and a character's *current conditions* field links to it. A world that already has Applied Condition cards keeps them.
- **l10n** — new keys for the dice roller and dice theme, in English, Turkish, German and French.

---

### Deprecations & removals

- **Mobile session dice sheet** — the small dice sheet on the mobile session's Combat tab is replaced by the new dice button, which is on every tab. The desktop session's left-panel dice buttons, which write to the combat log, are unchanged.
- **Applied Condition category** — replaced by **Conditions** (see *Smaller improvements*).

---

### Upgrade notes

- **App version bump:** `18.0.0` → `18.1.0`.
- **In-app migrations:** a world's template drops the empty *Applied Condition* category the first time the world opens. It only happens when the world has no Applied Condition cards, and it is safe to run again. Nothing else in your data changes.
- **Online groups:** v18.1.0 works with v18.0.0. Players do not need to update at the same time.
- **Aegis:** download Aegis Act 1 (`0.17.0`) again from **Marketplace → Official** to get the new quests and cards.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **The 3D dice can be slow on some phones**: the dice now use a lighter look on phones, but this has not been checked on a real device yet. The first roll from the character sheet, without opening the dice menu first, can pause briefly.
- **The asset server accepts a sign-in token that names no issuer**: it rejects a token from the wrong issuer but lets one with no issuer through. The risk is low, because the token's signature is still checked and forging one needs the sign-in provider's signing key.
- **Copying a world empties the original**: after a copy, the cards move to the copy and the source world is left empty. Until this is fixed, export the world to `.dmtz` instead of copying it.
- **A player's mind map does not reach their second device**: a player's own mind map in a world stays on the device where it was made.
- **Battle map display toggles are inconsistent**: helpers such as *Show all HP* and *Clean tokens* each behave in their own way. They will be moved to a single standard.
- **Banning is not possible**: you cannot hide SRD content from players ("there is no Fireball in this world"). Sharing marks only add content. They cannot take it away.

---

### For developers

- **Flutter 3.47.6** — required by Flutter GPU / `flutter_scene`, which renders the dice. CI moved from 3.41.6. The unused Riverpod codegen packages (`riverpod_generator`, `riverpod_annotation`, `riverpod_lint`, `custom_lint`) were removed because they pinned an analyzer that cannot read the 3.47 framework sources.
- **Flutter GPU** — enabled in the Linux and Windows runners, the Android manifest and the iOS/macOS `Info.plist` (`FLTEnableFlutterGPU`).
- **Dice** — the result is picked by `Random` before the throw; the physics runs off the UI isolate and only shows it. On Android/iOS, `pixelRatio` is capped at 1.25 and the shadow map, shadow-catcher floor and clearcoat are replaced by per-die blob shadows. See `vault/10-Files/combat-vtt/dice_physics.md`.
- **Built-in template 2.10.0** — `applied-condition` is retired; `condition` is shown under Tier 2 (`dmAuthoredLookupSlugs`), and PC `current_conditions` targets it. `migrateDropAppliedCondition` rewrites a stored schema at load only if no entity uses the slug.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v18.0.0 — Online, Everywhere You Play (Beta)

**Release date:** October 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v18.0.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

This release brings back full online sync. A world, a package or a character you put online is kept in the cloud and stays the same on every device you sign in on, and a multiplayer world's pictures now reach players even when the DM is offline. LAN sync is gone. To move content without an account, use the new `.dmtz` export and import. Your local data carries over on first launch. Update every device in your group, players included.

> **Heads-up for online groups:** the DM and every player need v18.0.0. Shared cards now travel a new way, so a player on an older version stops receiving the DM's shared cards.

> **Heads-up for LAN sync users:** LAN sync has been removed. Export a world, package or character to a `.dmtz` file and import it on the other device, or put it online.

---

### Highlights

- **Live online worlds** — put a world online and every edit shows up on your other devices within seconds, with your pictures.
- **Pictures in the cloud** — a multiplayer world's pictures are stored online, so players see them even when the DM is offline.
- **Online packages and characters** — packages and characters get their own online switch and follow you between devices too.
- **Players on a second device** — a player can open their worlds on a new device without asking the DM for an invite code again.
- **Shared cards that stay up to date** — when the DM edits a shared card, players get the change without sharing it again.
- **`.dmtz` files** — export a world, package or character to one file and import it anywhere, with no account and no network.
- **Aegis Act 1 `0.14.0`** — Radenhall is rewritten and 25 new cards are added, with new creatures and quests.

---

### Online play

#### Live online worlds

Turn a world online from its sync indicator or from the world's settings in the hub. From then on every change, including cards, maps, map pins, the mind map, sessions, combat and settings, goes to the cloud a few seconds after you make it, and your other signed-in devices pick it up live. If two devices edit the same thing, the most recent edit wins. Edits you make offline go up the next time you connect.

A world that is online but not yet on this device appears in the hub under **In the cloud, not on this device**. Tap download and it arrives with a progress bar. A half-finished download never shows up as a broken world.

#### Pictures live in the cloud

Turning multiplayer on uploads all of the world's pictures, maps, audio and PDFs to the cloud. Before, players only got pictures while the DM's app was running. Now they get them at any time, and so does the DM's second device. Uploads run in parallel and resume on their own if they are interrupted. If you take content offline again, its cloud copy is deleted right away.

- Each account has 1 GB of cloud media.
- Per-file limits: maps and battle maps 10 MB, pictures 5 MB, audio 10 MB, PDFs 20 MB, character media 5 MB.
- A file over its limit stays on your device and keeps working there, and the app tells you it was not uploaded.

#### Online packages

A package can be put online from the hub or from the package's Save & Sync dialog. Its cards and pictures then follow you to your other devices. Packages are not live like worlds. They catch up when you open them, when the app starts, when you sign in and when the connection comes back. Deleting an online package also deletes its cloud copy.

#### Online characters

Characters have their own online switch, off by default. An online character changes live on your other devices and downloads with its portrait. A character in a multiplayer world is always online. The switch only appears for characters in an offline world or with no world. You can keep up to 10 online characters per account. A character that is not online never leaves your device.

#### Players on a second device

A player who signs in on a new device sees the worlds they have joined under **In the cloud, not on this device** and can download them with their character and the cards the DM shared. No invite code is needed.

#### Shared cards

Cards the DM shares are now kept on the player's device and checked each time the world opens, so only new or changed cards download. If the DM fixes a typo on a shared card, the player gets the fix without the DM sharing it again. If the DM stops sharing a card, it is removed from the player's device. DM notes and DM-only fields never reach a player.

#### You can see what sync is doing

Background sync work is no longer silent. Online worlds and packages show whether they are syncing, waiting offline or up to date, and a failed upload, download, media transfer, quota check or share appears as an error you can see. Before, those errors only went to the log.

---

### Moving content without an account

#### `.dmtz` export and import

The **Export** menu on the hub's Worlds and Packages tabs saves a world or package as a single `.dmtz` file, pictures included. The menu also imports one. In the character editor the button exports the character. Importing merges into what you already have and never wipes it: if the world already exists on the device, its sections are combined. Characters are imported from inside a world.

---

### Aegis

#### Aegis Act 1 0.14.0

Ravenhall is now **Radenhall** and has been rewritten. It is a wooded hollow near the equator with stone rings, timber houses under the trees, a mixed population and a village elder. A druid there can sense the illness, and the recipe for the Resistance Draught is traded there. Orvan's offer is now a single card, **Nereden Geldiler**, which covers the missing ships, how to stop them and proof of the disease.

The world grows from 195 to 217 cards. New additions include the Hıkka (with **Kavkı**, **Yumuşak** and **Bırakmayan** and their traits and actions), the locations **Mavnacılar Hanı** and **Gelgit Ağzı**, the NPCs **Iraz** and **Sevran**, and the quests **Taşların Bildiği**, **Sayım Açığı**, **Son Yazılı Emir** and **Gelgit Gecesi**. The new cards come with new artwork. **Yazılmayan Emir** and **Susan Kule** have been removed.

---

### Smaller improvements

- **Combat** — HP and max HP can be edited directly in the combat stats grid.
- **Characters** — the player tab and sidebar show which world a character belongs to.
- **Mobile hub** — on narrow screens, the Copy / Export / Delete buttons show only their icon, with the label as a tooltip.
- **Hub** — the Export button matches the buttons next to it.
- **Maps** — leaving the map tab no longer saves the map again when nothing changed.
- **Worlds** — two worlds can share a name without getting mixed up. Worlds are now tracked by an internal id instead of their name.
- **l10n** — new keys for online sync, `.dmtz` transfer and sync status, in English, Turkish, German and French.

---

### Bug fixes

- **Renaming a world** — renaming a world no longer breaks its pictures.
- **Making a world online from the hub** — this failed with "World not found". Fixed.

---

### Deprecations & removals

- **LAN sync** — removed, together with its dialog and device pairing. Use online sync, or `.dmtz` files for moving content without an account.

---

### Upgrade notes

- **App version bump:** `17.1.2` → `18.0.0`.
- **In-app migrations:** on first launch the local database upgrades in place and **keeps your data**. World media folders are renamed from the world's name to its id once, and the image paths inside the world are updated to match. Both steps are safe to run again.
- **Everyone in an online group needs v18.0.0:** players on an older version no longer receive shared cards.
- **LAN sync users:** move content with `.dmtz` export and import instead.
- **Aegis:** download Aegis Act 1 (`0.14.0`) again from **Marketplace → Official** to get the new cards and art.
- **Accounts:** online sync needs an account. Using the app only on one device works as before.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **The asset server accepts a sign-in token that names no issuer**: it rejects a token from the wrong issuer but lets one with no issuer through. The risk is low, because the token's signature is still checked and forging one needs the sign-in provider's signing key.
- **Copying a world empties the original**: after a copy, the cards move to the copy and the source world is left empty. Until this is fixed, export the world to `.dmtz` instead of copying it.
- **A player's mind map does not reach their second device**: a player's own mind map in a world stays on the device where it was made.
- **Battle map display toggles are inconsistent**: helpers such as *Show all HP* and *Clean tokens* each behave in their own way. They will be moved to a single standard.
- **Banning is not possible**: you cannot hide SRD content from players ("there is no Fireball in this world"). Sharing marks only add content. They cannot take it away.

---

### For developers

- **Drift schema v13** — the one upgrade step (v12 → v13) adds `is_online`, `cloud_revision` and `updated_at` columns. Cloud push scans for rows changed since the last push, with no outbox, and deletions go through the `sync_tombstones` side table.
- **Media refs** — synced bodies carry the device-independent `dmt-content://{sha}{ext}`. Cloud media lives in R2 under `worlds/{id}/`, `packages/{id}/` and the character scope.
- **Backend** — this release requires the October 2026 Supabase migrations and worker deploy (see the deployment doc). Worker rate limits moved from KV to the platform rate-limit binding.
- **CI** — release builds no longer pass `DMT_WORKER_URL`, so the compiled-in default is used.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v17.1.2 — Pins, Pictures and Battlemaps (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v17.1.2) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

A small polish release for the map screen. Pin previews now show the location's real text instead of a clipped one-liner, full-screen pictures actually fill the screen, and picking a battlemap from a location offers every map that location has — including its per-era variants — with no duplicates. Nothing to reinstall.

---

### What's new

#### Pin previews show the whole description

Hovering a map pin used to show the first 140 characters of the location's description with the formatting stripped out. It now renders the text properly — headings, bold, lists — collapsed to four lines with an expand control for the rest. Locations that only have a plain `description` (rather than the long one) finally show it instead of nothing.

#### Full-screen pictures use the full screen

Tapping a picture to enlarge it now opens edge to edge on a dark backdrop, instead of a small floating panel with a margin around it. Zoom and pan are unchanged.

#### Battlemap picking sees every map a location has

When you pick a battlemap from a location, the list now includes the location's main map and its per-era map variants, not just the explicit battlemap list. Repeats are filtered out, so the same image never appears twice.

---

### Upgrade notes

- **App version bump:** `17.1.1` → `17.1.2`.
- No content re-download and no data migration.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **The asset server accepts a sign-in token that names no issuer**: it rejects a token from the wrong issuer but lets one with no issuer through. The risk is low, because the token's signature is still checked and forging one needs the sign-in provider's signing key.
- **Banning is not possible**: you cannot hide SRD content from players ("there is no Fireball in this world"). Sharing marks only add content. They cannot take it away.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v17.1.1 — A Map for Elymsyr (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v17.1.1) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

A content and map release. Bundled worlds can now ship with their map already drawn and pinned, and Aegis Act 1 uses it: the city of Elymsyr arrives as a top-down map with its quarters marked. Aegis also gets the Votumar pass — the castle's cast is named, five cards are new, and the Commander is no longer there. Map pins read better on light backgrounds, and a pin can now open its card directly. Re-download Aegis Act 1 from **Marketplace → Official** to get all of it.

---

### Maps

#### Bundled worlds arrive with their map ready

A world downloaded from **Marketplace → Official** can now bring its own map, including the pins on it and the drill-in maps behind those pins. Before, every world opened to an empty map you had to place yourself. If you have already edited that world's map, re-downloading it leaves your version alone — the packaged pins are only used to seed a map that is still empty.

#### Pins are easier to read and to follow

Pin icons and labels now carry a hard black outline instead of a soft shadow, so they stay legible over pale maps. Hovering a pin shows the location's own card picture when it has no map of its own, and the preview card gained an **Open card** button — a location that leads somewhere now offers both: open the card, or drill into the map.

---

### Aegis

#### Votumar: the Commander is not in the castle

Aegis Act 1 goes to `0.11.0`. The four existing Votumar cards are named — Commander **Varhan**, Gate Commander **Nevra**, his remaining deputy **Aren**, and tower watchman **Vrask** — and five cards are new: the hearth master Torvun, the castle scribe Nerion, the three Coast Siblings, the watch captain Drahan, and the quest **Yazılmayan Emir**. Varhan left for the capital two months ago and has not been back; orders reach the castle by word of mouth, the soldiers complain about his absence openly, and only a character with a Paladin military background is likely to already know. Every new card ships with artwork.

#### A map of Elymsyr

Elymsyr now has a top-down city map with its districts pinned — the lower wharf, the upper and lower markets, the customs house, the assembly building, the canyon lifts, the guild halls and the silent street — most of them with new artwork of their own. The river that reaches the city is named the Golden River.

---

### Smaller improvements

- **l10n** — one new key, `openCard` ("Open card"), in English, Turkish, German and French. The map pin menu no longer shows an untranslated "See Card".

---

### Upgrade notes

- **App version bump:** `17.1.0` → `17.1.1`.
- **Aegis:** re-download Aegis Act 1 (`0.11.0`) from **Marketplace → Official** for the new cards and the Elymsyr map. The download is about 3 MB bigger.
- **Your map edits are safe:** re-installing a bundled world only seeds map pins when that world's map is still empty.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **The asset server accepts a sign-in token that names no issuer**: it rejects a token from the wrong issuer but lets one with no issuer through. The risk is low, because the token's signature is still checked and forging one needs the sign-in provider's signing key.
- **Banning is not possible**: you cannot hide SRD content from players ("there is no Fireball in this world"). Sharing marks only add content. They cannot take it away.

---

### For developers

- **Blueprint `map_data`** — a world blueprint may carry a `map_data` block; `BundledWorldsInstaller` rewrites its relative media paths to installed absolute ones and skips the whole block when the stored map already has pins or era images (`_mapHasContent`).
- **Map authoring** — `flutter_app/tool/content/map_editor.py` places pins on a bundled world's blueprint map outside the app.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v17.1.0 — Pictures for Every Piece of Gear (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v17.1.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

A content release. The built-in SRD now has artwork for its everyday equipment and animals: weapons, armor, tools, adventuring gear, packs, mounts, vehicles and beasts. Before, only spells, monsters, classes and other headline cards had pictures. Aegis Act 1 also gets a writing pass: its cards now describe how things stand and leave what happens next to the DM. Nothing to do on your side. The new SRD art appears on its own after you update.

---

### SRD content

#### Artwork for ordinary equipment and animals

325 new pictures ship inside the app for SRD cards that had none: 38 weapons, 13 armors, 38 tools, 107 pieces of adventuring gear, 5 ammunition types, 7 equipment packs, 8 mounts, 12 vehicles and 97 animals. Every card in those categories now has a picture. Like the rest of the SRD art, it is bundled with the app, so it works offline and without an account.

- The built-in SRD package refreshes itself on first launch to pick up the new pictures. Your own worlds and homebrew are not touched.
- Creature actions and traits still have no pictures. That is deliberate.
- The download gets about 12 MB bigger.

---

### Aegis

#### Cards describe the situation, not a schedule

The Aegis Act 1 cards no longer tie events to a time or decide how they turn out. About 26 cards were rewritten. For example, the infected trio is now "about to reach the final stage" instead of "turns at dawn", and Orvan holds an offer that he may or may not make. The Blight infection card gains a general course: about a week of incubation, usually a month of progression, and then death or full transformation. The Disease Points counter for player characters is unchanged.

Two follow-up passes remove story threads from the canon. Nothing says any more who paid to have entries erased. Sicim's ledger at Gizli Liman records cargo and payments only, never people, and eight cards change to match, including Sicim, Gizli Liman, Vinç Ustası and the Arşivci background. The Başkumandan no longer offers an escort. No cards were added or renamed. Re-download the world from **Marketplace → Official** to get the new text.

---

### Upgrade notes

- **App version bump:** `17.0.0` → `17.1.0`.
- **SRD refresh:** the built-in SRD package version goes from `1.5.0` to `1.6.0`, and existing installs refresh it once on first launch. Your worlds, packages and characters stay as they are.
- **Aegis:** re-download Aegis Act 1 (`0.8.2`) from **Marketplace → Official** for the rewritten cards.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **The asset server accepts a sign-in token that names no issuer**: it rejects a token from the wrong issuer but lets one with no issuer through. The risk is low, because the token's signature is still checked and forging one needs the sign-in provider's signing key.
- **Banning is not possible**: you cannot hide SRD content from players ("there is no Fireball in this world"). Sharing marks only add content. They cannot take it away.

---

### For developers

- **Art pipeline:** `tool/art_gen` now covers the mundane Tier 1 types (`GEAR_TYPES`, `VEHICLE_BG`, `MUNDANE_GUIDE`), and `review_ui.py` takes `--jobs/--out/--reviews`. The new job list is `art_jobs_srd_gear_final.jsonl`.
- **`_artedSlugs`** in `srd_core_pack.dart` has 9 more slugs, and `srdCorePackVersion` is now `1.6.0`. The bundle holds 1572 images, about 63 MB.
- **Aegis:** writing rule A3 is in the world README §6.8. Played sessions are logged outside the canon in `assets/worlds/aegis/oturum-kaydi.md`, and open work is tracked in `yapilacaklar.md`.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v17.0.0 — Every Screen in Your Language (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v17.0.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

A cleanup release. Screens that still showed English no matter which language you picked now read in Turkish, German and French too, and two ways of losing work are fixed: homebrew made while signed out no longer disappears when you sign in, and deleting a world no longer reports a failure after it succeeded. The two Cairn packages are gone from the official catalog, which is why this is a major version. Aegis Act 1 also gets one more location map.

> **Heads-up for Cairn users:** the Cairn Second Edition and Cairn Community Content packages can no longer be downloaded from **Marketplace → Official**. Copies you already installed stay and keep working, but if you remove one you cannot download it again.

---

### Highlights

- **The whole interface is translated** — character creation, level-up, the character editor, the battle map, import/export and sharing dialogs, and the admin screens now follow your language setting.
- **A map for Gizli Liman** — the hidden harbour in Aegis Act 1 now has a top-down map.

---

### Language

#### The whole interface is translated

Roughly 780 labels, buttons and messages that were written straight into the screens are now translated like the rest of the app, in English, Turkish, German and French. Before, they showed in English regardless of your language setting. Most were in the character creation wizard, the level-up and pending-choice dialogs, the character editor, the battle map, package import/export, sharing to players, the theme builder and the admin screens.

A few things stay the same in every language on purpose: language names, brand names, rules abbreviations such as `HP`, `AC` and `CR 5`, and the pop-out player window.

---

### Aegis

#### A map for Gizli Liman

The Gizli Liman location card in Aegis Act 1 now carries a top-down map, like Votumar, Lucid Triton and Gümüşsu already do. Re-download the world from **Marketplace → Official** to get it.

---

### Bug fixes

- **Homebrew lost on sign-in** — a package you made while signed out is no longer dropped when your account already has a package with the same name. It now comes over as "Name (2)", and your signed-out copy of the built-in SRD is matched to the account's own copy.
- **Deleting a world or package reported an error after succeeding** — the image cleanup that runs after a delete no longer turns its own failure into a delete failure.
- **Wrong art counts and sizes for official packs** — **Marketplace → Official** now shows the artwork counts and download sizes that actually ship.

---

### Deprecations & removals

- **Cairn Second Edition and Cairn Community Content** — removed from **Marketplace → Official**. Installed copies are not removed.

---

### Upgrade notes

- **App version bump:** `16.4.0` → `17.0.0`.
- **No migration.** Your database, worlds, packages and characters are untouched.
- **Cairn:** already-installed Cairn packages stay installed and usable. Once you remove one, it cannot be downloaded again.
- **Aegis:** re-download Aegis Act 1 from **Marketplace → Official** for the Gizli Liman map.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **The asset server accepts a sign-in token that names no issuer** — it rejects a token from the wrong issuer, but lets one with no issuer through. Low risk: the token's signature is still checked, so forging one needs the sign-in provider's signing key.
- **Banning is not possible** — you cannot hide SRD content from players ("there is no Fireball in this world"); sharing marks only add, they do not take away.

The v16.4.0 known issue *"Combat is frozen in a world with no campaign data"* turned out to be a faulty test, not an app bug, and has been dropped from the list.

---

### For developers

- **Tests are gated** — the analyze-test workflow now fails on analyzer errors or warnings, failing tests, or a worker type error; it stays manually triggered.
- **Dependencies** — `flutter_markdown` is replaced by `flutter_markdown_plus`, and `supabase_flutter` is now `^2.17.2`.
- **Cairn** — the packs, world blueprints and `tool/content/cairn/` build tool are deleted; run `publish_catalog` so the online R2 manifest drops the two entries as well.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v16.4.0 — You Decide What Players See (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v16.4.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

The previous release shared whole categories with your players the moment you published a world: every homebrew class, species, background, feat, spell and piece of equipment went out at once, and you took cards back one by one afterwards. That rule is gone. Nothing reaches a player unless you mark that card yourself, and you can mark cards long before the world ever goes online. Alongside it, a player who joins with a code now gets your world's schema, so shared cards finally render with all of their fields.

> **Heads-up for DMs who published before this release:** category-based sharing no longer runs on publish. Cards shared by the old rule stay shared, but anything you create from now on goes out only if you mark it.

---

### Highlights

- **Per-card sharing marks** — every card a player sees is one you marked; no category is shared automatically.
- **Mark cards while the world is offline** — decide now what will go out, and it goes out the next time you publish.
- **A "Marked shared" filter in the sidebar** — see at a glance what is set to reach your players.
- **DM-only fields stay with the DM** — Secrets, Tactics and DM Notes are no longer drawn in the player view.
- **Bundled worlds arrive with their sharing marks** — a downloaded world already knows which of its cards belong to the players.

---

### Sharing

#### Marks replace category rules

**Before (v16.3.1):** publishing a world shared every homebrew Tier 0 and Tier 1 card in one sweep, and you unshared what you did not want.
**After (v16.4.0):** each card carries a mark you set from its menu. Publishing sends the marked cards and nothing else.

The mark lives with the world, not with the cloud copy, so you can plan a world's player-facing content before you ever take it online — the marks go out on your first publish. The *Share with players* checkbox in the create dialog still starts checked for player-facing categories and unchecked for monsters, magic items, NPCs, scenes and quests, but now it only pre-sets the mark rather than deciding anything on its own.

- The globe on a card shows whether it is marked; the sidebar's **Sharing** filter narrows the list to **Marked shared**.
- Unmarking a card while the world is online stops sharing it, as before.
- Sharing a card still pulls in the cards it references, so a shared NPC does not arrive with dangling links.

#### DM-only fields are cut from the player view

Fields marked DM-only in the schema — Secrets, Tactics and the like — plus DM Notes are no longer rendered on a player's screen. While a player's role is still being resolved, the app assumes player and hides them, so nothing flashes on screen for a frame.

---

### Bug fixes

- **A joined world had no schema** — a player who joined with a code fell back to the old legacy schema, so shared cards showed only name, description and image and the category filter offered the wrong 18 categories. Joining now carries the world's schema across; no data was ever lost, it simply was not being drawn.

---

### Deprecations & removals

- **Automatic sharing by category** — removed. The tier rule survives only as the default state of the *Share with players* checkbox in the create dialog.

---

### Upgrade notes

- **App version bump:** `16.3.1` → `16.4.0`.
- **No migration.** Marks are stored with the world's settings; existing worlds start with whatever is already shared and nothing is recomputed.
- **Worlds published under the old rule:** cards shared by the category sweep stay shared. Re-publishing does not re-run the sweep, so after this release your published set only ever changes when you change a mark.
- **Joined worlds:** re-join or re-sync to pick up the world schema if your cards still look bare.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Combat is frozen in a world with no campaign data** — in a world that has never saved campaign data, creating an encounter or adding a row is accepted by the UI and then silently does nothing.
- **Homebrew can be lost on sign-in** — a package you made while signed out is dropped from the merge if the account already has a package with the same name, even when the two share no content.
- **Deleting a world can report an error after succeeding** — the world is gone, but the image cleanup that runs afterwards can surface its own failure as a delete failure.
- **The bundled catalog manifest is stale** — art counts and sizes listed for the bundled packs do not match what is actually shipped. Cosmetic.
- **About 188 UI strings are untranslated** — mostly in less-travelled screens; they show in English regardless of the chosen language.
- **Tests are not gated** — 60 of 1523 tests fail on `main` and no CI step blocks a red build.
- **Banning is not possible** — you cannot hide SRD content from players ("there is no Fireball in this world"); marks only add, they do not take away.

---

### For developers

- **`shared_entity_provider.dart`** — marks live in `world_settings.settings_json` → `shared_entities`, the same shape as `pinned_entities`; `EntitySharer.setShared` is the single gate.
- **`fieldsVisibleToRole` / `isPlayerViewProvider`** — every card render path filters `FieldVisibility.dmOnly` through these; the role provider falls back to the role hint so an unresolved role reads as player.
- **`world-blueprint.json`** — a new top-level `shared` list (`category/name` refs, same format as `pinned`); `BundledWorldsInstaller` resolves both through one `refIds()` helper. No migration.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v16.3.1 — Where Your Data Lives (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v16.3.1) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

A repair release. On Windows the app kept its database and media inside Documents, which on most machines is a OneDrive folder — every write queued for sync and every read waited on a download, so importing a world could lock up the machine. That moves once, automatically, on first launch. The rest is drawing with a stylus, pinch-zoom landing where you pinched, pictures reaching the player screen, and a heavily rebalanced Aegis.

> **Heads-up for Windows users:** on first launch the app moves its data folder from Documents to `%LOCALAPPDATA%\DungeonMasterTool`. It is automatic and takes a moment; do not close the app mid-move.

---

### Bug fixes

- **Windows performance** — the app stored its database and media in Documents, which OneDrive syncs; a world import with 150 files could hang the machine. Data now lives outside the synced folder and is moved there once, automatically, on first launch.
- **Windows worlds with punctuation in the title** — a world whose name contained `:` (like "Aegis — Meridia: Birinci Perde") failed on Windows the moment the app touched its folder. Reserved names and characters are now handled everywhere a world, PDF library or synced folder is created or renamed.
- **Player screen showed broken images** — the battle map background, token portraits and condition icons were sent to players as file paths from your machine, so they arrived blank. They are uploaded with the scene now, and the path is kept as a fallback if the upload fails.
- **Stylus drawing on tablets** — drawing with a pen stopped working on all three canvases in the previous release. Fixed.
- **Pinch zoom drifted** — zooming on a canvas zoomed a spot offset from your fingers by the height of the app bar and toolbar.
- **Battle map with no background image** — a mapless canvas sized itself to the window, so fog and what players saw did not line up with what you drew. It now uses the same fixed canvas as fog and the player view, and *Reset view* fits to it.
- **Editing another player's character in combat** — changing HP or AC on a character you do not own was not saved back. Encounter edits now reach the shared copy of that character.

---

### Worlds

#### Aegis Act 1 — 0.6.6

Re-download from **Marketplace → Official**. 163 entities, mostly a balance pass on the Transformed:

- **The Transformed hit softer and die faster** — AC 11 / HP 16 for the generic and Kromanna, AC 9 / HP 12 for Alton and Merla; CR drops from 1/2 and 1 to 1/8 and 1/4, and the Dawn Clash encounter is now Low / 100 XP.
- **Four claw cards became two** — a plain Claw Attack (+2, 1d4) and a Strong Claw Attack (+2, 1d8). Claws no longer spread the disease.
- **Leaping Bite (new)** — recharge 5–6, a 15 ft leap, no attack roll, 1d8 piercing and a CON DC 8 save; failing adds a Disease Point. This is now the only way the blight spreads.
- **Kadife is the DM's lever, not scenery** — she shows up once the characters start asking about the three strangers or Fate at the docks, names a guild hand in the harbour and sends them to the Council.
- **Halim is findable** — the village and inn cards now mention him where the canon always said he was; six cards link to him instead of two.
- **Corvin and Fare** — the village's outsider who carries all its trade, and a scout with opinions about her nickname.

---

### Upgrade notes

- **App version bump:** `16.3.0` → `16.3.1`.
- **Windows data move:** on first launch the data root moves from Documents to `%LOCALAPPDATA%\DungeonMasterTool` in one step, and absolute media paths stored inside your data are rewritten once afterwards. Both are idempotent and safe to interrupt — if the old folder is locked, the app stays there and retries next launch. Other platforms are unaffected.
- **Aegis:** re-download the world from **Marketplace → Official** for 0.6.6. Existing worlds, packages and characters are untouched, but Transformed statblocks already placed in a saved encounter keep their old numbers.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Combat is frozen in a world with no campaign data** — in a world that has never saved campaign data, creating an encounter or adding a row is accepted by the UI and then silently does nothing.
- **Homebrew can be lost on sign-in** — a package you made while signed out is dropped from the merge if the account already has a package with the same name, even when the two share no content.
- **Deleting a world can report an error after succeeding** — the world is gone, but the image cleanup that runs afterwards can surface its own failure as a delete failure.
- **The bundled catalog manifest is stale** — art counts and sizes listed for the bundled packs do not match what is actually shipped. Cosmetic.
- **About 188 UI strings are untranslated** — mostly in less-travelled screens; they show in English regardless of the chosen language.
- **Tests are not gated** — 60 of 1510 tests fail on `main` and no CI step blocks a red build.
- **Two Aegis cards have no artwork** — Halim and Leaping Bite ship without images; the prompts are prepared but the art was not generated for this release.

---

### For developers

- **`AppPaths`** — the Windows root is `%LOCALAPPDATA%\DungeonMasterTool`, moved with a single same-volume `Directory.rename` and a `.root_moved_from` marker; `AppDatabase.beforeOpen` consumes the marker behind the `migration_progress` gate, so a crash before the DB opens loses nothing.
- **`replaceInEveryTextColumn` / `pathSpellings`** — lifted out of `guest_promotion_service` into `app_database.dart`; promotion and demotion call the shared versions.
- **`dirSafe`** — now rejects control characters, empty names and MS-DOS device names; `PdfLibraryService`, world rename and LAN sync rename all route through `LocalMediaLocalizer.worldDir` instead of bypassing it.
- **`withPublishedMedia`** — `_upsert` converts every local path to a `dmt-transient://` ref via `SharedMediaCourier` while the manifest is written, replacing the old warn-only `_warnRawPaths`.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v16.3.0 — Getting Around the Character Sheet (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v16.3.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

A long character sheet is a lot of scrolling, so there is now a jump pad that takes you straight to any section. The other half of this release is the subclass you picked in the creation wizard finally showing up on the sheet — before, the page looked like you had never chosen one and the level-up planner asked again at level 3.

---

### Characters

#### Jump to any section of the sheet

The square in the top right of a character page opens a list of every section heading and collapsible group on that sheet; tapping one scrolls straight to it. It works on sections far below the fold that have not been built yet, and remembers where each one landed so the second jump is instant.

#### The subclass you chose in the wizard is on the sheet

Finishing the creation wizard with a subclass now writes it to the character in the place the sheet and the level-up planner actually read. Characters made before this release still show nothing — re-pick the subclass on the sheet once and it sticks.

---

### Worlds

#### Aegis Act 1 — divine spell list and a heavier Oath

The bundled Aegis world moves to 0.6.1, downloadable from **Marketplace → Official**:

- A **Divine Spell List** lore card spelling out which spells call for the invocation die — Cleric (105), Warlock (68) and Paladin (34), with the 38 that appear on no other list given their own page and shared entries marked.
- **The Weight of the Oath** is no longer flavour text: it now grants +1 Strength and +1 Constitution along with History and Investigation proficiency.

---

### Smaller improvements

- **Sidebar** — the create button uses the palette's own accent and corner radius instead of a standalone green.
- **Armour** — notes about armour restrictions sit as a single line under the grid instead of a red warning banner; they are how the SRD reads, not errors.

---

### Bug fixes

- **Admin** — a world imported from a zip showed the previous (usually empty) banner and description on its card until the screen was reopened. It is refreshed immediately now.
- **Characters** — the wizard's subclass choice was not visible on the character page and the level-up planner asked for it a second time at level 3.

---

### Upgrade notes

- **App version bump:** `16.2.0` → `16.3.0`.
- **Characters created before this release:** a subclass picked in the wizard is not backfilled — set it once on the character page.
- **Aegis:** re-download the world from **Marketplace → Official** to get 0.6.1; existing worlds, packages and characters are untouched.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Combat is frozen in a world with no campaign data** — in a world that has never saved campaign data, creating an encounter or adding a row is accepted by the UI and then silently does nothing.
- **Homebrew can be lost on sign-in** — a package you made while signed out is dropped from the merge if the account already has a package with the same name, even when the two share no content.
- **Deleting a world can report an error after succeeding** — the world is gone, but the image cleanup that runs afterwards can surface its own failure as a delete failure.
- **The bundled catalog manifest is stale** — art counts and sizes listed for the bundled packs do not match what is actually shipped. Cosmetic.
- **About 188 UI strings are untranslated** — mostly in less-travelled screens; they show in English regardless of the chosen language.
- **Tests are not gated** — 60 of 1510 tests fail on `main` and no CI step blocks a red build.

---

### For developers

- **`SectionJumpPad`** — target offsets are found by bisection on the scroll offset, then corrected with `ensureVisible` once the row mounts; the result is cached per row.
- **`subclass_refs`** — the wizard seed now writes the relation, not only the resolver-side `subclass_id`; an empty list is checked explicitly rather than relying on a `?? ` fallback that never fired.
- **`bundled_world_subclass_resolve_test`** — every subclass in every `world-blueprint.json` is resolved at its granting level and at 20, asserting the trait, always-prepared-spell and resource-pool refs land on the page.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v16.2.0 — Worlds Fit in a Zip (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v16.2.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Importing a world no longer needs a folder picker. A `.zip` with the same layout installs directly, which is the only way this was ever going to work on a phone — Android and iOS cannot pick a folder at all, so that option no longer sits in the list doing nothing there.

---

### Highlights

- **Import a world from a zip** — pick a `.zip` instead of a folder; the only import path on phones.

---

### Worlds

#### Import a world from a zip

Admin takes a `.zip` laid out like a world folder and installs it in one pass, with the same result and the same status reporting as the folder import. On Android and iOS it is the only option offered, because those platforms have no folder picker; on desktop both are available side by side.

---

### Upgrade notes

- **App version bump:** `16.1.0` → `16.2.0`.
- **Nothing to migrate:** existing worlds, packages and characters are untouched.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Combat is frozen in a world with no campaign data** — in a world that has never saved campaign data, creating an encounter or adding a row is accepted by the UI and then silently does nothing.
- **Homebrew can be lost on sign-in** — a package you made while signed out is dropped from the merge if the account already has a package with the same name, even when the two share no content.
- **Deleting a world can report an error after succeeding** — the world is gone, but the image cleanup that runs afterwards can surface its own failure as a delete failure.
- **The bundled catalog manifest is stale** — art counts and sizes listed for the bundled packs do not match what is actually shipped. Cosmetic.
- **About 188 UI strings are untranslated** — mostly in less-travelled screens; they show in English regardless of the chosen language.
- **Tests are not gated** — 60 of 1503 tests fail on `main` and no CI step blocks a red build.

---

### For developers

- **`BundledWorldsInstaller.installFromZip`** — sibling of `installFromDirectory`; both admin entry points route through one shared runner.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v16.1.0 — Players Can Actually Build Your Characters (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v16.1.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

If you wrote your own classes, species or backgrounds and then took the world online, your players never saw any of it — they joined with the plain 5e library and built characters against rules that do not exist in your world. Taking a world online now hands them your rule cards automatically, and tells you exactly what went and what stayed behind. Monsters and magic items still stay yours until you share them yourself.

---

### Highlights

- **Your homebrew rules reach your players the moment you go online** — classes, species, backgrounds, feats, spells and equipment are shared in one pass when you publish the world.
- **Monsters and loot stay private by default** — new cards in those categories no longer arrive with "Share with players" pre-ticked.

---

### Online play

#### Your rule content goes out with the world

Publishing a world now shares every rule card you wrote yourself — classes, subclasses, species, subspecies, backgrounds, feats, spells, weapons, armour, tools, gear, packs, mounts, vehicles, trinkets, traits and starter bundles — along with the lookup tables those cards point at, so a player joining the world can build a character against your rules instead of the stock ones. A dialog explains what happened, once, right after the world goes online.

- Both ways of going online do this: the toggle in world settings and **Make Online** from inside the world.
- Cards that came from an installed package are not re-sent — your players already have them.
- Monsters, animals, creature actions and magic items are deliberately left out. A rule card that references one of them will show that one reference as unresolved on the player's side; everything else about the card works.
- You can stop sharing any single card afterwards from that card's menu.

#### Share-with-players defaults match

When you create a new card, the **Share with players** box is still pre-ticked for rule content, but no longer for monsters, animals, creature actions and magic items. Before this release a homebrew boss or a piece of loot made after publishing was quietly handed to the table. You can still tick the box yourself whenever you want to share one.

---

### Smaller improvements

- **l10n** — two new keys for the sharing dialog, covered in English, Turkish, German and French.
- **Aegis** — refreshed artwork and a banner image for the bundled Act 1 world.

---

### Upgrade notes

- **App version bump:** `16.0.0` → `16.1.0`.
- **Worlds already online:** nothing is shared retroactively. Toggle the world offline and online again to seed your rule content, or share the cards individually.
- **Cards shared before this release:** untouched — the seed only adds, it never revokes.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Combat is frozen in a world with no campaign data** — in a world that has never saved campaign data, creating an encounter or adding a row is accepted by the UI and then silently does nothing.
- **Homebrew can be lost on sign-in** — a package you made while signed out is dropped from the merge if the account already has a package with the same name, even when the two share no content.
- **Deleting a world can report an error after succeeding** — the world is gone, but the image cleanup that runs afterwards can surface its own failure as a delete failure.
- **The bundled catalog manifest is stale** — art counts and sizes listed for the bundled packs do not match what is actually shipped. Cosmetic.
- **About 188 UI strings are untranslated** — mostly in less-travelled screens; they show in English regardless of the chosen language.
- **Tests are not gated** — 60 of 1492 tests fail on `main` and no CI step blocks a red build.

---

### For developers

- **`EntitySharer.seedTierContent`** — shares non-linked cards whose category is in `tier0Slugs ∪ seedTier1Slugs`; the same filter is applied to the transitive relation closure, so `seedExcludedSlugs` cannot leak in through a reference.
- **`seedAndAnnounceWorldContent`** — the single entry point both publish paths must route through; pass `campaignData` when publishing a world that is not the active one.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v16.0.0 — Content That Arrives Complete (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v16.0.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Everything you install now brings its pictures with it. Store packages had been shipping without card art, community downloads pulled their images only when you happened to scroll past a card, and nothing was ever cleaned up when you deleted a package again. This release fixes all three ends of that chain, makes the bundled D&D 5e SRD content optional when you create a world, and puts Half-Elf back on the species list.

---

### Highlights

- **Store packages come with their card art again** — 5527 images had silently gone missing from the 19 bundled packs; every pack is stamped and published with its art bundle.
- **Community downloads fetch their media up front** — a world you downloaded now opens with its pictures when you are offline.
- **SRD content is optional** — a checkbox at world creation lets you start with an empty 5e world instead of the full SRD library.
- **Half-Elf is back** — the SRD 5.1 species returns as its own card for 2014-era characters.
- **Deleting a package frees its disk space** — the roughly 50 MB of card images that came with it are swept away with it.
- **The character wizard shows the gear you are given** — equipment granted outright by your class or background is now visible in the equipment step.

---

### Content

#### Card art reaches you again

Nineteen bundled packs were rebuilt in the previous release and lost their image references in the process, so anything installed from the store arrived as blank cards. Every pack has been re-stamped and republished together with its art bundle, and the publishing command now produces and uploads that bundle itself instead of relying on someone remembering a separate step. If art is still incomplete during an install, the status line says so — "art 12/391" — rather than quietly leaving you with empty cards.

#### Half-Elf

Half-Elf was dropped from the SRD in the 2024 revision. It is back as its own species card, with Darkvision 60 ft., Fey Ancestry, Common and Elvish, and a new Skill Versatility trait for the two free skill proficiencies. It deliberately carries no ability score bonuses — those come from your background in the current rules, and stacking the old +2/+1 on top would be wrong.

#### Aegis

The Kayıt Ruhu and Pul Bağıtlısı subclasses are now adapted from Clockwork Soul and Drakewarden, and the world ships with its artwork bundled. A batch of card images that had come back looking modern — cranes, lamps, mirrors — were redrawn period-correct.

---

### Worlds

#### Starting a world without the SRD

The world creation dialog has a new **Add D&D 5e SRD content** checkbox. It is on by default and only appears when you pick the built-in 5e template. Turn it off and the world starts empty, and it stays empty — previously a world would quietly re-acquire the SRD package the next time you opened it.

---

### Character creation

#### Equipment you are given, not chosen

Gear that your class or background grants unconditionally used to land on the sheet without ever appearing in the wizard, so a build whose kit involved no choices read as "no equipment". The equipment step now shows those items as a card of their own, alongside the choices you actually make.

---

### Smaller improvements

- **Marketplace** — the download button shows progress as the media is fetched.
- **Read-only cards** — structured lists (traits, grants, benefits) render as readable text instead of the editor's grid of empty boxes; prose cells render their markdown instead of printing `**` and `###`.
- **l10n** — one new key for the SRD checkbox, covered in English, Turkish, German and French.

---

### Bug fixes

- **Packages** — deleting a package or a world now deletes the card images that came down with it. Images still referenced by another package, another world, or by something in the trash are kept.
- **Worlds** — deleting a world no longer leaves its open cards, tabs, filters, searches and PDF tabs behind for the next world that happens to take the same name.
- **Worlds** — the app no longer crashes on opening a world whose remembered PDF tab points at a file that is gone; saved PDF tabs are checked against disk before being reopened.

---

### Deprecations & removals

- **The separate art upload script** — publishing the catalog now builds and uploads the art bundle itself; the standalone upload step is gone.

---

### Upgrade notes

- **App version bump:** `15.10.0` → `16.0.0`.
- **Content versions:** the built-in SRD content is re-versioned, so existing installs pick up Half-Elf and the restored art on first launch.
- **Existing worlds:** nothing is rewritten. A world created before this release keeps its SRD content; the opt-out applies only to new worlds.
- **Packages installed before this release:** re-download from **Marketplace → Official** to pick up card art that was missing.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Combat is frozen in a world with no campaign data** — in a world that has never saved campaign data, creating an encounter or adding a row is accepted by the UI and then silently does nothing.
- **Homebrew can be lost on sign-in** — a package you made while signed out is dropped from the merge if the account already has a package with the same name, even when the two share no content.
- **Deleting a world can report an error after succeeding** — the world is gone, but the image cleanup that runs afterwards can surface its own failure as a delete failure.
- **The bundled catalog manifest is stale** — art counts and sizes listed for the bundled packs do not match what is actually shipped. Cosmetic.
- **About 188 UI strings are untranslated** — mostly in less-travelled screens; they show in English regardless of the chosen language.
- **Tests are not gated** — 60 of 1492 tests fail on `main` and no CI step blocks a red build.

---

### For developers

- **`srdCorePackVersion`** — 1.4.0 → 1.5.0 for the Half-Elf row and the Skill Versatility trait.
- **`CampaignRepository.create`** — takes `includeSrd`; opting out writes `_srdCoreOptOut: true` into the world settings blob, which the `_loadFromDb` self-heal also honours.
- **`FirstPartyArtService.sweepUnreferenced`** — single-pass scan of `cacheDir/art/` against all live refs (`package_entities`, `world_entities`, `trash_items`, `world_characters`), no refcount table; called outside the transaction by `_purgePackage` and world delete.
- **`stamp_art_refs.py`** — preserves line endings (dnd5e-srd is CRLF); `test/tool/pack_art_refs_test.dart` is the Dart equivalent of `--check` and runs in a normal `flutter test`.
- **`publish_catalog.dart`** — invokes `pack_art_bundles.py` before the manifest; `--skip-art` opts out and the exit code propagates.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v15.10.0 — Subclasses That Actually Do Something (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v15.10.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Pick a subclass from one of the bundled third-party packs and, until now, your character sheet stayed empty. This release makes those subclasses put their features on the sheet, gives every resource counter a readable name instead of a slug, and caps how many cards a database panel keeps open so phones stop drowning in tabs.

---

### Highlights

- **Third-party subclasses fill the sheet** — 82 subclasses that used to grant nothing now list their features at the right level.
- **Resource counters read like names** — "Hunters Mark No Slot Uses" is now "Hunter's Mark".
- **Open cards are capped** — 5 on a phone, 15 on desktop; the oldest closes as you open new ones.

---

### Character creation

#### Subclasses from bundled packs grant their features

Every named feature of a subclass in the bundled Open5e packs — Tome of Heroes, Open5e Original, Tal'Dorei, Level Up Adventurer's Guide, Black Flag — now appears on the character sheet as its own class-feature card, at the level the subclass first grants it. The Marshal and Mechanist base classes were equally empty and get the same treatment. A subclass that improves at several levels still produces one card, not one per level.

The cards carry the text as written upstream, so nothing rolls or calculates itself — but the feature is now on the sheet where you can see it and use it.

#### Resource pools have real names

Counters on the sheet were named after the internal key that defines them, which is why a Ranger saw "Hunters Mark No Slot Uses". Pools now carry an authored display name, all 36 built-in ones are labelled, and the Aegis world labels its six in Turkish with the diacritics intact.

---

### Database

#### A panel keeps only its most recent cards

Each database panel now holds at most 5 open cards on a phone and 15 on desktop. Open a new one past the limit and the oldest closes. Nothing is lost: the history button and the sidebar still list everything you have looked at.

---

### Aegis

- **Salgı Püskürtmesi** — the level 11 ability now shows its "one free use per long rest" counter on the character sheet.
- **Action card artwork** — Dengeyi Geri Ver, Fihrist Hali, Refleks Direnci and Sayım had images generated from their category rather than their meaning (a lizard, a metal creature, a generic drake, a winged figure). All four now use the correct image.

---

### Upgrade notes

- **App version bump:** `15.9.0` → `15.10.0`.
- **Content versions:** the built-in content and the bundled packs are re-versioned so the fixes reach existing installs on first launch — without it, a card created earlier keeps its slug-named counters.
- **Existing characters:** nothing is rewritten. Re-open a character to see its subclass features appear.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Third-party subclass features are name-only** — the features are on the sheet, but they carry upstream prose and no typed mechanic, so nothing is rolled or added automatically. "Path of Hellfire" ships no features at all upstream and still grants nothing.
- **Aegis: Mühür Kalkanı has the wrong artwork** — the action card shows a shield-bearing turtle; it waits on a new drawing.
- **Per-day limits on creature actions are not shown** — a per-day use count authored on a creature action never renders a counter; use a resource pool on a trait or feat card instead.
- **Downloaded card art is never cleaned up** — images downloaded with an official package stay in the app's cache after the package is removed, and there is no size cap on that cache. Clearing the app's cache removes them.
- **Deleted marketplace listings leave their images in R2** — when the publisher deletes a shared world the listing goes away but the uploaded media is not removed. No user-visible effect.

---

### For developers

- **`_mintFeatureFeats`** — the Open5e importer mints a class-feature `feat` per named feature and points the first granting row at it; `granted_at_level` is derived from sibling rows instead of defaulting to 1.
- **`resource-pool.display_name`** — new in builtin schema 2.9.0; `kResourcePoolLabels` supplies the 36 built-in labels, slug fallback survives for unlabelled rows.
- **Content versions** — builtin schema 2.8.0 → 2.9.0, `srdCorePackVersion` 1.3.0 → 1.4.0, `packVersion` 2.0.0 → 2.1.0; the 19 rebuilt packs are published to R2 at @2.1.0.
- **`writeManifest`** — no longer rewrites `manifest.json` from stale state.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v15.9.0 — Phone-First Database (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v15.9.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

This release rebuilds how you move between cards on a phone: the tab bar is gone, and a new history button gets you back to anything you looked at recently. Alongside it, character creation stops showing every piece of SRD content twice and finally applies the grants that packaged subclasses promise.

---

### Highlights

- **Card history on phones** — a new button at the bottom right of the database jumps back to any of your last 50 cards.
- **Full-width cards on phones** — the database tab bar is gone, so a card gets the whole screen.
- **Search that stays put** — the database search box remembers what you typed, per world.

---

### Database

#### Moving between cards on a phone

The tab strip above the card is gone on phones. In its place there is a history button at the bottom right: tap it and a sheet lists the last 50 cards you opened, in the same row style as the sidebar — coloured category dot, name and source, category label — so you can jump straight back to anything without retracing your steps.

#### Search is remembered per world

Whatever you type in the database search box stays there when you leave and come back, and it is kept separately for each world, exactly like the category filters already were.

---

### Bug fixes

- **Character creation** — SRD content (fighting styles, spells, feats, species) no longer appears twice in the editor and wizard pickers. Cards you already created keep their selections.
- **Packaged subclasses** — a subclass from a bundled or imported package now actually grants its traits, feats, actions and spells. Granted spells show up on the character sheet in their own card, and stay correct if the underlying content changes.
- **Entity sidebar on tablets** — a one-finger swipe in the database list scrolls again instead of picking up a card; dragging now needs a long press on every touch device, not just phones.

---

### Upgrade notes

- **App version bump:** `15.8.0` → `15.9.0`.
- **Existing characters:** the duplicate-content fix is read-time only — nothing is rewritten, and a character created without a world keeps resolving its SRD picks after you bind it to one.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Most third-party subclasses have no mechanical grants** — 82 of the 117 subclasses in the bundled Open5e packs carry only descriptive text, so picking one grants nothing on the sheet. The source data has no mechanical fields to import. The built-in SRD subclasses and the bundled Aegis world are unaffected.
- **Downloaded card art is never cleaned up** — Images downloaded with an official package stay in the app's cache after the package is removed, and there is no size cap on that cache. Clearing the app's cache removes them.
- **Deleted marketplace listings leave their images in R2** — When the publisher deletes a world they shared on the marketplace, the listing goes away but the uploaded media is not removed. No user-visible effect.

---

### For developers

- **`EntityRowTile`** — the sidebar row is now a shared widget, used by both the sidebar and the new history sheet.
- **`dbSearchByWorld`** — sidebar search text is persisted per world, on the same path as the filter state.
- **`mergeCampaignOverBuiltin`** — single (categorySlug, name) dedupe for campaign-over-builtin entity maps, returning a lazy view: suppressed builtin ids stay resolvable through `operator[]` but no longer appear in `keys`/`values`/`entries`.
- **Grant envelopes** — the wizard grant reader, both editor absorb paths and the structured-list widget now accept `{_ref|slug|_lookup, name}` cells, and `collectLevelGrants` reads `granted_spell_refs`/`granted_cantrip_refs`.
- **Debug builds** — desktop window minimum is 300x400 so the mobile layout can be exercised.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v15.8.0 — Player-Safe Shares (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v15.8.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

This release makes sharing a card with your players safe by default: DM-only content is stripped from the copy the players receive. It also finishes the character creation wizard's equipment and tool handling, so a freshly made character arrives with the gear and proficiencies its class and background promise.

---

### Highlights

- **DM-only fields never leave your table** — secrets, tactics and DM notes are removed from any card you share with players.
- **Characters start with their full kit** — background and class tools, default inventory, and the standard equipment pack are all applied at creation.

---

### Sharing

#### DM-only content is stripped from shared cards

When you share a card with your players, every field marked DM-only or private in the schema — secrets, tactics, and the card's DM notes — is now removed from the copy they receive. Your own card is untouched; only the outgoing copy is trimmed. This applies to cascaded shares too: a monster pulled in as a relation of a shared scene is redacted the same way.

---

### Character creation

#### Tools, kits and equipment are applied without extra taps

The wizard now grants tool proficiencies from your **background** as well as your class, so an Acolyte arrives with Calligrapher's Supplies rather than an empty list. Any unconditional starting kit a class or background defines is added to the character's inventory instead of only appearing on the sheet summary. And if you skip the equipment step, the first listed option of each equipment group (the standard kit) is picked for you, so no character is created empty-handed.

---

### Bug fixes

- **Character sheet** — the lineage/subspecies row is now tappable when the selected value is a real card, opening it like other linked cards.
- **LAN sync** — worlds and packages whose name contains a character that can't be used in a folder name (like `:`) now transfer their images correctly; previously the media folder was never found and the pictures were silently left behind.

---

### Upgrade notes

- **App version bump:** `15.7.0` → `15.8.0`.
- **Already-shared cards:** cards shared before this release keep the payload they were sent with — re-share them to apply the redaction.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Downloaded card art is never cleaned up** — Images downloaded with an official package stay in the app's cache after the package is removed, and there is no size cap on that cache. Clearing the app's cache removes them.
- **Deleted marketplace listings leave their images in R2** — When the publisher deletes a world they shared on the marketplace, the listing goes away but the uploaded media under `pub/` in R2 is not removed, so the objects stay and keep costing storage. No user-visible effect; needs a cleanup pass (or delete-time media removal).

---

### For developers

- **`redactDmOnly`** — new function in `entity_share_prepare.dart`, applied to every outgoing share payload; it drops `FieldVisibility.dmOnly`/`private_` attribute keys and blanks `dm_notes`.
- **`buildSeedFields`** — resolves `granted_tool_refs` and `default_inventory_refs` through `resolveEntityRefList`, so both plain ids and soft-ref maps work, and records the defaulted equipment pick in `equipment_choices` so the resolver agrees with the sheet.
- **`LanSyncSession`** — media collection now goes through `LocalMediaLocalizer.worldDir`/`packageDir` instead of joining the raw name onto `AppPaths`.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v15.7.0 — The Aegis Module (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v15.7.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

This release ships the first installable world module, Aegis Act 1, and fixes a couple of rough edges in the database and media import paths.

---

### Highlights

- **Aegis Act 1 world module** — a ready-to-import world folder covering Gümüşsu and Gizli Liman, with campaign, lore, location, NPC, monster, scene, encounter, quest, and trinket cards.

---

### Worlds

#### Aegis Act 1

A new world module, `aegis-act1`, is available as a zip under Admin → Import world folder. It contains 38 entities: a 5-page campaign, lore, locations, NPCs, monsters, scenes, an encounter, quests, and a trinket, scoped to the finished parts of the Aegis story. It installs without a rebuild and works fully offline.

---

### Bug fixes

- **Database screen** — switching tabs no longer occasionally reopened a stale selection; the consumed selection is now tracked correctly.
- **Media import** — directory names used when localizing imported media are now sanitized, preventing invalid folder names from breaking the import.

---

### Upgrade notes

- **App version bump:** `15.6.0` → `15.7.0`.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Downloaded card art is never cleaned up** — Images downloaded with an official package stay in the app's cache after the package is removed, and there is no size cap on that cache. Clearing the app's cache removes them.
- **Deleted marketplace listings leave their images in R2** — When the publisher deletes a world they shared on the marketplace, the listing goes away but the uploaded media under `pub/` in R2 is not removed, so the objects stay and keep costing storage. No user-visible effect; needs a cleanup pass (or delete-time media removal).

---

### For developers

- **`BundledWorldsInstaller.installFromDirectory`** — the Aegis module exercises the folder-import path (not the manifest-bundled path); see `flutter_app/assets/worlds/aegis/README.md` §4.7 for the re-zip command.
- **`LocalMediaLocalizer.dirSafe`** — new method sanitizing directory names before they're used on disk.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v15.6.0 — Import, Share, and Stream Media (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v15.6.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

This release adds three new capabilities: importing world folders directly from your device, sharing individual entities with other players, and streaming media on demand during a session. All three work offline-first and require no account for local use.

---

### Highlights

- **Import world folders from disk** — bring your own world files directly into the app.
- **Entity sharing** — share characters and other entities with other players.
- **On-demand media sharing** — media is shared only when needed during a session.

---

### Import

#### Import world folders from disk

You can now import a world folder directly from your device's storage. The app reads the folder structure and creates a new world with all its content. This is useful for sharing worlds offline or moving worlds between devices. Look for the new import option in the admin screen.

### Sharing

#### Entity sharing

You can now share individual entities (characters, items, etc.) with other players. When you share an entity, it becomes available to the recipient's world, including its images and data. Sharing triggers are integrated into the entity sidebar.

### Media

#### On-demand media sharing and session gate

Media is now shared on demand during a session. When a player joins, only the media needed for the current session is transferred, reducing bandwidth and storage usage. A session gate ensures media is only available while the session is active.

---

### Smaller improvements

- **l10n** — new translation keys for import and sharing dialogs in English, Turkish, German, and French.

---

### Upgrade notes

- **App version bump:** `15.5.0` → `15.6.0`.
- **In-app migrations:** One migration adds a reporting mechanism for missing transient SHAs (idempotent).
- **Backwards-compat caveat:** existing worlds remain unchanged; new import feature requires storage permissions on Android.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Downloaded card art is never cleaned up** — Images downloaded with an official package stay in the app's cache after the package is removed, and there is no size cap on that cache. Clearing the app's cache removes them.
- **Deleted marketplace listings leave their images in R2** — When the publisher deletes a world they shared on the marketplace, the listing goes away but the uploaded media under `pub/` in R2 is not removed, so the objects stay and keep costing storage. No user-visible effect; needs a cleanup pass (or delete-time media removal).

---

### For developers

- **`SharedMediaCourier`** — manages transfer of media to the transient pool on demand.
- **`MissingMediaReporter`** — reports unresolved transient SHAs after sharing events.
- **`BundledWorldsInstaller.importFromDisk`** — new method to import a world folder from device storage.
- **`EntitySharePrepare`** — enhanced with new triggers for entity sharing.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v15.5.0 — Publishing Tells You the Truth (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v15.5.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Publishing to the Marketplace used to be able to succeed with pictures missing — the listing looked fine to you and opened blank for whoever downloaded it. It no longer does that: if any image cannot be uploaded, publishing stops and tells you how many failed, in your own language. Nothing you have to do; the change applies to your next publish.

---

### Highlights

- **Publishing no longer half-succeeds** — a listing is published only when every one of its images made it to the cloud.

---

### Marketplace

#### A publish either takes all your art or none of it

When you publish a world or a package, its images are uploaded first. If even one of them fails — a dropped connection, a file that has since been moved or deleted on your device — the publish is cancelled and you get a message naming how many files failed. Previously the listing went out with the failed images still pointing at files on your own machine, which meant it opened without art for everyone who downloaded it, with no sign anything had gone wrong.

Anything that did upload before the failure is released again, so a cancelled publish leaves nothing behind. Just fix the missing file (or retry on a better connection) and publish again.

---

### Smaller improvements

- **l10n** — new message for a cancelled publish, translated in English, Turkish, German and French.

---

### Upgrade notes

- **App version bump:** `15.4.0` → `15.5.0`.
- **In-app migrations:** None. No local schema changes.
- **Backwards-compat caveat:** listings published before this release may still contain images that never reached the cloud; re-publish them if they open without art.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Downloaded card art is never cleaned up** — Images downloaded with an official package stay in the app's cache after the package is removed, and there is no size cap on that cache. Clearing the app's cache removes them.

---

### For developers

- **`PublishMediaPinFailure`** — thrown by `publishSnapshot` when `PublishMediaPinner` reports any failed ref; carries the count only, so the message is localized at the dialog.
- **Retry safety** — a failed ref is not retried within the same publish; retrying would reserve and release the same content-addressed object twice and enqueue a second stale eviction row.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v15.4.0 — Peek at Any Card (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v15.4.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Long-press almost anything that names a card — a class, a spell in the wizard, a feat, an entry in the `+` picker — and you get the full card without leaving what you were doing. Previews now show the card's picture too. Package screens also stopped sharing each other's filters.

---

### Highlights

- **Long-press preview everywhere** — wizard pickers, feat/tool/skill/spell options and the `+` selector list all open a read-only card on long press.
- **Previews show the art** — the card's picture appears above the title.
- **Per-package filters** — each package screen keeps its own category/source filter instead of inheriting the last one.

---

### Features

#### Long-press to preview a card

In the character creation wizard (class, background, species, lineage, subclass, spells, feats and the tool/skill/spell choice rows) and in the `+` entity selector list, a long press opens the card read-only. A single tap still selects, so nothing about picking changed.

#### Previews show the card's picture

The preview shows the card's art as a horizontal strip above the title, scaled to fit rather than cropped. This covers both the newer multi-image slot and the original single-portrait slot, which is where most cards' art actually lives.

#### Each package screen remembers its own filters

Category, source, sharing and sort filters are now keyed per package. Previously every package screen shared one key and picked up whatever filter you had left on another.

---

### Bug fixes

- **Download progress message in the official package dialog** — simplified to say what is actually happening during an install.

---

### Upgrade notes

- **App version bump:** `15.3.2` → `15.4.0`.
- **In-app migrations:** None. No schema changes.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Downloaded card art is never cleaned up** — Images downloaded with an official package stay in the app's cache after the package is removed, and there is no size cap on that cache. Clearing the app's cache removes them.

---

### For developers

- **`EntityPreviewLongPress`** — the shared wrapper for long-press previews; takes an `Entity` plus an entity map, so it works with `wizardEntitiesProvider` rows that are not in `entityProvider`.
- **`_PreviewBody`** now renders `imagePath` + `images` combined, matching what `entity_card` draws.
- **`EntitySidebar.filterScope`** — filter persistence key; `PackageScreen` passes `pkg:<name>`.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v15.3.2 — Class Cards Get Their Picture (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v15.3.2) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

The twelve built-in D&D classes now have illustrations like every other card, and installing a large official package no longer risks the app running out of memory partway through. Nothing you have to do — the class art is in the app, and the download fix applies to the next package you install.

---

### Highlights

- **Illustrated class cards** — all twelve SRD classes ship with their own picture, bundled in the app.

---

### Content

#### Class cards are illustrated

Barbarian through Wizard now look like the rest of your collection instead of being the only cards without a picture. The images are included in the app, so they work offline with no download and no account, and they are AI-generated like the rest of the built-in art.

---

### Bug fixes

- **Installing a big official package could crash or stall on phones** — Fixed. The package's art is now written straight to storage as it arrives instead of being held in memory first; the largest package is about 100 MB, which was enough to run a phone out of memory mid-install.

---

### Upgrade notes

- **App version bump:** `15.3.1` → `15.3.2`.
- **In-app migrations:** The built-in SRD package re-seeds itself on first launch to pick up the class art. Idempotent, and your own edits to those cards are untouched.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Downloaded card art is never cleaned up** — Images downloaded with an official package stay in the app's cache after the package is removed, and there is no size cap on that cache. Clearing the app's cache removes them.

---

### For developers

- **`FirstPartyCatalogService.downloadCatalogTo`** — streams a catalog object to a file; `prefetchBundle` uses it for the art zip instead of buffering the whole archive.
- **Per-image art download is gone** — `FirstPartyArtService.prefetch` was removed and `resolve` no longer hits the network. R2 keeps only `catalog/art-bundle/{slug}@{ver}.zip`, so a package with no published bundle simply has no art.
- **`srdCorePackVersion` → `1.3.0`** — forces the SRD re-seed that adds `class` to the arted slugs.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v15.3.1 — Card Art Actually Arrives (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v15.3.1) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

v15.3.0 shipped card art for the official packages, but most of it never made it onto your device: installing a package asked for a thousand-plus images one at a time, the server started refusing partway through, and the ones it refused were silently skipped. A package now downloads its art as a single file, so it either arrives or fails loudly. Reinstall any official package you downloaded on v15.3.0 to get its missing pictures.

---

### Bug fixes

- **Card art was missing after downloading an official package** — Fixed. Large packages lost most of their images during install; the cards fell back to no picture with no error shown. The art now downloads as one bundle instead of one request per image, which also makes the install noticeably faster.

---

### Upgrade notes

- **App version bump:** `15.3.0` → `15.3.1`.
- **In-app migrations:** None. No schema changes.
- **Packages installed on v15.3.0:** Reinstall them from **Marketplace → Official** to pull down the art that was dropped. Images that did arrive are kept and not re-downloaded.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Downloaded card art is never cleaned up** — Images downloaded with an official package stay in the app's cache after the package is removed, and there is no size cap on that cache. Clearing the app's cache removes them.

---

### For developers

- **`catalog/art-bundle/{slug}@{ver}.zip`** — one archive per package, produced and uploaded by `tool/art_gen/pack_art_bundles.py`. `FirstPartyArtService.prefetchBundle` fetches it, unpacks it streaming from disk, and falls back to per-image downloads for anything missing — so a package with no bundle published still installs the old way.
- **Root cause** — per-image installs blew past the worker's public catalog rate limit (300 requests/minute per IP) and the 429s were swallowed as "image unavailable".

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v15.3.0 — Card Art (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v15.3.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Cards have pictures now. Every monster, spell, magic item, feat, species, subspecies, subclass and background in the built-in D&D SRD ships with its own illustration, and the 21 official packages in **Marketplace → Official** bring another 6,166 between them. All of the art is AI-generated, and the app says so wherever it is offered. Nothing else about your content changes — the images sit on the cards you already have.

---

### Highlights

- **1,247 illustrated cards in the built-in SRD** — included in the app, so they work offline and cost you no download.
- **6,166 more across the official packages** — downloaded with the package, not one-by-one as you browse.
- **Honest package sizes** — an official package now advertises the size of its art along with its content, so 100 MB never arrives as a surprise.
- **AI generation is labelled** — every package that carries card art says so on its download page.

---

### Content

#### Illustrated cards

The built-in SRD 5.2.1 package now has an image on all 1,247 of its monsters, spells, magic items, feats, species, subspecies, subclasses and backgrounds. These are bundled inside the app: they show up with no download, no account and no network.

The official packages carry their own art, downloaded when you install the package. The larger ones are substantial — Vault of Magic alone is 1,063 images and about 104 MB — so check the size on the download page before installing over mobile data.

The images are generated with AI. The download page for any package that has them shows how many there are and states that they are AI-generated.

#### Package downloads include the art

Before, a package installed in a couple of seconds and then fetched each image the first time you scrolled to the card — quick to install, but every card you opened for the first time made you wait, and the advertised size was only the text.

**Before (v15.2.0):** the package downloads; images arrive later, one at a time, as you browse.
**After (v15.3.0):** the package downloads its images too, with a progress count, and the size shown on the download page includes them.

---

### Smaller improvements

- **Download dialog** — an official package now lists its card-image count and the AI-generation notice under the download size.
- **Install progress** — the dialog shows how many images have arrived while a package is installing.
- **l10n** — three new strings (image count, AI notice, download progress) in English, Turkish, German and French.

---

### Upgrade notes

- **App version bump:** `15.2.0` → `15.3.0`.
- **In-app migrations:** None. No schema changes.
- **Already-installed official packages:** Reinstall from **Marketplace → Official** to pick up the card art — an existing install is not backfilled.
- **App size:** The installed app is about 52 MB larger, because the built-in SRD's images ship inside it.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Downloaded card art is never cleaned up** — Images downloaded with an official package stay in the app's cache after the package is removed, and there is no size cap on that cache. Clearing the app's cache removes them.

---

### For developers

- **`dmt-art://{uuid}.webp`** — a fifth asset-ref scheme, resolved app bundle first (`assets/art/srd/`) then the worker's public `catalog/art/` route. Where an image lives is deliberately not encoded in the ref, so the bundled subset can change with no data migration.
- **`art_count` / `art_bytes`** — emitted per package entry by `build_catalog.dart` and folded into `CatalogEntry.downloadBytes`. Bundled images count toward `art_count` but not `art_bytes`.
- **Art pipeline** — `tool/art_gen/bundle_srd_art.py` builds the bundled subset, `stamp_art_refs.py` writes the refs into the packs, `cloudflare/upload_art.sh` publishes the originals to R2. Steps and ordering in `tool/art_gen/OPERATIONS.md`.
- **`srdCorePackVersion`** — bumped to `1.2.0`; the built-in pack's entities now carry `image_path`.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v15.2.0 — Cairn Second Edition (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v15.2.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

A content release. Cairn — a lightweight, classless fantasy adventure game — is now available as two official packages you can download from **Marketplace → Official**: the second-edition rulebook content and a separate collection of community-contributed relics, spellbooks and equipment. Both are free, CC BY-SA 4.0, and install alongside your 5e content without touching it. Alongside that, imported player characters now show their species and class as real links, and pinning works inside package editors again.

---

### Highlights

- **Cairn Second Edition package** — 584 cards: 145 monsters, 100 spells, 46 relics, 20 backgrounds, hirelings, gear and lore.
- **Cairn Community Content package** — 627 more cards, mostly relics, spellbooks and equipment, each carrying its own contributor credit.
- **Species and class on imported characters resolve properly** — the sheet now shows the live card, and the lineage picker appears where it should.

---

### Content

#### Cairn Second Edition

Download it from **Marketplace → Official**. It brings the whole second-edition reference library across: 145 monsters with their actions, 100 spells, 46 relics, 20 backgrounds, 12 hirelings, plus weapons, armour, vehicles, mounts, services, adventuring gear and 27 lore entries covering the rules text and the setting.

Cairn is its own game, not a 5e supplement — the cards use the same editors and the same card types you already know, but the numbers are Cairn's. Installing it does not change or overwrite anything in your 5e content, and character creation keeps offering only 5e-compatible packages, so a Cairn install cannot wander into a 5e character sheet.

#### Cairn Community Content

A second, separate package for the community-contributed material: 244 pieces of equipment, 216 spells, 126 relics, 38 services and 3 lore entries. It is split out because the attribution is different — the core package is one author, while every card here credits the individual contributor it came from, shown in the card's source line.

---

### Bug fixes

- **Species and class stayed unlinked on imported characters** — Fixed. A player character that comes with a downloaded world now resolves its species and class to the installed cards, so the sheet shows the live name and the subspecies picker appears. A reference to content you have not installed still falls back to the recorded name, by design.
- **Pinning did not work inside a package** — Fixed. The pin button on cards opened from a package editor now behaves the same as everywhere else.
- **Deleting a world bricked its characters** — Fixed. World deletion clears the characters' world link, so they survive as ordinary characters and open normally; a character still pointing at a world that is gone repairs itself the next time it is opened.
- **Signed-out users could get stuck on a claimed character** — Fixed with the item above: the character opens and can be released or deleted again.

---

### Upgrade notes

- **App version bump:** `15.1.1` → `15.2.0`.
- **In-app migrations:** None. No schema changes.
- **Cairn packages:** Not installed automatically — download them from **Marketplace → Official** when you want them. They can be removed again like any other package.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Nothing is open at the time of this release.

---

### For developers

- **Per-entry `source` in world blueprints** — A blueprint row may now carry a `source` as a *sibling* of `mapping`, overriding the manifest title for that row; it is deliberately not inside `mapping`, because the `creature-action` and `trait` schemas declare a real `source` field. Authoring rules in `tool/content/world-blueprint.md`.
- **`metadata.game_system`** — Character creation filters package families by this key, which is what keeps non-5e packs (like the two Cairn ones) out of the 5e wizard.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v15.1.1 — Marketplace Downloads Fixed (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v15.1.1) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

A repair release. Downloading anything from the Marketplace was broken on the published builds — worlds silently refused to install, packages failed with an error, and no cover images ever appeared. All three had the same cause and are fixed. Adventure PDFs are also no longer downloaded by the app; the install dialog now links out to the publisher instead.

---

### Marketplace

#### Downloads and banners

On the builds published to GitHub, the app could browse the Marketplace but not actually download from it: worlds ended on "retry" with no error, packages failed outright, and no listing ever rendered its banner. The address of the content server is now built into the app rather than supplied at build time, so a released build always knows where to fetch from.

#### Adventure PDFs

Official adventures whose PDF belongs to the publisher no longer try to pull that file down during install. The install dialog now shows **Download the adventure PDF from the publisher** as a link — tap it and it opens in your browser. Nothing else about the install changes; maps, tokens and handouts still come with the world.

---

### Smaller improvements

- **l10n** — New `catalogExternalPdfLink` string, translated in English, Turkish, German and French.

---

### Bug fixes

- **Marketplace world download silently fails** — Fixed. Worlds now install on release builds.
- **"Bad state: Catalog payload unavailable"** — Fixed. Package downloads no longer throw.
- **Missing banner images** — Fixed. Listings render their covers.

---

### Upgrade notes

- **App version bump:** `15.1.0` → `15.1.1`.
- **In-app migrations:** None. No schema changes.
- **Previously failed downloads:** Just retry them — nothing to clean up first.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Deleting a world bricks its characters** — A character claimed from an installed world can no longer be opened once that world is deleted.
- **Signed-out users can get stuck on a claimed character** — Without an account, a character owned from a deleted world can be neither released nor opened.
- **Portraits are not carried over when you create an account** — Characters created before signing up lose their portraits; re-attach the image manually.
- **Bundled world references stay soft** — Species and class references on imported player characters show the recorded name rather than a live link.

---

### For developers

- **`WorkerConfig.baseUrl`** — Single source for the Cloudflare Worker base, with a default so a missing `--dart-define=DMT_WORKER_URL` can no longer produce a browse-only Marketplace; the define still overrides for staging/self-host.
- **`FirstPartyCatalogService.fetchExternal` removed** — The client never downloads externally-hosted adventure PDFs; entries in `externalFiles` render as outbound links.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v15.1.0 — Pinned Entities, Two New Worlds, Guest Character Release (Beta)

**Release date:** September 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/beta-v15.1.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Two new D&D 5E adventures are up in the Marketplace, guests can release a character without an account, and the entities you use most can be pinned to the top of the database sidebar. Character sheets and entity lists also open noticeably faster.

---

### Highlights

- **The Cold Bounty** — New D&D 5E world: cold mountain survival for 4-6 2nd-level characters (1Shot Adventures).
- **Army of the Damned** — New D&D 5E world: gothic horror on Innistrad, 1st to 5th level (fan-made, Tomer Abramovici).
- **Pin entities to the top** — Pin any NPC, location or item and it sorts first in the database sidebar, in every sort mode.
- **Guest character release** — Release a character without an account; it stays released across sessions.
- **Claim / Release in the sidebar** — Toggle ownership straight from a character row's menu, no need to open the editor.
- **Faster editor and lists** — Large character sheets and long entity lists open and scroll faster.

---

### Worlds & Content

Both new adventures are downloaded from **Marketplace → Official**, like every other world — no account needed.

#### The Cold Bounty

**The Cold Bounty** by JC Connors (1Shot Adventures): a cold mountain survival adventure for 4-6 2nd-level characters.

#### Army of the Damned

**Army of the Damned**, a fan-made gothic-horror module set on Innistrad by Tomer Abramovici. It takes four 1st-level characters to 5th: into Stensia after an artifact of the Church of Avacyn, through a haunted manor, the siege of Shadowgrange, and finally Mauer Estate. Maps, artwork and handouts come with it; the adventure PDF is not redistributed — the card links to the publisher's own download.

---

### Database

#### Pinned entities

Every entity card now has a pin button. Pinned entities sort to the top of the database sidebar in every sort mode, marked with a pin glyph, so the NPCs and locations you keep reaching for stay one tap away.

Pins belong to the world, not to your device, so they survive publishing, downloading and sync — an adventure can ship with the author's own pins already set, as both new worlds do. The package sidebar (another world's entities) does not pin.

---

### Characters

#### Guest character release

Without an account you can now release a character you no longer want, and it stays released the next time you open the app.

#### Claim / Release in the sidebar

Each character row's menu now shows **Claim** or **Release** depending on whether you own it. Ownership is local, so this works in offline worlds too.

---

### Smaller improvements

- **Faster character editor** — Large sheets cold-start quicker.
- **Faster entity lists** — Cards render as they scroll into view instead of all at once.
- **Docs** — Release notes and known issues now live together under `docs/`.

---

### Bug fixes

- **Half-empty proficiency tables** — Characters imported from a downloaded world showed only their proficient skills and saves; all rows now show up.
- **Slow character editor** — Opening a large character sheet no longer stalls.
- **Entity list stutter** — Scrolling long entity lists no longer rebuilds off-screen cards.

---

### Upgrade notes

- **App version bump:** `15.0.0` → `15.1.0`.
- **In-app migrations:** None. No schema changes.
- **New worlds:** The Cold Bounty and Army of the Damned appear in **Marketplace → Official** — nothing to do but download them.
- **Existing worlds:** Unchanged. Pinning is opt-in per entity.

---

### Known issues

The full, continuously updated list lives in [KNOWN_ISSUES.md](KNOWN_ISSUES.md). Open at the time of this release:

- **Deleting a world bricks its characters** — A character claimed from an installed world can no longer be opened once that world is deleted.
- **Signed-out users can get stuck on a claimed character** — Without an account, a character owned from a deleted world can be neither released nor opened.
- **Portraits are not carried over when you create an account** — Characters created before signing up lose their portraits; re-attach the image manually.
- **Bundled world references stay soft** — Species and class references on imported player characters show the recorded name rather than a live link.

---

### For developers

- **Guest release marker** — A `kGuestReleasedOwnerId` sentinel records the release locally; `normalizedOwnerId` strips it before any server call.
- **Pins** — Stored in the world's settings, so they travel with publish/download and sync rather than living on-device.
- **Army of the Damned stat blocks** — Image-only in the source PDF, transcribed by hand into each monster's Traits & Features; author typos kept verbatim.
- **Editor performance** — Character resolution inputs are memoized and entity cards build lazily.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v15.0.0 — Bundled World Pipeline, Class Resources, Offline SRD (Beta)

**Release date:** August 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v15.0.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

This release rebuilds how ready-made worlds get into the app. Bundled adventures now install their player characters, maps, tokens and handouts properly instead of dropping half of them on the floor, and their text cross-links to the entities it mentions. Character sheets gain a real Class Resources tracker for Rage, Bardic Inspiration, Channel Divinity and the rest, and the full SRD 5.2.1 package now ships inside the app so first-run content works with no network. NPC and monster sheets pick up free-text description, traits, spellcasting and equipment fields alongside the existing structured references.

> **Heads-up for anyone who installed a bundled world on 14.x:** re-install it from Admin → Bundled Worlds. Earlier release builds shipped the world manifest without its media or blueprints, so previously installed copies can be missing images and player characters.

---

### Highlights

- **New Worlds in Marketplace** - The first world shared is **99 Devils of Uzrah's Palace** (Shadowdark, 1Shot Adventures), live under **Marketplace → Official**. Six more adventures are staged in the repo and will ship as their blueprints are converted: *Army of the Damned*, *Cold Bounty*, *Dark Wicche*, *Final Voyage of Draengr Thar*, *Moon of Thorns* (OSR) and *The Siren's Citadel*.
- **Class Resources tracker** — Rage uses, Bardic Inspiration, Channel Divinity, Sorcery Points and friends now show on the character sheet with spendable counters.
- **Font of Magic conversion** — Convert sorcery points to spell slots directly from the Class Resources card.
- **Bundled worlds ship their player characters** — Pre-made PCs from a bundled adventure land in the Characters tab, ready to claim.
- **Bundled world media actually installs** — Maps, tokens, handouts and character sheets now reach your device in release builds, not just debug.
- **Entity cross-links in bundled world text** — Names mentioned in a bundled world's descriptions resolve to tappable entity links.
- **Offline SRD package** — The full SRD 5.2.1 content pack is bundled in the app, so it imports with no network connection.
- **Official worlds in the Marketplace** — Bundled adventures now appear as installable cards under Marketplace → Official, downloaded from the official catalog with no account needed.
- **Re-installing never overwrites** — A world or package installed twice lands as `… (Copy)` instead of clobbering the copy you already edited.
- **Fullscreen image viewer** — Tap any entity image for a pan/zoom fullscreen preview.
- **Richer NPC and monster sheets** — New Description, Backstory, Traits & Features, Spellcasting and Equipment & Gear fields for free-text stat blocks.

---

### Characters

#### Class Resources tracker

The character editor has a real **Class Resources** group. Countable class, subclass and feat resources — Rage uses, Bardic Inspiration, Channel Divinity, Focus Points, Sorcery Points — each get a row with remaining and maximum plus tap-to-spend controls. The maximum is always derived from your class, subclass and level, never stored, so a character built in the wizard, one that came from a bundled world, and one received over LAN all show the same rows. Only the spent count is saved with the character.

The group moved above **Spells** in the sheet, since you usually reach for it more often.

#### Font of Magic

When a character has both sorcery points and spell slots, the Class Resources card offers the Font of Magic conversion. It does not appear for characters without spell slots.

#### Race and class chips on imported characters

Characters that arrive from a bundled world carry unresolved species and class references. Their sheet chips now fall back to the name recorded in the reference instead of showing a dash.

---

### Worlds & Content

#### Bundled worlds install their player characters

A bundled adventure's pre-made player characters are now written into the world's Characters tab as unowned entries, so any player at the table can claim one. Re-installing the same world is idempotent — existing characters are not duplicated.

#### Bundled world media now installs correctly

Flutter asset folders are not recursive, so earlier builds shipped only the top-level world manifest. A release build then found no blueprints and no images at all — a problem invisible in desktop debug builds, which fall back to reading files off disk. Every media subfolder is now declared explicitly, and a test fails the build when a world directory is left out. Media extracts into world-specific paths, so two bundled worlds no longer collide.

- If you installed a bundled world with 14.x, re-install it to pick up the missing media and characters.

#### Entity mentions in bundled world text

Bundled world descriptions can reference other entities inline. Mentions are resolved to real entity IDs when the world is converted, so a name that appears in a scene description becomes a link to that NPC, location or item. An unresolvable mention now fails at authoring time rather than shipping as dead text.

#### Official worlds in the Marketplace

Bundled adventures now go through the same publishing pipeline as official packages: they are built into the first-party catalog, uploaded to the official content bucket, and show up as cards under **Marketplace → Official**. Installing one needs no account. The download falls back to the copy shipped inside the app if the catalog is unreachable, so worlds still install fully offline.

Adventure PDFs are not redistributed — where a world has one, the card links to the publisher's own free download and the dialog says so.

The first world through this pipeline is **99 Devils of Uzrah's Palace** (Shadowdark, 1Shot Adventures), live under **Marketplace → Official**. Six more adventures are staged in the repo and will ship as their blueprints are converted: *Army of the Damned*, *Cold Bounty*, *Dark Wicche*, *Final Voyage of Draengr Thar*, *Moon of Thorns* (OSR) and *The Siren's Citadel*.

#### Installing the same content twice

Installing a world or package you already have no longer overwrites it. The new copy comes in as `Name (Copy)`, then `Name (Copy 2)`, matching the naming used by **Copy World** on the Worlds tab.

#### Offline SRD 5.2.1 package

The complete SRD 5.2.1 content package ships as a bundled asset. First-run content import no longer depends on a network round-trip.

---

### Entities & Editors

#### Fullscreen image viewer

Tapping an image on an entity card, in a field editor, or anywhere an asset reference is rendered opens a fullscreen preview with pan and zoom. Previously each surface had its own partial implementation; there is now one viewer everywhere.

#### New free-text fields on NPCs and monsters

Both NPCs and monsters gain **Description**, **Traits & Features**, **Spellcasting** and **Equipment & Gear** markdown fields, alongside the structured relation lists they already had. NPCs also get **Backstory** under Roleplay. Use them for stat blocks and flavor that does not decompose into references.

#### Consistent markdown styling

Markdown now renders through one shared style across entity cards, notification blocks, expandable sections and text areas. Blockquotes are legible in dark mode instead of washing out.

---

### Bug fixes

- **Bundled world images missing in release builds** — Maps, tokens and handouts now ship and install; previously only the world manifest was bundled.
- **Bundled world player characters not appearing** — Pre-made PCs are written to the Characters tab and the list refreshes after installation instead of needing an app restart.
- **Class resources invisible on the sheet** — Level-up wrote resource pools to a field nothing read, so they never rendered. Capacity is now derived from the resolver and always shows.
- **Blank race and class chips on bundled characters** — Chips show the referenced name when the reference has not been resolved to a local entity.
- **Official worlds missing from the catalog** — The catalog manifest reader dropped every non-package entry, so published worlds never reached the Marketplace.
- **Dark-mode blockquotes** — Markdown blockquotes no longer render near-invisible on dark backgrounds.

---

### Deprecations & removals

- **`class_resources` proficiency table on player characters** — Removed. It was never populated and the editor hid it; the derived Class Resources tracker replaces it.

---

### Upgrade notes

- **App version bump:** `14.4.0` → `15.0.0`.
- **In-app migrations:** None. Built-in schemas regenerate on launch to pick up the new NPC and monster fields; existing entity data is untouched.
- **Bundled worlds installed on 14.x:** Re-install from Admin → Bundled Worlds to get the media and player characters that earlier release builds silently skipped.
- **Class resource maximums are no longer stored:** They are recomputed from class, subclass and level on every open. Spent counts carry over; any hand-edited maximum from a previous version is ignored.
- **App size:** The bundled SRD package and world media increase the install size. This buys offline first-run content.

---

### Known issues

The full, continuously updated list lives in [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md). Open at the time of this release:

- **Deleting a world bricks its characters** — A character claimed from an installed world can no longer be opened once that world is deleted. Characters should survive world deletion and only lose their world link.
- **Signed-out users can get stuck on a claimed character** — Without an account, a character owned from a deleted world can be neither released nor opened.
- **Portraits are not carried over when you create an account** — Characters created before signing up lose their portrait images after the account is created; re-attach the image manually.
- **Bundled world references stay soft** — Species and class references on imported player characters are not linked to local entities; sheets display the recorded name rather than a live link.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v14.4.0 — Marketplace Official Filter, Content Rating, Battle Map Polish (Beta)

**Release date:** August 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v14.4.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Marketplace listings now support an official filter and 18+ content rating, making it easier to find curated content and avoid surprises. On the battle map side, strokes, measurement lines, and clear buttons now render correctly regardless of which layer you're working on.

---

### Highlights

- **Official filter on Marketplace** — Filter listings to show only officially published content.
- **18+ content rating** — Marketplace listings can now be flagged as mature content.
- **Layer-aware battle map rendering** — Strokes, measurement lines, and clear buttons now respect the active layer, fixing visual artifacts when switching layers.

---

### Marketplace

#### Official filter
A new toggle on the Marketplace browse screen lets you filter for officially published content only. This makes it faster to find curated, high-quality packs without wading through community submissions.

#### 18+ content rating
Listings can now carry an 18+ content rating. Mature content is visually marked in the browse and detail screens so you can make informed choices before installing.

---

### Battle Map

#### Layer-aware rendering for strokes, measurements, and clear buttons
Strokes, measurement lines, and clear buttons were previously drawn on a fixed layer, causing them to appear behind or in front of content incorrectly. They now render on the correct layer relative to your current editing context, fixing visual glitches when switching between map layers.

---

### Bug fixes

- **Battle map strokes** — Stroke lines no longer disappear behind map content when drawing on upper layers.
- **Measurement lines** — Measurement overlays now render on the correct layer instead of being hidden behind tokens.
- **Clear buttons** — Clear/reset buttons are now visible and clickable regardless of the active layer.

---

### Upgrade notes

- **App version bump:** `14.3.0` → `14.4.0`.
- **In-app migrations:** None. No schema changes.

---

### Known issues

- **Custom content editors (full WYSIWYG)** — Still deferred; JSON editing remains the workaround for schemas and templates.
- **Remaining SRD effect gaps** — Drow 120ft superior darkvision still needs resolver wiring; Tier-4 combat-tracker-dependent effects remain unimplemented.
- **Online play is experimental** — Expect occasional desync; report cases via Settings → Report a bug.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v14.3.0 — Account Deletion, Password Reset, Cross-World Import (Beta)

**Release date:** August 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v14.3.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

You can now delete your account and all associated data directly from Settings. When you do, your local worlds, characters, and packages stay on your device as a guest — only the cloud account and remote data are removed. Password reset via email is also in, and you can import characters across worlds and create free templates. A security audit of the deletion flow fixed several edge cases around ownership checks, storage pagination, and reauthentication.

---

### Highlights

- **Self-service account deletion** — Delete your account and all cloud data from a single button in Settings, with a confirmation dialog and password reauthentication.
- **Local data survives account deletion** — Your worlds, characters, and packages remain on your device as a guest after account deletion.
- **Password reset** — Reset your password via email verification; the flow works for both email/password and OAuth-linked accounts.
- **Cross-world character import** — Import characters from one world into another.
- **Free template creation** — Create character templates without needing a paid plan.

---

### Account & Security

#### Self-service account and data deletion

A new **Delete Account** button sits at the bottom of the Settings tab (only visible when logged in). Tapping it opens a confirmation dialog that requires typing your email address and, for password-based accounts, re-entering your password. The deletion proceeds in order: Supabase Storage objects, R2 objects via worker, `delete_my_account()` RPC, then sign-out and local data demotion.

#### Local data preserved after deletion

When your account is deleted, your local `users/{uid}` tree is not destroyed — it is moved to the guest root. You can continue using the app as a guest with all your worlds, characters, and packages intact on that device. The account slot becomes available for re-registration.

#### Password reset

A **Forgot Password?** link on the login screen sends a verification email. The reset flow works for both email/password accounts and OAuth-linked accounts (where email entry is the sole gate).

---

### Characters

#### Cross-world character import

You can now import a character from one world into another. The character is copied with its stats, equipment, and notes — the original remains untouched in its source world.

#### Free template creation

Character templates can now be created without a paid plan, making it easier to share builds with your group.

---

### Bug fixes

- **Account deletion ownership** — `delete_my_account()` no longer deletes world characters belonging to other DMs; uses the same claim/release state machine as kick/leave.
- **Storage purge pagination** — The storage scan now pages through all objects instead of stopping at 100, preventing orphaned cloud data for users with large media libraries.
- **Reauthentication requirement** — Account deletion now requires fresh password verification for password-based accounts, preventing abuse from stolen sessions.
- **Local media paths after deletion** — Guest media paths are now correctly remapped to the guest root instead of using absolute paths.

---

### Upgrade notes

- **App version bump:** `14.2.0` → `14.3.0`.
- **In-app migrations:** None. No schema changes.
- **Cloud migrations:** 083–085 (account deletion RPC, cascade fixes, marketplace cleanup). Required for online features; purely local usage unaffected.

---

### Known issues

- **Custom content editors (full WYSIWYG)** — Still deferred; JSON editing remains the workaround for schemas and templates.
- **Remaining SRD effect gaps** — Drow 120ft superior darkvision still needs resolver wiring; Tier-4 combat-tracker-dependent effects remain unimplemented.
- **Online play is experimental** — Expect occasional desync; report cases via Settings → Report a bug.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v14.2.0 — Vertical Era Bar, World Map Pinning, Battle Map Fixes, Performance (Beta)

**Release date:** August 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v14.2.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

The era bar on the world map is now vertical and collapsible, every Tier 1 and Tier 2 category can be pinned to the world map, relation chips on entity cards actually navigate to the linked entity, and copying a package no longer destroys the original. The battle map token size slider finally scales all tokens, trackpad scroll triggers zoom on all map surfaces, and the entity selector dialog is keyboard-friendly. Performance work under the hood — database index, provider restructuring, character editor caching, hub list virtualization — makes large worlds snappier. No migrations needed.

---

### Highlights

- **Vertical era bar** — The era bar on the world map is now a collapsible vertical sidebar with full waypoint labels and scroll support.
- **All Tier 1/2 categories pinnable on world map** — Pin any Tier 1 or Tier 2 entity category (spells, items, feats, etc.) to the world map, not just the original subset.
- **Relation chips navigate to entities** — Tapping a relation chip on an entity card opens the linked entity instead of doing nothing.
- **Token size slider scales all tokens** — The battle map token size slider now correctly scales every token; the old formula cancelled out the variable so only manually resized tokens responded.
- **Trackpad zoom on all maps** — Touchpad two-finger scroll now triggers zoom (not pan) on the battle map, world map, and mind map.
- **Entity selector dialog keyboard support** — The search field auto-focuses on open, and pressing Enter confirms a multi-select selection.
- **Package copy no longer destroys the source** — Copying a package no longer overwrites the original's entities via PK collision.
- **Import dialog simplified** — Compat warnings moved to an expandable section; the header is less crowded on mobile.
- **Performance improvements** — Database index on world name, provider restructuring, character editor caching, hub character list virtualization, and main screen entity selection moved to `ValueNotifier`.

---

### World Map: vertical era bar

**Before (v14.1.2):** the era bar was horizontal, fixed at the top of the map, with single-letter initials and no way to collapse it.

**After (v14.2.0):** the era bar is a fixed-width vertical sidebar (200 px) with full waypoint labels, a toggle button to show/hide it, and scroll support when content overflows. It starts at the top and ends at the bottom with waypoints between segments.

---

### World Map: pinnable categories

Every Tier 1 and Tier 2 entity category is now pinnable on the world map. Previously only a hardcoded subset could be pinned. The pin category dropdown now computes from the actual pins on the map, and legacy `pinType` values are normalized to category slugs on init. Entity picker also includes SRD built-in entities so you can pin them directly.

---

### Entity cards: relation chips open linked cards

Relation chips, spell lists, structured list rows, and markdown references on entity cards now navigate to the linked entity. Before, tapping a relation chip did nothing. The chip is now wrapped with `EntityLink` so it opens the target card in a new tab.

---

### Battle map: token size slider and trackpad zoom

#### Token size slider

**Before (v14.1.2):** the default token size multiplier was computed as `cells × gridSize / tokenSize`, which cancelled out the `tokenSize` variable — the slider had no visible effect on non-overridden tokens.

**After (v14.2.0):** the multiplier is the creature's cell span directly, so `rendered px = tokenSize × cells` responds to the slider. Manually resized tokens still override.

#### Trackpad zoom

**Before (v14.1.2):** the `GestureDetector` on the battle map, world map, and mind map consumed trackpad two-finger scroll as a pan/drag gesture, so desktop trackpad users could not zoom.

**After (v14.2.0):** `supportedDevices` excludes `PointerDeviceKind.trackpad`, letting scroll events fall through to the `Listener`'s `onPointerSignal` for zoom on all three surfaces.

---

### Entity selector dialog

The entity selector dialog now auto-focuses the search field on open. In multi-select mode, pressing Enter confirms the selection and closes the dialog (same as tapping the checkmark).

---

### Bug fixes

- **Package copy overwrote source entities** — `copy()` loaded source entities and wrote them via `insertOnConflictUpdate`; identical IDs collided with the source package's rows, effectively stealing all entities from the original. Now remaps every entity to a fresh UUID and rewrites hard refs inside attributes. The bug was masked by `SrdCorePackageBootstrap` re-seeding the empty SRD pack on restart.
- **Import dialog too crowded on mobile** — The inline compat icon and label in the header row caused overflow on narrow screens. Compat warnings are now in an expandable section below the header.
- **Relation chips didn't navigate** — Tapping a relation chip on an entity card did nothing. Now wrapped with `EntityLink` to open the target.
- **Token size slider did nothing** — The default multiplier formula cancelled out `tokenSize`, making the toolbar slider ineffective for non-overridden tokens. Now returns the creature's cell span directly so `pixelSize = tokenSize × cells` responds to the slider.
- **Location map pins could not resolve fallback images** — `_ImageFieldWidget` stores image fields as a `List` even for non-list fields, but the location map resolver only handled `String`. All three resolve functions (`_resolveLocationMapImage`, `_resolveLocationMapRef`, screen-level fallback) now handle both shapes. Pin preview cards also watch `entityProvider` so they rebuild on entity edits.
- **Trackpad scroll did not zoom maps** — The `GestureDetector` consumed trackpad two-finger scroll as pan/drag. Excluding trackpad from `supportedDevices` on battle map, world map, and mind map lets scroll fall through to zoom.

---

### Smaller improvements

- **Performance — database** — Index on `worlds.name` for faster lookups across 12 call sites; `getByName` now uses the index with `limit(1)`.
- **Performance — campaign provider** — `loadMetadata` reads only the metadata blob (cover / description / tags) without loading entity rows or synthesizing the built-in SRD pack, eliminating the biggest freeze on the hub worlds list.
- **Performance — character editor** — Build-pass caches for the entities map and pending choices avoid re-parsing and re-allocating a 7K-entry `CombinedMapView` on every field tile; own-save echoes adopt the timestamp without triggering a full rebuild.
- **Performance — hub characters list** — Replaced `SingleChildScrollView` + `Column` + `ListView(shrinkWrap: true)` with `CustomScrollView` + slivers so only visible rows are built; `entityProvider` watch reduced to length-only to stop keyboard edits from rebuilding the entire list tree.
- **Performance — main screen** — Entity selection management moved from `setState` to `ValueNotifier` for cheaper rebuilds.
- **l10n** — New import dialog compat strings in all four languages (EN · TR · DE · FR).

---

### Upgrade notes

- **App version bump:** `14.1.2` → `14.2.0`.
- **Local DB:** schema v12, unchanged. The new index is created by `beforeOpen` DDL on first launch (idempotent). No client migration.
- **No cloud migrations.**

---

### Known issues

- Carry-over from v14.1.2: Local Sync does not propagate deletions or renames (tombstones are the planned fix — this release adds rename sync but deletions are still one-way); Local Sync is not encrypted; soundpad content does not sync over LAN; raising a character's class level by hand skips the spell-slot grid; same-second edits do not transfer; first-party packs still ship duplicate content; package art is not bundled yet.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v14.1.2 — Mobile Import Fix, Guest Promotion Dedup, Edit Mode Icons (Beta)

**Release date:** August 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v14.1.2) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Patch release fixing two bugs introduced in earlier versions and a small UI polish item. The import package dialog no longer overflows on mobile devices, and guest-to-account promotion no longer creates duplicate SRD packages. The edit mode toggle icons have been swapped so entering edit mode shows a pencil and exiting shows an eye. No migrations needed.

---

### Highlights

- **Import package dialog fixed on mobile** — The import package dialog no longer overflows on narrow screens.
- **Guest promotion no longer creates duplicate SRD packages** — Converting a guest account to a full account no longer duplicates SRD packages that already exist.
- **Edit mode toggle icons swapped** — Entering edit mode now shows a pencil icon; exiting shows an eye icon.

---

### Bug fixes

- **Import package dialog text overflow on mobile** — The dialog layout was causing text overflow on narrow screens. Now wraps correctly. Fixes regression from earlier dialog redesign.
- **Guest promotion created duplicate SRD packages** — When promoting a guest account to a full account, INSERT OR IGNORE only checked the primary key, not the name. Different UUIDs for the same SRD package created duplicates. Now pre-computes name conflicts and excludes them during merge.

---

### Smaller improvements

- **Edit mode toggle** — Swapped icons: pencil enters edit mode, eye exits. More intuitive visual feedback.

---

### Upgrade notes

- **App version bump:** `14.1.1` → `14.1.2`.
- **Local DB:** schema v12, unchanged. No client migration.
- **No cloud migrations.**

---

### Known issues

- Carry-over from v14.1.1: Local Sync does not propagate deletions or renames (tombstones are the planned fix — this release adds rename sync but deletions are still one-way); Local Sync is not encrypted; soundpad content does not sync over LAN; raising a character's class level by hand skips the spell-slot grid; same-second edits do not transfer; first-party packs still ship duplicate content; package art is not bundled yet.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v14.1.1 — LAN Sync Fix, Settings Dialog Fix, Package Dedup, Auth Page Redesign (Beta)

**Release date:** August 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v14.1.1) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Patch release fixing two issues introduced in v14.1.0 and adding two quality improvements. Worlds synced over LAN now show their cover image in the hub without needing to open Settings first, and the settings dialog stays open after Save so you can continue editing instead of re-opening it. Duplicate package entries are now cleaned up on launch, and a unique index prevents them from accumulating again. The authentication success page has been redesigned with a warmer, parchment-inspired aesthetic. No cloud migrations needed.

---

### Highlights

- **LAN-synced worlds now show cover images** — Worlds synced over LAN no longer need a Settings open to display their cover thumbnail on the Worlds tab.
- **Settings dialog stays open after Save** — Save now keeps the dialog open; only Cancel closes it. A success snackbar confirms the save.
- **Rename updates metadata live** — Renaming a world or package updates the active provider state so subsequent saves use the new name instead of failing.
- **Duplicate package cleanup** — A one-time migration deduplicates package rows (keeping the one with more entities), and a UNIQUE index on `packages.name` prevents future duplicates.
- **Authentication page redesigned** — The auth success page now uses a warmer, parchment-inspired color palette with Marcellus and Lora fonts, replacing the cold dark theme.

---

### Bug fixes

- **LAN-synced worlds showed no cover thumbnail** — `campaignMetadataProvider` cache wasn't invalidated after LAN sync, so the Worlds tab showed no cover image until Settings was opened. Now invalidated automatically. Fixes #88.
- **Settings dialog closed after Save** — Save now keeps the dialog open for continued editing; only Cancel closes. All three hub tabs (world, package, character) show a success snackbar. Fixes #89.
- **Duplicate package entries could accumulate** — Interrupted re-seeds or race conditions could create multiple package rows with the same name; the row with fewer entities is now removed on launch, and a UNIQUE index prevents future duplicates.

---

### Smaller improvements

- **Authentication page** — Redesigned with a warmer, parchment-inspired aesthetic (Marcellus & Lora fonts, candle glow, paper grain texture) replacing the cold dark palette.

---

### Upgrade notes

- **App version bump:** `14.1.0` → `14.1.1`.
- **Local DB:** schema v12, unchanged. No client migration.
- **No cloud migrations.**

---

### Known issues

- Carry-over from v14.1.0: Local Sync does not propagate deletions or renames (tombstones are the planned fix — this release adds rename sync but deletions are still one-way); Local Sync is not encrypted; soundpad content does not sync over LAN; raising a character's class level by hand skips the spell-slot grid; same-second edits do not transfer; first-party packs still ship duplicate content; package art is not bundled yet.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v14.1.0 — Copy & Rename, LAN Rename Sync (Beta)

**Release date:** August 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v14.1.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Patch release with three user-facing features and several quality-of-life fixes. You can now **copy and rename** worlds, packages, and characters straight from the hub — and renames travel across devices over LAN sync. The database category picker is sorted by tier, external hyperlinks in entity cards finally open, and the era timeline stops collapsing on mobile. No migrations needed.

---

### Highlights

- **Copy worlds, packages, and characters** — A copy button on each hub tab duplicates a world (with its media tree), package, or character in one tap.
- **Rename worlds, packages, and characters** — Rename via the settings panel on worlds and packages, or directly on characters; renames sync across devices over LAN.
- **Database category picker sorted by tier** — The add-to-database category list is now sorted alphabetically within each tier, with colored tier dots.
- **External hyperlinks in entity cards** — External URLs in markdown and entity data now open via the system browser.
- **Era timeline scrollable on mobile** — The era timeline no longer collapses on narrow screens; it scrolls horizontally.

---

### Hub: copy & rename

#### Copy worlds, packages, characters

Each hub tab (Worlds, Packages, Characters) gains a **Copy** button next to each item. Tapping it duplicates the item with a "Copy of …" prefix — the world's media tree is cloned on disk, packages are deep-copied, and characters get a full entity clone.

#### Rename worlds, packages, characters

Worlds and packages gain a **Rename** option in their settings panel. Characters can be renamed directly from the hub. The rename writes a `renamed_at` timestamp so that LAN sync picks it up and applies it on peer devices (Last-Writer-Wins).

---

### LAN sync: rename propagation

Renaming a world, package, or character on one device now propagates to paired devices the next time you sync. The rename carries a `renamed_at` timestamp; the peer applies whichever rename is newer (DB + directory rename on disk). This closes the long-standing limitation where only content additions and updates synced, while renames stayed local.

---

### Database category picker

The "Add to Database" category picker replaces the dropdown with a tier-based list sorted alphabetically within each tier. Colored tier dots help you scan at a glance. On mobile, tiers stack vertically for easier scrolling.

---

### Smaller improvements

- **Hub header** — SaveSyncIndicator removed from the hub header for a cleaner look.
- **Admin panel** — User list is now sortable; a new "Active (30d)" stat tile shows recently active users.
- **l10n** — New keys for copy/rename in all four languages (EN · TR · DE · FR).

---

### Bug fixes

- **External hyperlinks in entity data were silently ignored** — Tapping an https:// link in entity markdown did nothing; it now opens in the system browser. Fixes #87.
- **Era timeline collapsed on narrow screens** — The era timeline bar could not scroll horizontally on mobile, causing layout issues. Now scrollable. Fixes #85.
- **World characters without ownerId couldn't be added to encounters** — Characters created without an owner were blocked from the encounter editor; the check is relaxed. Fixes #86.

---

### Upgrade notes

- **App version bump:** `14.0.0` → `14.1.0`.
- **Local DB:** schema v12, unchanged. No client migration.
- **No cloud migrations.**

---

### Known issues

- Carry-over from v14.0.0: Local Sync does not propagate deletions or renames (tombstones are the planned fix — this release adds rename sync but deletions are still one-way); Local Sync is not encrypted; soundpad content does not sync over LAN; raising a character's class level by hand skips the spell-slot grid; same-second edits do not transfer; first-party packs still ship duplicate content; package art is not bundled yet.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v14.0.0 — Stable, Local-First, No More Cloud Sync

**Release date:** August 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v14.0.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

The beta program is over and cloud sync is gone. This release makes three things permanent: **your content lives on your device**, **LAN sync is how it moves**, and **every feature is available to everyone from day one** — no waiting list, no slot counter, no account required for offline use. Online play still works, but players now receive only what the DM actively shares, not the entire world.

> **Heads-up for everyone:** Cloud backups are deleted. Worlds, characters and packages are no longer copied to the cloud. **Anything that existed only in the cloud and not on a device will be lost.** If you relied on cloud backup to move content between devices, open the app on the device that has the content first, then use LAN sync to bring it across. Self-hosted deployments must apply migrations 076–082 before upgrading.

---

### Highlights

- **Beta program removed** — everyone gets everything, no account needed for offline use.
- **Cloud sync removed** — worlds, characters and packages stay on your device; LAN sync is the only way to move them.
- **Online play shares only what you share** — players receive shared cards, battle maps, and their own character sheet; everything else stays on the DM's machine.
- **Marketplace is open to everyone** — browse listings and install official content without signing in.
- **No-account LAN sync** — pair devices over Wi-Fi and sync without an account.
- **New adventure: "99 Devils of Uzrah's Palace Shadowdark"** — full Shadowdark module with characters, maps, handouts, and tokens.

---

### The beta program is over

The 90-slot, admin-approved beta is closed. There is no waiting list, no request form, no slot counter. Download the app and every feature is available, with or without an account.

An account is now required for exactly three things:
- **Playing online** with other people
- **Publishing** to the marketplace
- **Downloading other users' content**

Browsing the marketplace and installing official content need no account at all.

---

### Cloud sync removed

Your worlds, characters and packages live on your device. Moving them to another device is LAN sync: pair once over your local network (QR code or IP + PIN), then sync with one tap. Nothing passes through a server.

Removed with it: cloud backups, "Make Online" for packages, the sync queue and its status indicators, the pull-to-refresh cloud fetch on the hub tabs, and the cloud storage usage bar in the save/sync dialog.

---

### Online play now broadcasts what you share, not your whole world

Previously, a player who joined your world downloaded **the entire world** — every NPC, every map, every session note — and the app simply hid the parts they weren't supposed to see. The data was on their device the whole time.

Now nothing is sent until you share it. Players receive:
- **What you put on the shared screen** — battle maps, images, entity cards, PDFs — live as you place it
- **The cards you hand them** — a shared card now carries its own content (`payload_json`), so it arrives complete
- **Their own character sheet**, synced with you both ways
- Packages you share into the world

Everything else — your prep, your notes, your unshared NPCs, your maps — stays on your machine. Joining a world now starts empty and fills in as you share.

---

### Marketplace is open to everyone

Browse listings and install official content without signing in. Sign in when you want to download something another user made, or publish something of your own.

---

### Smaller improvements

- **Schema** — builtin D&D 5e schema updated to v2.8.0 with new Tier-2 categories and a documented player-character field contract.
- **Content** — new character and world blueprints, scenes and quests for "99 Devils of Uzrah's Palace Shadowdark".
- **Offline debug logs** — improved diagnostic output when running without a backend.
- **l10n** — 80+ new keys for no-account mode, guest marketplace access, LAN sync without account, and cloud sync removal, in all four languages (EN · TR · DE · FR).

---

### Bug fixes

- **Unpublish guard cleanup** — fixed edge case where unpublishing a listing left stale state.
- **Save/sync dialog** — removed orphaned cloud storage usage bar that displayed after cloud sync was removed.
- **Manifest cover images** — dungeon adventure manifest now correctly includes cover image path.

---

### Deprecations & removals

- **Cloud sync engine** — `SyncEngine`, `WorldReconciler`, `CloudCatchupService`, `SyncTelemetry`, `PendingWriteBuffer` cloud push path, and `sync_outbox` / `personal_packages` / `cloud_backups` tables are all removed. Local Drift is the sole source of truth.
- **Cloud backups** — `CloudBackupRepository`, `CloudBackupProvider`, `CloudRemoteCheckProvider` removed. No cloud copy of your data exists anymore.
- **Beta program** — `BetaProvider`, `BetaEnterGate`, `BetaEnterMergeService`, `BetaExitCleanupService`, `BetaExitPreserveService`, `BetaLossGate`, `admin_beta_requests` table, and all related RPCs (`request_beta`, `join_beta`, `leave_beta`, `is_beta_active`, etc.) removed.
- **"Make Online" for packages** — `PackageRepository` cloud push removed; personal online sync for packages no longer exists.
- **Manual backup** — `ManualBackupProvider` removed.
- **Outbox status** — `OutboxStatusProvider` removed.
- **Personal sync** — `PersonalSyncService`, `PersonalSyncProvider`, `PersonalMirrorApplier`, `personal_packages` / `personal_package_entities` tables removed.
- **Battlemap marks protocol** — `BattlemapMarksProtocol` (collab attempt that never shipped) removed.
- **Cloudflare Worker** — `beta_purge_with_cleanup` edge function removed.

---

### Upgrade notes

- **App version bump:** `13.1.0` → `14.0.0`.
- **Status change:** beta → stable.
- **Local DB:** schema v12, unchanged. `sync_outbox`, `personal_packages`, and `cloud_backups` tables are dropped by `beforeOpen` DDL on first launch (idempotent).
- **Cloud migrations (deploy together):**
  - `076` — removes beta program (RPCs, tables, policies, triggers, cron jobs).
  - `077` — drops cloud sync (mirror tables, `publish_world` overloads, `campaign-backups` bucket, `worlds.state_json` column).
  - `078` — adds `payload_json` to `entity_shares` so shared cards carry their own body.
  - `079` — grants `anon` SELECT on `marketplace_listings` and four `profiles` columns for guest browsing.
  - `080` — fixes `user_heartbeat(TEXT, TEXT)` overload (was crashing on deleted `beta_participants`); drops unused `get_user_storage_used`.
  - `081` — revokes blanket `anon` grants on all tables, re-grants only marketplace browsing surface.
  - `082` — reseals `anon` EXECUTE on all `SECURITY DEFINER` functions; prevents future functions from leaking to anon by default.
- **Self-hosted deployments:** apply migrations 076–082 via Supabase Dashboard → SQL Editor before upgrading the client. They must run in order.
- **Existing worlds and characters are unaffected** — all data stays in local Drift; nothing is rewritten.

---

### Known issues

- **Local Sync does not propagate deletions or renames** — Deliberate for now. A card deleted on one device returns if the other still has it. Tombstones are the planned fix.
- **Local Sync is not encrypted** — Requests are signed with the pairing secret and restricted to private addresses, but bodies are plaintext on the LAN.
- **Soundpad content does not sync over LAN** — Sound libraries live outside the synced data root and can run to gigabytes; soundpacks are downloadable from the catalog on each device instead.
- **Raising a character's class level by hand skips the slot grid** — Slots are written by the wizard and the level-up dialog; editing `class_levels` directly leaves the previous grid in place.
- **Same-second edits do not transfer** — Local Sync's world timestamps have one-second resolution; two devices editing the same world within the same second are treated as equal.
- **First-party packs still ship duplicate content** — Package links exist but the official packs do not use them yet.
- **Package art is not bundled yet** — The generation pipeline exists but default content still renders as text.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v13.1.0 — HP Dice Roller, Entity Deletion Fix, Linux Projection Fix (Beta)

**Release date:** August 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v13.1.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Patch release, and the theme is **combat tracker polish and platform stability**. The encounter HP editor now has a dice button that rolls a creature's HP dice spec (e.g. 2d8+2) and fills both HP and Max HP in one tap. Deleting an entity from the database now closes its tab instead of leaving an empty "Entity not found" page. The mind map's invisible arrowheads are gone — edges now end as clean bezier curves. Stopping a Second Screen projection on Linux no longer crashes the app: the sub-window is hidden and re-shown on the next activate instead of being destroyed. No migrations needed.

---

### Highlights

- **HP dice roller in the encounter editor** — The HP cell now opens a two-field editor (HP + Max HP). A dice button next to Max HP rolls the creature's `hp_dice` spec and fills both fields, so saving sets max HP to the roll and equalizes HP with it (bar fills).
- **Entity deletion closes its tab** — Deleting an entity from the database screen now closes its open tab instead of leaving a blank "Entity not found" page.
- **Mind map arrowheads removed** — Invisible arrowheads drawn behind node fills are gone; edges now end as clean bezier curves at the target center.
- **Linux projection crash fixed** — Stopping a Second Screen projection no longer crashes the app on Linux. The sub-window is hidden on close and re-shown on the next activate.

---

### Combat tracker

#### HP dice roller

**Before (v13.0.1):** the HP cell in the encounter editor showed the current value; rolling a creature's HP dice required a separate manual step.

**After (v13.1.1):** tapping the HP cell opens a two-field editor (HP + Max HP). A dice button next to Max HP rolls the creature's `hp_dice` spec (resolves from the snapshot or the source entity) and fills both fields with the result. Saving sets max HP to the roll and equalizes HP with it.

---

### Bug fixes

- **Entity deletion left an empty tab** — Deleting an entity from the database screen left a blank "Entity not found" page; the tab is now closed automatically. Resolves #79.
- **Mind map edges had invisible arrowheads** — Arrows were drawn at target node centers, hidden behind the node fill; removed entirely so edges end as plain bezier curves. Fixes #81.
- **Linux projection crashed the app** — Stopping a Second Screen projection on Linux crashed because the desktop_multi_window plugin destroyed the sub-window through FlutterEngineRemoveView, which the embedder rejects and segfaults during GL teardown. The plugin is now vendored under `packages/desktop_multi_window` with a patch that hides the window on delete-event and disconnects the engine's own delete-event handler. Fixes #82.

---

### Smaller improvements

- **Theme cleanup** — Unused neon, scroll, goldenrod and vapor palettes removed.
- **Art generation** — New art jobs JSONL file for spell artwork; enhanced prompt generation with deterministic style variations and a grid comparison tool.

---

### Upgrade notes

- **App version bump:** `13.0.1` → `13.1.0`.
- **Local DB:** schema v12, unchanged. No client migration.
- **No cloud migrations.**

---

### Known issues

- Carry-over from v13.0.1: Local Sync does not propagate deletions or renames (tombstones are the planned fix); Local Sync is signed but not encrypted; soundpad content does not sync over LAN; raising a character's class level by hand skips the spell-slot grid; same-second edits do not transfer; first-party packs still ship duplicate content; package art is not bundled yet; feat effect parsing stays conservative; smoother large-grid performance, stat-block token previews, and line-of-sight / dynamic vision are still roadmap items.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v13.0.1 — Combat Tracker Initiative Fixes, Mind Map Right-Click Fixes, Note Titles (Beta)

**Release date:** August 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v13.0.1) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Patch release, and the theme is **the table running without fighting the tool**. Initiative in the combat tracker now behaves the way you expect: combatants join at their flat modifier, "Roll Initiative" rolls fresh every time, and a score you type in the encounter table sticks and re-sorts on the spot. The mind map lets you right-click a connection even inside a workspace, notes can be renamed while you edit them, and clearing a soundpad ambience slot no longer inherits the previous track's volume. Nothing to install by hand — no migrations.

---

### Highlights

- **Initiative joins at the modifier** — A new combatant starts at its flat initiative modifier instead of auto-rolling a d20, and a new **Reset Initiative** action restores the whole table to those modifiers in one tap.
- **Roll Initiative rolls fresh every time** — Re-rolling no longer leaves combatants frozen on a fixed score.
- **Editing initiative sticks** — A score typed in the encounter table now updates and re-sorts immediately, and the inline editor opens blank instead of prefilled with a dice spec.
- **Mind map right-click fixed** — Right-clicking a connection inside a workspace now opens its Delete Connection menu instead of being swallowed by the workspace menu, and connections are easier to grab.
- **Notes can be renamed while editing** — The note edit dialog gains a Title field.
- **Soundpad slots clear cleanly** — Clearing an ambience slot resets it to default instead of keeping the previous track's volume.

---

### Combat tracker

#### Initiative

**Before (v13.0.0):** adding a combatant rolled `1d20 + modifier` automatically; monsters with a flat `initiative_score` sat frozen on that one score no matter how often you re-rolled; typing a new initiative in the encounter table changed neither the value nor the sort order; the inline editor prefilled a dice spec like `+3`; and the mobile card showed that dice spec instead of the rolled value.

**After (v13.0.1):** a fresh combatant joins at its **flat initiative modifier** (no roll), so the DM decides how combat opens — roll with **Roll Initiative** (now re-rolls every combatant each time, no frozen scores) or type a score straight into the table and it updates and re-sorts on the spot. A new **Reset Initiative** menu item (desktop and mobile, under Roll Initiative) restores every combatant to its modifier, undoing a roll in one tap.

### Mind map

#### Right-clicking connections

**Before (v13.0.0):** right-clicking a connection that ran through a workspace's interior opened the workspace menu instead of the connection's menu, so Delete Connection was unreachable there.

**After (v13.0.1):** right-clicking over a connection always opens its menu, even inside a workspace, and the right-click hit radius is widened (24 px) so connections are easy to grab — the visible stroke is unchanged.

---

### Smaller improvements

- **Notes** — The mind map's note edit dialog gains a **Title** field, so you can rename a note while editing its content.
- **Soundpad** — Clearing an ambience slot now resets it to a clean default instead of inheriting the previous track's volume.
- **l10n** — New "Reset Initiative" key added in all four languages (EN · TR · DE · FR).

---

### Bug fixes

- **Editing initiative did nothing** — Typing a new initiative in the encounter table updated neither the value nor the sort order.
- **Monsters never re-rolled initiative** — Combatants with a flat `initiative_score` stayed frozen on one value no matter how often you hit Roll Initiative.
- **Right-clicking a connection inside a workspace did nothing** — The workspace menu swallowed the right-click; the connection's Delete Connection menu is reachable again.
- **Notes couldn't be renamed while editing** — The edit dialog only covered content; it now has a title field too.
- **Ambience slot kept the previous volume** — Clearing a slot inherited the last track's volume; it now resets to default.

---

### Upgrade notes

- **App version bump:** `13.0.0` → `13.0.1`.
- **Local DB:** schema v12, unchanged. No client migration.
- **No cloud migrations.**

---

### Known issues

- Carry-over from v13.0.0: Local Sync does not propagate deletions or renames (tombstones are the planned fix); Local Sync is signed but not encrypted; soundpad content does not sync over LAN; raising a character's class level by hand skips the spell-slot grid; same-second edits do not transfer; first-party packs still ship duplicate content; package art is not bundled yet; feat effect parsing stays conservative; smoother large-grid performance, stat-block token previews, and line-of-sight / dynamic vision are still roadmap items.

---

*Thanks for playing. Roll well.*

*Special thanks to [numerfolt](https://github.com/numerfolt) for the help that went into this release.*

---

## Dungeon Master Tool v13.0.0 — Local Sync, No-Account Mode, PDF Library, Package Links, Pack Content Repair (Beta)

**Release date:** August 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v13.0.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Major release, and the theme is **getting your content where you need it without going through the cloud**. Local Sync moves worlds, packages and characters straight between your own devices over Wi-Fi. The app now has a real no-account mode instead of a compile-time one. Each world gets its own PDF library that the DM can share with the table. Packages can link other packages instead of duplicating them, and the 19 official Open5e packs went through a full content repair pass — thousands of corrected values. Nothing to install by hand: the two in-app content migrations run transparently on first load.

> **Heads-up for self-hosted deployments:** redeploy the Cloudflare Worker before using the PDF library in an online world — sharing a PDF needs the `world_pdf` upload kind (50 MB) and the `application/pdf` MIME allowance. Without the redeploy, local PDF libraries still work; only sharing them with players fails on upload.

> **Heads-up for Local Sync users:** both devices must be signed into the **same account**, and both must have Local Sync open the first time they pair. Local Sync only adds and updates — deleting something on one device does not delete it on the other.

---

### Highlights

- **Local Sync** — Move worlds, packages and characters between your own devices over Wi-Fi, with nothing going online.
- **Continue without an account** — Offline use is now a mode you pick on the landing screen, not a side effect of how the binary was built.
- **PDF Library per world** — PDFs are copied into the world, listed in a Library tab, and shareable with online players on demand.
- **Package Links** — A package can borrow another package's cards instead of shipping a second copy of them.
- **Every ref on a card is a link** — Spells, items and traits inside cards open the card they point at.
- **Spell slot grid on the sheet** — Caster classes get real slots at creation and level-up, with template-authored tables beating the built-in preset.
- **Official pack content repair** — Thousands of corrected and newly filled values across spells, monsters, magic items, backgrounds, feats and subclasses.
- **Images stay put** — Every picked image is copied into the world, so it survives offline, travels with sync, and no longer depends on the cloud copy existing.

---

### Local Sync

#### Pair once, sync with one tap

Open **Local Sync** from the profile menu or the save/sync panel. The panel shows a QR code, a 6-digit PIN and this device's address. On the other device, tap **Add device** and either scan the code or type the address and PIN. Pairing is a one-time handshake that stores a shared secret on both sides; from then on the devices recognise each other and you never see the PIN again. Press **Sync** and every paired device is walked in turn — newer content is pulled, newer local content is pushed, and you get a "N items · M devices" summary at the end. A device that cannot be reached does not stop the run; it is listed when the sync finishes.

Desktop shows the QR code but cannot scan one (camera scanning is Android/iOS/macOS). The address + PIN path works everywhere.

#### What travels, and what deliberately doesn't

A synced world carries everything the cloud backup carries — entities, world schema, encounters, battle map, session notes, mind maps, map data and the PDF library — plus the world's package links and the view you had open (open cards, panel filters, PDF tabs, active sidebar). Window widths, theme, language and volume stay per-device. Media travels two ways: files under the world folder are copied outright, and for images that only exist as cloud references the actual bytes are taken out of the local content cache, so a synced image opens on the other device while offline and signed out.

- **Section-level merge.** If the same world exists on both devices, entities, sessions, map data and each settings block race on their own timestamps — editing combat notes on one device and the mind map on the other no longer means one of them loses everything. On a tie, local wins.
- **Deletions and renames do not propagate.** Only additions and updates cross. A card you deleted on one device comes back if the other device still has it; a locally renamed world keeps its local name and just receives content.
- **The transfer is authenticated, not encrypted.** Every request is signed with the 256-bit pairing secret, only private network addresses are accepted, and a failed pairing attempt is rate-limited without touching pairings that already exist. Body encryption is a later item.
- **Pairings are per account.** A device signed into a different account is refused with a clear message rather than a signature error.

---

### Playing without an account

#### Continue without an account

The landing screen has a second door. Everything that only touches the local database — hub, worlds, characters, packages, templates, bundled content — works with no sign-in at all, and the choice is remembered across launches. Previously the router asked one question ("is there a session?") and bounced every route but the landing screen, so offline use existed only in builds compiled without the backend.

#### Gated surfaces explain themselves

Screens that genuinely need a server no longer disappear or fail silently. The marketplace, cloud backup, online sync and world sharing each show what they are for and offer a **Sign In** button — for example, "Cloud backup copies this item to your account. Local saves keep working without it." Only `/profile` and `/admin` are still hard-redirected, because they render server rows.

#### Signing in brings your offline work with you

Signing in from guest mode promotes the whole offline workspace into the account: the local database (closed cleanly, WAL included), worlds, characters, packages and their media trees. Unowned characters created as a guest are claimed by the account. Once an account has claimed a guest workspace, entering guest mode again starts from an **empty** workspace — the old content lives in the account, not in a shared drawer both can see.

---

### Content & Packages

#### PDF library per world

Every PDF you open from inside a world is copied into that world's folder, so it stays with the world, rides along in cloud backups and moves over Local Sync. The PDF sidebar gains a **Library** tab listing what the world holds, with size and a remove action. Up to 10 PDFs can be open in tabs at the same time; the per-file limit is 50 MB. In an online world the DM shares the library in one action and each player's copy shows the file as "Shared by the DM" with a **Download** button — nothing is force-pushed, so joining a world does not pull 50 MB per book down your connection.

#### Package links

A package can now declare that it borrows another package's content. The two stores stay separate — nothing is copied — but the linked package's cards show up inside the linking package and follow it into every world it is imported into. Open a package, use the **Linked Packages** panel, and pick from what you have installed; cycles are refused with the reason. Deleting a package that others link warns you which ones will stop resolving, and installing a package installs its whole link closure.

- Installing a package into a world now goes through one code path that handles the link closure and remaps references pointing into a linked package.
- First-party packs do **not** use links yet. It was measured: across the whole bundled corpus exactly one card could be linked instead of copied, and declaring it would make five packs pull 2.9 MB of Tome of Beasts at install time. The mechanism ships; the packs stay as they are.

#### Packages tell you when they are out of date

An installed package that came from the official catalog now notices a newer catalog version and offers **Update to v…** on its card.

#### Official pack content repair

The 19 bundled Open5e packs were read end to end against a pinned source snapshot, and every defect found was fixed at the mapper that caused it. Highlights of what actually changed on the cards:

- **Spells** — 164 corrected values on 140 cards. "Permanent" durations stop becoming "Until Dispelled", ranges like "2–12 hours" stop being read as "12 Hours", "1 year" now carries 365 days, 58 fabricated `Material Cost: 0` lines are gone and 39 real component prices were recovered from the text, and self-area spells recover their radius.
- **Monsters** — Truncated stat-block text is recovered from the older source revision, mangled character escapes are cleaned, 114 legendary actions that were also published as at-will actions are de-duplicated, rows whose rule text had been stuffed into the name are recovered, and claims the source never made (`is_attack` on 681 rows) are no longer written. Resistance, immunity and language qualifier sentences now ship beside the lists they qualify.
- **Backgrounds & feats** — Over-granting stops: 30 backgrounds no longer hand out 62 skill proficiencies the source offered as a *choice*. "+1 to X and one other ability" now writes a fixed ability beside a free pick instead of offering all six. Backgrounds can grant languages, subclasses can declare their caster kind (third-casters finally get slots), and 24 subclass spell tables became real references instead of prose.
- **Magic items** — `base_item_ref` went from 0% to 36% (379 items) by reading the structured base-item columns nobody was reading.
- **Names & identity** — 19 cards whose names differed from a built-in card only by spacing or punctuation now resolve to the same card, and a 2024-rules subclass hiding inside a 2014-labelled pack is now distinguishable on its card.
- **Built-in SRD pack (v1.1.0)** — Saving-throw and skill rows for 252 of the 345 built-in creature cards, transcribed from the CC-BY SRD 5.2.1 PDF, plus the class spellcasting tables that feed the new slot grid.

---

### Characters & cards

#### Spell slots reach the sheet

All eight built-in caster classes (full, pact and half) now produce a spell-slot grid, written at character creation and at each level-up. The grid stays a stored, hand-editable field on the sheet, and a template that authors its own `spell_slots_by_level` table wins over the built-in preset — which matters immediately, since the authored half-caster table gives Paladin and Ranger a slot at level 1 where the preset gave them none.

#### Every reference on a card is a link

Relation chips, spell lists, structured list rows and markdown references all open the card they point at, from both the world screen and the package screen. A reference into a pack you do not have installed stays plain text on purpose — the underline appears only where the tap will land, so no link opens an empty dialog.

---

### Media

#### Images are always kept locally

Every image you pick — battle maps, world maps, mind map images, entity images, world/package/character covers, character portraits, entity file and PDF fields — is copied into your data folder, whether or not the cloud upload succeeds, and the upload is made from that copy. Raw picker paths (`.../Downloads/map.png`) are never stored. The practical effect: an image keeps rendering when you are offline, when the cloud object has been swept, and after it moves to another device over Local Sync. Old worlds are repaired once, on load.

The cost of keeping a local copy is duplicated bytes, so removal paths now clean up after themselves: an unused-media sweep runs when a world opens and closes, deleting files under the world's `media/` and `files/` folders that nothing references any more. Snapshots in the trash count as references, and files written in the last 10 minutes are left alone.

---

### Smaller improvements

- **Soundpad** — The sidebar, tab and toggles are consistently called "Soundpad" everywhere; some surfaces still said "Soundmap".
- **Profile menu** — Rebuilt around one authentication check, so the menu shows exactly the items that apply to your state (signed in, guest, or no backend at all) instead of dead entries.
- **PDF tabs** — Up to 10 PDFs open at once, with a message instead of a silent no-op when you hit the limit.
- **l10n** — 80 new keys for Local Sync, the PDF library, package links, account gating and the offline landing option, translated in all four languages (EN · TR · DE · FR).

---

### Bug fixes

- **Maps and sessions came back empty after a restore** — Restoring a world (from cloud backup or Local Sync) onto a device that already had that world silently dropped the incoming map data and session list, because the save path only wrote the settings blob while the load path preferred the dedicated rows. Both halves now agree. This affected every world whose map or sessions had ever been used.
- **Combat log entries disappeared** — Manually added combat log lines were kept in memory only and were lost on the next reload.
- **Species cards with senses crashed the renderer** — Opening a card carrying a granted sense (every Dragonborn / Elf / Dwarf, and any pack species with darkvision) threw while rendering. The same fix restores resource-pool and spell references that had been silently rendering as "—".
- **Packaged feats never applied their ability score increase** — 23 feats with an ASI raised nothing, because the resolver read only one of the three shapes an ability reference can take.
- **The wizard and the sheet disagreed about which card won** — When a package and the built-in pack shipped the same name, the character wizard resolved the built-in card while the sheet resolved the package card. All three code paths now follow one rule: the package you chose wins.
- **Links did nothing on the package screen** — Tapping a reference inside a package's cards was inert, and packaged spells with cross-pack references never appeared in spell lists at all.
- **Subclass grants were missing wholesale** — 101 subclasses granted nothing because a source file was never opened during the pack build.
- **Drow and Derro got no darkvision** — Superior Darkvision was matched by exact name, so species that spell it differently were skipped; ranges are now read from the trait's own text.
- **Startup crash on the built-in pack** — A pack whose level-keyed maps had integer keys crashed the SRD bootstrap at launch.
- **Character card chips showed "—"** — Characters built with a non-built-in package showed empty stat chips on four surfaces, because those surfaces built their own entity map and left the character's own packages out of it.
- **159 invented gear entries are gone** — The importer was fabricating empty `adventuring-gear` cards for every token in a background's equipment prose just so a reference would resolve.

---

### Deprecations & removals

- **The rule-effect DSLs (`rule_effects`, feat `effects`, `granted_modifiers`) are retired** — The engine no longer interprets them. Existing content is converted on load and on package install; anything with no mechanical home becomes a readable `mechanical_notes` line rather than being dropped.
- **`auto_granted_by` is retired** — The edge is inverted so the card that grants a feat or trait owns it, at the level it grants it. Converted automatically.
- **Standalone Open5e SRD packs** — Already dropped in v12; the built-in pack remains the owner of SRD content, and this release extends it rather than reintroducing them.

---

### Upgrade notes

- **App version bump:** `12.1.1` → `13.0.0`.
- **Local DB:** schema v12, unchanged. Local Sync's paired-device table is created on open without a schema bump, so there is no client migration.
- **In-app migrations (both idempotent, both automatic):** retired rule-effect DSLs are converted to named grant fields whenever a world entity is loaded or a package is installed; retired `auto_granted_by` edges are inverted onto their granting card at the same two points. Converted content persists on the next save.
- **Self-hosted deployments:** redeploy the Cloudflare Worker before sharing PDFs online — it needs the `world_pdf` kind (50 MB) and `application/pdf` in the allowed MIME list. Per-kind limits are now authoritative rather than capped by the global ceiling.
- **No cloud migrations** in this release.
- **Re-install a package to pick up the repaired content.** Existing installs keep working with the values they were installed with; nothing is rewritten under you.
- **Local Sync needs an account on both devices**, even though nothing leaves the local network — the account is used to prove the two devices are yours.
- **Existing characters are unaffected** until re-resolved. New spell-slot grids are written at creation and level-up, not retroactively.

---

### Known issues

- **Local Sync does not propagate deletions or renames** — Deliberate for now. A card deleted on one device returns if the other still has it, and a locally renamed world keeps its name. Tombstones are the fix and are not in this release.
- **Local Sync is not encrypted** — Requests are signed with the pairing secret and restricted to private addresses, but bodies are plaintext on the LAN. Encryption is a later item.
- **Soundpad content does not sync over LAN** — Sound libraries live outside the synced data root and can run to gigabytes; soundpacks are downloadable from the catalog on each device instead.
- **Raising a character's class level by hand skips the slot grid** — Slots are written by the wizard and the level-up dialog. Editing `class_levels` directly leaves the previous grid in place with no warning; this is the price of keeping the field hand-editable.
- **Same-second edits do not transfer** — Local Sync's world timestamps have one-second resolution, so two devices that edited the same world within the same second are treated as equal and nothing moves.
- **First-party packs still ship duplicate content** — Package links exist but the official packs do not use them; roughly 21% of bundled entities overlap by name. Deduplicating them is separate work.
- **Package art is not bundled yet** — The generation pipeline exists and the scope is measured (~5,500 art-worthy cards), but default content still renders as text.
- Carry-over from v12.1.1: feat effect parsing stays conservative; subspecies reclassification on legacy packs is heuristic; smoother large-grid performance, stat-block token previews, and line-of-sight / dynamic vision are still roadmap items; official catalog R2 publish awaits worker deploy + licensing sign-off; full WYSIWYG editors for schemas/templates/packages still in progress; Tier-4 combat-tracker-dependent effects pending.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v12.1.1 — Soundmap Music Stops on Hub Exit (Beta)

**Release date:** June 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v12.1.1) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Patch release. Fixes a single bug: music and ambience playing through the Soundmap kept running after the DM or player returned to the Hub screen. No new features, no migrations.

---

### Bug fixes

- **Soundmap: music and ambience no longer continue after "Back to Hub"** — Selecting "Back to Hub" from inside a world now fully stops all Soundmap playback (music, ambience) before navigating to the Hub. Previously the audio engine kept running in the background, with no way to stop it from the Hub screen.

---

### Upgrade notes

- **App version bump:** `12.1.0` → `12.1.1`.
- **Local DB:** unchanged. No client migration.
- **No cloud migrations.**

---

### Known issues

- Carry-over from v12.1.0: feat effect parsing stays conservative; subspecies reclassification on legacy packs is heuristic; smoother large-grid performance, stat-block token previews, and line-of-sight / dynamic vision are still roadmap items; official catalog R2 publish awaits worker deploy + licensing sign-off; full WYSIWYG editors for schemas/templates/packages still in progress; feat-ASI honoring applies only to newly-recorded picks; Tier-4 combat-tracker-dependent effects pending; D7 Drift v12 round-trip test harness pending.

---

*Thanks for playing. Roll well.*

---

## Dungeon Master Tool v12.1.0

**Release date:** June 2026

### Bug Fixes

- **Battlemap: HP bars now visible in player view** — Fixed an issue where HP bars were not displayed for players even when the DM had "Show HP" enabled. The `showAllHp` flag is now correctly propagated through all broadcast paths (`updateBattleMapSnapshot` and the online patch pipeline).
- **Battlemap: Token sizes now correct in player view** — Fixed an issue where all tokens appeared the same size in the player view regardless of creature size (Large, Huge, Gargantuan, etc.). Full creature-size multipliers are now computed from each combatant's entity and broadcast to players, instead of only sending manual resize overrides.

---

## Dungeon Master Tool v12.0.2 — Package Online Sync, Beta Backstop, Dark-Theme Readability (Beta)

**Release date:** June 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v12.0.2) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Patch release. One feature, one gating hardening, two readability fixes. Packages get their own **Online** section in the settings dialog — personal device-to-device cloud sync, the package-tab counterpart to the existing world "Make Online" flow. The beta gate on cloud actions is now also enforced at the provider level so UI paths that skip the pre-check (e.g. the phone overflow toggle) fail with a clear message instead of an opaque server error. Two dark-palette fixes restore unreadable text in structured editors and entity-card markdown.

### Highlights

#### Online sync for packages (`_PackageOnlineSection`)

- The package settings dialog now has an **Online** section mirroring `OnlineWorldSection`. Owners can **Make Online** to push the package to the cloud so it syncs across their own devices, or **Make Offline** to remove the cloud copy. Personal sync only — no invites or sharing.
- Pushes by name with the already-loaded package data, so it works even when the package isn't the active/open one.

#### Beta gate backstop on cloud sync

- `ActivePackageNotifier.makeOnline()` now throws a clear beta-only `StateError` at the provider level, covering UI paths that don't pre-check (the phone overflow toggle). Desktop buttons still pre-check for a nicer message.
- World **Publish** and package **Make Online** both surface the same "join the free beta" snackbar pointing to Settings → Subscriptions.

#### Dark-theme readability

- Mini dropdown fields in structured list editors now inherit the theme's `onSurface` color instead of a hardcoded black that was unreadable on dark palettes.
- Markdown headings and bullets in entity cards now derive their color from the caller's `textStyle` (e.g. `srdInk`) so subsections match the card palette instead of the global `html*` fallback.

---

## Dungeon Master Tool v12.0.1 — Beta Gating, SRD Reference Overlay, Equipment Pick Fix (Beta)

**Release date:** June 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v12.0.1) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Patch release. Three bug fixes and two internal improvements. "Make Online" and "Share to Marketplace" now correctly require beta membership (previously the client let any signed-in user trigger these actions and the request failed server-side with an opaque error). The package editor now overlays the full built-in SRD entity catalog as read-only reference rows, so conditions, damage types, spell lists, and other Tier-0 lookups render even when the package being edited carries none of that content. A scoped-key fix in the character resolver prevents class and background equipment picks from overwriting each other when both use the same group ID.

### Highlights

#### Beta gate on cloud actions

- **Make Online (packages)** and **Share to Marketplace** now show a clear snackbar directing non-beta users to Settings → Subscriptions instead of silently failing when the request reaches the server. World "Make Online" already had this gate; the two missing surfaces are now consistent with it.

#### SRD reference overlay in the package editor (`srdReferenceEntitiesProvider`)

- Every package's category lists (conditions, damage types, spells, monsters, …) now render the **built-in SRD entities as read-only reference rows** alongside the package's own content. The overlay is injected into `EntityNotifier` via a new `overlaySrdReference` flag; overlaid rows are tracked in `_referenceEntityIds` and are never written back to the package on save.
- Packages always load with the **live built-in D&D 5e v2 schema** instead of the stored `package_schemas` row, which could become stale or missing and surface a "No template found" error.

#### Bundled pack auto-installer (debug mode)

- A new `BundledPacksBootstrap` service mirrors the SRD bootstrap pattern for the bundled Open5e packs in `assets/open5e_packs/`. In debug builds it re-installs any pack whose on-disk SHA-1 hash differs from the stored `bundled_content_hash`, so freshly regenerated pack content (e.g. background equipment from the importer fix in v12.0.0) is visible immediately without flipping the admin toggle. **No-op in release** — the R2 catalog is the delivery channel there (BB-1: packs are excluded from release bundles). The admin "Install asset packs" toggle now correctly gates the installer; turning it OFF removes the packs and they stay gone.

#### Character resolver — scoped equipment choice key

- Equipment choices are now keyed as `$sourceId:$groupId` instead of `$groupId` alone. Class and background starting-equipment pick groups can share identical group IDs; the old flat key caused one source's selection to silently overwrite the other's, resulting in missing starting gear on new characters.

### Bug Fixes

- **Beta gate missing on package Make Online** — non-beta users saw no error and the server rejected the request silently.
- **Beta gate missing on Share to Marketplace** — same as above; client-side gate now shows a human-readable message.
- **Package editor empty category lists** — Tier-0 lookups (conditions, damage types, etc.) showed empty when a custom package carried none of its own; fixed by the SRD reference overlay.
- **"No template found" on package open** — packages with a missing or stale `package_schemas` row errored on load; now always resolved to the live built-in schema.
- **Equipment picks collision** — class and background starting-equipment picks with the same `group_id` overwrote each other in the character resolver.

### Internal / Developer

- `BundledPacksBootstrap` service + `bundledPacksBootstrapProvider` — content-hash gated debug installer for the Open5e asset packs; warm-start cost is ~22 cheap DB reads.
- `srdReferenceEntitiesProvider` — cached Riverpod provider that parses the installed SRD pack into typed `Entity` objects (all categories, marked `linked: true`).
- `EntityNotifier` gains `overlaySrdReference` constructor flag and `_applyReferenceOverlay()` — overlay ids tracked in `_referenceEntityIds` to prevent accidental persistence.
- `packageEntitiesProvider` calls `bundledPacksBootstrapProvider` before reading so the wizard/editor always sees current bundled pack content.

---

## Dungeon Master Tool v12.0.0 — SRD Content Consolidation, Unified Banner Art, Open5e Import Quality, Final Anon Lockdown (Beta)

**Release date:** June 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v12.0.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Major release. The bundled D&D 5e content gets a **consolidation pass**: the redundant standalone SRD 5.1 / 5.2 Open5e packs are dropped (the built-in `srd_core` already covers ~99% of them via the 2024 renames + generic base items), the two Open5e "Originals" packs merge into one, and the 14 magic items + 7 spells that were only available in those packs are **ported into the built-in `srd_core` pack** (now **v1.0.3**) so nothing is lost. Card banner art is rebuilt around a **single shared 5:2 geometry** so worlds, packages, templates, marketplace, and game-listing cards all render banners identically on mobile and desktop, with re-cropped/optimized source art and per-banner attribution. The Open5e importer gets two quality fixes — **monster entity-name sanitization** and **chargen rule-mechanic wiring** that was silently dropping feat/background effects — and migration **074** closes the last anonymous attack surface flagged by the Supabase linter. No local DB migrations.

### Highlights

#### SRD content consolidation (`srd_core` v1.0.3)

- **Redundant SRD packs dropped** — The standalone Open5e SRD 5.1 and SRD 5.2 packs are removed; the built-in `srd_core` pack already reproduces ~99% of their content through the 2024 entity renames and generic base items, so shipping them as separate installable packs was duplication. The two Open5e "Originals" packs are merged into a single pack.
- **14 magic items + 7 spells ported into the built-in pack** — Gaps that previously lived only in the now-dropped packs are folded into `srd_core` (bumped to **v1.0.3**): Amulet of Proof against Detection and Location, Arrow-Catching Shield, Candle of Invocation, Cloak of Arachnida, Cloak of the Manta Ray, Dagger of Venom, Elemental Gem, Eversmoking Bottle, Horseshoes of a Zephyr, Javelin of Lightning, Ring of Jumping, Ring of X-ray Vision, Staff of Thunder and Lightning, and Wand of Secrets, plus seven missing spells. 2014-only content is intentionally not carried over.

#### Unified banner art

- **One shared banner geometry (`banner_metrics`)** — World / package / template / marketplace / game-listing cards previously each computed their own banner box (some fixed-height, some cover-cropped), so the same art rendered differently per surface. A new shared `kBannerCoverAspect` (5:2), `kBannerCoverCacheWidth`, and `kCardMaxWidth` make every top-banner surface use one fixed `AspectRatio` box with `cacheWidth`-bounded decode, so source banners (cropped to 5:2) display in full with no edge-crop, identical on mobile and desktop.
- **Re-cropped & optimized source art** — The first-party banner set is re-cropped to 5:2 and recompressed (`optimize_banners.py`, `crop_banners_gui.py`), the official 2024 banner is added, and the dropped SRD 5.1/5.2 banners are removed. A `banner-credits.yaml` records per-banner attribution.

#### Open5e import quality

- **Monster entity-name sanitization** — Upstream Open5e v2 splits some stat blocks (numbered option lists, roll tables, tiered effects, flavor paragraphs) into phantom action/trait rows whose `name` is junk, which shipped as nonsensical card titles ("1", "1-4: Arm", "Npc: Warlock Of The Genie Lord", "An acolyte is a priest in training…"). New `_cleanChildName` / `_cleanMonsterName` strip the `Npc:` prefix and lowercase title small-words, recover a bold label from the description for purely-numeric names, strip leading list-counts and leaked attack clauses, reduce "Label: effect sentence" to the label, and drop truly-spurious fragments (the parent skips the ref so no orphan ships). Re-scan of residual-bad names = 0; no monster loses all its actions; 0 dangling refs. Packs `a5e-mm`, `ccdx`, `tob`, `tob3` regenerated.
- **Chargen rule-mechanics wiring** — The importer left several build mechanics in prose the runtime already consumes, so feats/backgrounds silently dropped their effects:
  - **Background floating ASI** — A5E "+1 to X and one other ability score" emitted only `[X]`; the resolver gates `background_asi` by that list and dropped the floating pick. Widened to all six abilities for the "one other" phrasing (27 backgrounds, e.g. Acolyte).
  - **Feat ASI of-your-choice** — `_parseFeatAsi` now also matches "An ability score of your choice increases by N" / "Choose one ability score … increases by N" (Destiny's Call, Tenacious) → `asi_amount` + all-six options.
  - **Feat skill/tool choices** — new `_parseFeatChoiceGroups` emits a `skill_or_tool` `choice_group` for "choose N skills/tools" (Skillful, Crafting Expert), which `seedFeatChoicePendings` turns into a pick prompt; a negative lookahead keeps A5E subsystems and per-use combat "choose" out.
  - **Skill-proficiency prerequisites** — parsed into a `skill_proficiency` prereq clause (Floriographer, Part of the Pack); junk `*N/A*` prerequisites stripped. The resolver dialog gets a matching `skill_proficiency` case in `_passesPrereqClauses` (OR semantics, reuses `existingSkillNames`).
  - Packs `a5e-ag`, `a5e-ddg`, `a5e-gpg`, `tdcs`, `toh` regenerated. `monster_mapper_check` green; build 0 unresolved refs; analyze clean.

#### Security — final anon lockdown (migration 074)

- **Internal helper locked to definer-internal calls** — `_assert_admin_rate_limit()` is only ever called from inside other `SECURITY DEFINER` RPCs (where the EXECUTE check is against the function *owner*), so all client-role EXECUTE is revoked. Drops it from linter rule 0029.
- **Anon beta oracles closed** — 073 left `is_beta_active(uuid)` and `get_beta_status()` on `anon` as "pre-login required", but the code disproves that — both are only called after sign-in, and no anon RLS path reaches them. `is_beta_active(uuid)` was a per-uuid "is this user a beta member?" oracle (ids leak from community posts/listings) and `get_beta_status()` leaked the free-slot count to everyone. Anon EXECUTE revoked; `authenticated` / `service_role` preserved, so real users are unaffected. Linter rule 0028 (anon) → 0. Bodies unchanged, grants-only, idempotent.

### Upgrade notes

- **App version bump:** `11.2.0` → `12.0.0`.
- **Local DB:** schema v12, unchanged. No client migration.
- **Cloud migration:** `074_lock_internal_helper.sql` — permission-only (REVOKE), no function bodies change, idempotent. Apply via Supabase Dashboard → SQL Editor. Apply after `072` / `073` if those have not been run yet.
- **Bundled packs rebuilt** — `srd_core` is now v1.0.3 (the ported magic items/spells); the redundant SRD 5.1/5.2 Open5e packs and one duplicate Originals pack are gone, and the regenerated Open5e packs carry the sanitized monster names + wired feat/background mechanics. Re-install a pack to pick up the richer data; existing installs keep working.
- **Existing characters/worlds are unaffected** until re-resolved. Ported magic items/spells are immediately available in pickers; wired feat/background mechanics apply on the next wizard or level-up pass.

### Known issues

- **2014-only SRD content dropped intentionally** — Content unique to the 5.1 (2014) packs that has no 2024 analogue is not carried into `srd_core`.
- **Monster-name recovery is heuristic** — Sanitization keys on description bold labels / list markers; an upstream row with no recoverable label is dropped rather than renamed.
- Carry-over from v11.2.0: feat effect parsing stays conservative (unconditional armor/shield/speed/Tough-HP grants only); subspecies reclassification on legacy packs is heuristic; shape color picker is per-layer; smoother large-grid performance, stat-block token previews, and line-of-sight / dynamic vision are still roadmap items; official catalog R2 publish awaits worker deploy + licensing sign-off; full WYSIWYG editors for schemas/templates/packages still in progress; feat-ASI honoring applies only to newly-recorded picks; Tier-4 combat-tracker-dependent effects pending; D7 Drift v12 round-trip test harness pending.

---

## Dungeon Master Tool v11.2.0 — Official-Pack Characters Resolve Everywhere, Typed Feat Prerequisites, Email Confirmation Fix, RPC Security Hardening (Beta)

**Release date:** June 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v11.2.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Patch release on top of v11.1.0. Closes the loop opened in v11.1.0: a character built from an **official / imported package** now resolves its packaged refs on **every card surface**, not just inside the wizard — the editor, header stat chips, and resolver all layer the character's `source_packages` on top of the bundled SRD through one shared helper, so worldless official-content characters stop rendering empty header chips and count-but-empty granted fields. Feat prerequisites graduate to **typed `prereq_clauses`** (ability-OR, spellcasting, armor/weapon proficiency) honored in both the wizard and the level-up resolver, and the Open5e importer now emits those clauses plus feat ASI bumps, conservative feat effect grants, and structured background equipment choices. Two infrastructure fixes ride along: **email confirmation** moves to a hosted `token_hash` page (the old PKCE `?code=` link never confirmed), and migrations **072/073** pin function `search_path` and strip anon `EXECUTE` from every `SECURITY DEFINER` RPC. No local DB migrations; the Open5e packs are rebuilt with subspecies reclassification reflected in the manifest counts.

### Highlights

#### Official-pack characters resolve on every surface

- **One shared package-layering helper (`layerCharacterPackages` / `sourcePackagesOf`)** — A worldless character built from an official package stamps its `source_packages` on the PC entity, but only the editor's private helper re-layered them — the resolver, header chips, and stat strip still resolved against bundled SRD alone, so packaged species/class/subclass/feat refs dereferenced to nothing. Lifted into `package_source_entities.dart` and wired through `effectiveCharacterProvider`, `readCharacterEntities` (header chips), and the editor's `_readEntitiesFor`, so all card surfaces layer the character's packages on top of the campaign/SRD base identically. Packages still loading contribute nothing yet; each `watch` re-runs when its future settles.
- **No raw UUIDs leak onto the sheet** — `ResolvedGrantsCard._nameOf` now maps an unresolved entity id that *looks like a UUID* to "Unknown" instead of printing the raw `xxxxxxxx-…` string (official content that hasn't loaded). Synthetic ids (`pool:rage_uses`, …) aren't UUIDs, so they still pass through for prettifying.
- **Entity pickers surface package + SRD options with their source** — Char-sheet relation fields pass the character's package entities to `showEntitySelectorDialog` as `extraEntities`, merged on top of campaign + bundled SRD and **deduped by `(slug, name)`** so an option picked from an official pack at creation stays addable afterward. Each row's subtitle now shows the source (`spell · System Reference Document 5.2`) so duplicate-named rows are distinguishable.

#### Typed feat prerequisites (`prereq_clauses`)

- **Resolver gates on the full clause set** — The pending-choice feat picker (wizard *and* level-up) now prefers a feat's typed `prereq_clauses` over the flat single-ability fields: `ability_min` with an **OR** option list ("Strength **or** Dexterity 13"), `character_level`, `spellcasting`, `armor_proficiency`, and `weapon_proficiency` (simple/martial/any). Unknown / `other` clauses never block (display-only). The editor resolves the live working copy first, so eligibility reflects current proficiencies and spellcasting, not just ability scores. Built-in feats without clauses fall back to the legacy ability + level fields unchanged.
- **Importer emits the clauses** — `_parseFeatPrereq` now captures an OR/AND/comma ability group sharing one minimum ("Strength or Dexterity 13+") and keeps **every** option, plus character-level, spellcasting, and armor/weapon proficiency gates, alongside the back-compat flat fields.

#### Open5e importer — feat ASI, effects, background equipment

- **Feat ASI bumps parsed (`asi_amount` / `asi_max_score` / `asi_ability_options`)** — Both SRD-2024 ("Increase your X or Y score by N, to a maximum of M") and A5e ("Your X or Y score increases by N…") phrasings, plus "increase one ability score of your choice" (all six), so half-feats actually offer their ability bump.
- **Conservative feat effect grants** — `_parseFeatEffects` emits only high-confidence unconditional grants the resolver knows: armor/shield `proficiency_grant`, flat `speed_bonus`, and Tough-style `hp_bonus_per_level`. Grant parsers read the benefit text **without** the prerequisite line, so "proficiency with Light armor" as a *prereq* is never misread as a *granted* proficiency.
- **Background equipment A/B prose → structured choice** — SRD-2024 backgrounds ship starting gear as `"*Choose A or B:* (A) <items>, N GP; or (B) 50 GP"` prose; `_parseEquipmentChoiceProse` turns it into pickable `equipment_choice_groups` (gold always captured; items become a hard `ref` only when they resolve in-pack, so the build stays safe) instead of losing it to a note.

#### Wizard & editor polish

- **Choice-less granted feats shown read-only** — Origin feats with no sub-choice (Alert, Tough, …) used to leave the feats step blank ("No sub-choices needed"). They now render a read-only `_GrantedFeatCard` with name, source badge, and collapsible description, so the player sees what they received. The expensive ~7 K-entry bucket cache is only built when an interactive picker actually needs it.
- **Level-up table collapsed by default** — The 20-row class level-up table in the editor and the wizard's subclass step is now wrapped in a new `ExpandableSection` ("Show level-up table"), so reference detail no longer dominates the step.

#### Email confirmation & RPC hardening

- **Email confirmation via hosted page** — Email sign-up confirmation used the default PKCE `?code=` link, whose `code_verifier` lives only in the app instance that called `signUp` — so the emailed link (landing on a browser / `localhost:3000`) could never complete confirmation. Confirmation now goes through a hosted static page using `token_hash` + `verifyOtp` (server-verifiable, no `code_verifier`), which works on every platform with no deep-link / URL-scheme registration. The OAuth/auth redirect scheme is also lifted into one `_authRedirect` constant. Setup steps in `docs/email_confirmation_setup.md`.
- **Migration 072 — pin `search_path`** — Ten functions flagged by the Supabase security linter (`function_search_path_mutable`) get `SET search_path = public, pg_temp`. Bodies and `SECURITY` attributes unchanged; idempotent.
- **Migration 073 — revoke anon `EXECUTE`** — Strips anonymous `EXECUTE` from every `public` `SECURITY DEFINER` RPC. 072's `REVOKE … FROM anon` was a no-op (anon inherits the default `PUBLIC` grant), so 073 revokes from `PUBLIC` after explicitly re-granting the captured `authenticated` / `service_role` access — anon closes, everything else keeps today's access. Deliberate pre-login RPCs (`is_beta_active`, `get_beta_status`, `whoami`) are allowlisted. Defense-in-depth: admin RPCs already self-guard with `is_admin()`.

### Upgrade notes

- **App version bump:** `11.1.0` → `11.2.0`.
- **Local DB:** schema v12, unchanged. No client migration.
- **Cloud migrations:** `072_security_hardening.sql` then `073_revoke_anon_execute.sql` — apply in order via Supabase Dashboard → SQL Editor. Permission-only; no function bodies change, no data change, both idempotent.
- **Email confirmation requires the hosted confirm page** — Deploy `confirm/index.html` to the user-pages site and point the Supabase email template at `token_hash` per `docs/email_confirmation_setup.md`. Until then, email sign-up confirmation stays broken (OAuth sign-in is unaffected).
- **Open5e packs rebuilt** — Bundled `assets/open5e_packs/*.pkg.json` regenerated with feat ASI/effects/prereq clauses, background equipment groups, and subspecies reclassification (manifest counts now split `species` / `subspecies`). Re-install a pack to pick up the richer feat/background data; existing installs keep working.
- **Existing characters are unaffected** until re-resolved. Worldless official-content characters render their packaged refs immediately on reopen (no migration); packaged feat prerequisites/ASI apply on the next wizard or level-up pass.

### Known issues

- **Feat effect parsing is conservative** — Only unconditional armor/shield/speed/Tough-HP grants are emitted; conditional, PB-scaling, or "of your choice" benefits stay in the folded narrative.
- Carry-over from v11.1.0: subspecies reclassification on legacy packs is heuristic (keys on the `*Subspecies of X.*` prefix); shape color picker is per-layer; smoother large-grid performance, stat-block token previews, and line-of-sight / dynamic vision are still roadmap items; official catalog R2 publish awaits worker deploy + licensing sign-off; full WYSIWYG editors for schemas/templates/packages still in progress; feat-ASI honoring applies only to newly-recorded picks; Tier-4 combat-tracker-dependent effects pending; D7 Drift v12 round-trip test harness pending.

---

## Dungeon Master Tool v11.1.0 — Imported-Pack Chargen, First-Class Subspecies, Hub Filters (Beta)

**Release date:** June 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v11.1.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Patch release on top of v11.0.0. Closes the gap between the **Open5e import pipeline** (shipped in v10.1.0) and the **character creation wizard**: packaged content — subclasses, origin feats, spell lists, weapon masteries, feat prerequisites — now resolves into chargen instead of being silently dropped. The cause was a single shape mismatch: built-in SRD content stores resolved entity-id strings, while imported packs store cross-pack `softRef` envelopes (`{slug, name}`) the wizard's `is String` reads ignored. One shared resolver (`entity_ref.dart`) now reads both everywhere. **Subspecies** become a first-class category (subclass-parity), the hub gains **list filters**, and the Open5e build tool recovers spell→class linkage missing from the v2 dataset. No DB migrations; the local schema self-heals the new category at load.

### Highlights

#### Imported-pack chargen now resolves packaged content

- **One ref resolver across the wizard (`entity_ref.dart`)** — Lifted `CharacterResolver`'s three-envelope resolution (plain id string · `{_ref, name}` · `softRef {slug, name}`) into a shared `resolveEntityRef` / `findEntityIdByName`. Every wizard + level-up site that read only `is String` (subclass `parent_class_ref`, background `origin_feat_ref`, `mastery_ref`, feat `category_ref`/`variant_of_ref`) now resolves softRefs too, so packaged content stops vanishing. Name matching is qualifier-tolerant (`"Magic Initiate (Cleric)"` → `"Magic Initiate"`) and O(1) via an Expando-cached `(slug,name)→id` index keyed on the entity map.
- **Spells match by class tag, not just UUID** — SRD spells link to a class by `class_refs` UUID; imported packs instead carry the bare class name in `tags` (`["Wizard"]`). The spells step, the creation-time feat spell-list picker, and the level-up `_featChoiceOptions` (Magic Initiate, etc.) now accept **either** (`byRef || byTag`), so packaged spell lists populate.
- **Feat ability prerequisites enforced** — Pending-choice feat options now honor `prereq_min_score` + `prereq_ability_ref`, mapping the ability entity back to its STR…CHA key and hiding feats the character doesn't qualify for.
- **Source labels + expandable descriptions** — New `SourceBadge` shows where each chargen option came from (e.g. "System Reference Document 5.2", "Adventurer's Guide") next to feats, spells, and subclasses. New `ExpandableMarkdown` collapses long packaged descriptions to a 2-line plain-text preview (markdown stripped, no leaking `###`) and expands into a fixed-height scroll box at the same font size. Relation-list fields skip the inline description dump for class/subclass/species/background/feat chips.
- **Unstructured background equipment surfaced** — Imported backgrounds carry no `equipment_choice_groups` — their starting gear lives only as prose. The equipment step now extracts the description's `### …Equipment…` section into an info card so the player adds it by hand instead of losing it silently.
- **Int-faced hit dice normalized (`canonicalHitDie`)** — Built-in classes store `"d8"`; imported packs store the int `8`. Both now canonicalize to `"dN"` before the HP-table lookup so packaged classes compute HP correctly.

#### First-class subspecies

- **`subspecies` category (subclass-parity)** — Subspecies/lineage becomes its own entity category with a `parent_species_ref` (the analogue of `subclass.parent_class_ref`), wired through the resolver, wizard picker, and editor. The character entity carries a matching `subspecies_id`.
- **Legacy reclassification on import** — Older packs emitted subraces as `species` entities marked only by a `*Subspecies of X.*` description prefix. The package installer now promotes those to `subspecies` and synthesizes the parent softRef; new packs already ship slug `subspecies` + `parent_species_ref`, so it's a no-op for them.
- **World schema self-heal** — A built-in world whose stored schema snapshot predates the `subspecies` category now overlays any missing built-in category at load (custom/Tier-2 categories preserved, snapshot untouched on disk), so existing worlds surface it without a per-world migration.

#### Hub list filters

- **Filter worlds / packages / characters** — A header filter button opens a multi-section dialog: worlds filter by template + attached package, packages by template, characters by template + world. Within a dimension selections OR; across dimensions they AND. A badge shows the active count; selection is in-memory (resets on restart). Backed by a new `worldPackageNamesProvider` (world→package-name set from the `world_packages` junction) and an `installedWorldPackageIdsProvider` stream.

#### Species innate movement speeds

- **Fly / swim / climb / burrow** — The resolver now reads absolute `speed_fly_ft` / `speed_swim_ft` / `speed_climb_ft` / `speed_burrow_ft` carried on a species (packaged Open5e species + homebrew), keeping the larger value per mode against any effect-granted speed.

#### Open5e build tool — spell class linkage recovered

- **v1 `dnd_class` fallback index** — The Open5e v2 fixtures leave `Spell.classes` empty for most 3rd-party docs (KP / ToH / Warlock / A5E), so those spells shipped with no class link. `build_packs.dart` now indexes each `v1/<doc>/Spell.json`'s comma-string `dnd_class` by spell name, with a doc-scoped overlay (verified by spell-count parity) over a canonical-SRD-first global fallback, and `mapSpells` recovers the class tags when v2 has none (alias-fixed: `Sorceror` → `Sorcerer`). All 8 Open5e packs rebuilt with populated spell class tags.

### Upgrade notes

- **App version bump:** `11.0.0` → `11.1.0`.
- **Local DB:** schema v12, unchanged. No client migration. The `subspecies` built-in category self-heals onto existing built-in worlds at load.
- **No new cloud (Supabase) migrations.** Pure client + build-tool work.
- **Open5e packs rebuilt** — The bundled `assets/open5e_packs/*.pkg.json` are regenerated with spell class tags (and subspecies reclassification on install). Re-install a pack to pick up the new spell links; existing installs keep working.
- **Existing characters are unaffected** until re-resolved. Packaged subclasses / origin feats / spell picks become selectable on the next pass through the wizard or level-up.

### Known issues

- **Subspecies reclassification is heuristic on legacy packs** — Promotion keys on the `*Subspecies of X.*` description prefix; a legacy subrace lacking that marker stays a plain `species` until the pack is rebuilt.
- Carry-over from v11.0.0: shape color picker is per-layer (no per-shape picker); smoother large-grid performance, stat-block token previews, and line-of-sight / dynamic vision are still roadmap items; official catalog R2 publish awaits worker deploy + licensing sign-off; full WYSIWYG editors for schemas/templates/packages still in progress; feat-ASI honoring applies only to newly-recorded picks; Tier-4 combat-tracker-dependent effects pending; D7 Drift v12 round-trip test harness pending.

---

## Dungeon Master Tool v11.0.0 — Battle Map Becomes a VTT: AoE Templates, 5e Diagonals, Creature-Size Tokens, Vector Annotations (Beta)

**Release date:** June 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v11.0.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Major release. The battle map graduates into a proper **VTT**. Five feature areas land together: area-of-effect templates (cone / line / sphere / cube / sector), 5e diagonal measurement rules, creature-size token auto-scaling, vector shape annotations on layered surfaces, and a set of per-player projection controls (Show All HP, Hide Token HUD, hidden DM-only tokens, DM-driven viewport sync). Everything renders identically on the DM canvas and the projected player view through a shared geometry core, and the projection snapshot schema bumps to v4 (additive, backward-compatible). No DB migrations — new encounter state rides the existing `combat_state` JSON.

### Highlights

#### AoE templates (new)

- **Five 5e template shapes** — Cone, line, sphere (circle), cube (square), and sector (pie wedge), driven by pure geometry functions (`aoeConePath`, `aoeLinePath`, `aoeSectorPath`, `aoeSquareRect`) in the new `grid_distance.dart` so the DM painter and the player painter build identical vertices. Sectors place in two stages: drag radius, then drag the sweep angle (defaults to a 90° wedge).
- **Persistent, colored, projected** — Templates carry a fill color (`MeasurementMark.colorHex` / `sweepDeg`), persist across reload, and stream to every connected player. Origins snap to the grid intersection when grid-snap is on.

#### 5e diagonal measurement (new)

- **Three diagonal rules (`DiagonalRule`)** — `euclidean` (default, `√(dx²+dy²)`), `fiveTenFive` (DMG alternating 5/10 ft, `max + floor(min/2)`), and `fiveFiveFive` (PHB Chebyshev, all squares 5 ft). DM picks from a toolbar dropdown (Euclid / 5-10-5 / 5-5-5).
- **Labels match on the player view** — `gridDistanceFeet()` is the single distance calculator for ruler, circle, and AoE labels on both the DM canvas and the projection; the chosen rule rides the snapshot (`diagonalRule`) so player distance labels agree with the DM's.

#### Creature-size token auto-scaling (new)

- **Tokens size to their D&D footprint** — New `CreatureSize` value object (tiny → gargantuan) and `tokenCellSpan()` resolve a token's grid span (Tiny 0.5, Medium 1, Large 2, Huge 3, Gargantuan 4). `BattleMapSnapshotBuilder` computes per-token `tokenSizeMultipliers` so a Huge creature renders 3×3 with no manual resize — a DM-set manual multiplier still wins when present.
- **Three storage forms resolved** — `creatureSizeName()` reads a plain enum string, a UUID `size_ref` relation, or an unresolved `{_lookup:'size', name:…}` seed placeholder, falling back to Medium.

#### Vector shape annotations (new)

- **Rectangles, lines, text labels (`MapShape` / `ShapeKind`)** — Drawn on three layers (`ShapeLayer`: background under fog/tokens, object over tokens, **gm** DM-only). GM-layer shapes are filtered out **on the send side** and never reach players. Each shape carries its own color, stroke width, fill flag; text labels carry font size and are drag-to-move with the navigate tool.
- **Individually deletable, individually persisted** — Shapes serialize to a versioned scene blob (`{"v":1,"shapes":[…]}`, `sceneVectorJson`) and pen strokes now persist as their own `strokesData` vector JSON instead of being baked into the annotation bitmap, so every stroke and shape stays separately erasable across reload. The drag-eraser (`eraseMarksAt`) removes any stroke, shape, or measurement the pointer crosses.
- **Merged draw-tools picker (`DrawToolsButton`)** — A single toolbar button opens a grid popup of all 10 draw/measure/AoE/shape tools; the button icon tracks the last-used tool.

#### Per-player projection controls (new)

- **Show All HP** — DM toggle reveals monster/NPC HP (bar on the map + numeric in the initiative sidebar) to players; off by default.
- **Hide Token HUD** — Suppresses the HP bar and condition badge under tokens on the player projection for a cleaner board when the sidebar already carries the info.
- **Hidden DM-only tokens** — `hiddenTokenIds` ghosts a token on the DM map and omits it entirely from the player view (not merely dimmed).
- **Viewport sync** — The DM's zoom/pan streams to players as a `NormalizedRect` (0..1 coords) at ~30 Hz; players mirror the DM's framing with no letterbox padding. Drawings/fog/grid stream on a separate ~80 Hz throttle, with fog re-encoded only when dirty.

### Upgrade notes

- **App version bump:** `10.2.0` → `11.0.0`.
- **Local DB:** schema v12, unchanged. No client migration. New encounter fields (`diagonalRule`, `sceneVectorJson`, `showAllHp`, `hideTokenHud`, `hiddenTokenIds`, `strokesData`) ride the existing `combat_state` JSON — no Drift columns.
- **No new cloud (Supabase) migrations.** Pure client-side VTT work.
- **Projection snapshot v4** — The `shapes` field is additive and tolerant; older clients/rows omit it and default to `[]`. Mixed-version tables (DM on v11, player on an older build) degrade gracefully.
- **Existing encounters are unaffected** — Diagonal rule defaults to Euclidean (the previous behavior); no shapes/AoE until the DM draws them.

### Known issues

- **Shape color picker** — Shapes use a per-layer default color in v1; a per-shape color picker is not wired yet.
- Carry-over from v10.2.0: smoother large-grid performance, stat-block token previews, and line-of-sight / dynamic vision are still roadmap items; official catalog R2 publish awaits worker deploy + licensing sign-off; full WYSIWYG editors for schemas/templates/packages still in progress; feat-ASI honoring applies only to newly-recorded picks; Tier-4 combat-tracker-dependent effects pending; D7 Drift v12 round-trip test harness pending.

---

## Dungeon Master Tool v10.2.0 — Marketplace Contents Preview, Official Package Details & Banner Art (Beta)

**Release date:** June 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v10.2.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Patch release on top of v10.1.0. Makes the Marketplace tell you what an item *contains* before you download it: publishing now captures a compact content summary (template name + per-category entity counts and names) stored on the listing, which drives a richer card and a new preview dialog — no full-payload fetch required. The Official Content channel gains a parallel details dialog and ships banner art that downloads from the CDN and becomes the installed package's local cover. One bug fix: publishing no longer silently no-ops when the client-side beta flag is stale.

### Highlights

#### Marketplace contents preview (new)

- **Publish-time content summary (`buildListingContentSummary`)** — On publish, a single builder walks the world/package payload (`entities` grouped by `world_schema` category) into a compact `{template, categories:[{slug, name, count, names, overflow}]}` summary. Name lists are capped (500/category) with the surplus reported as `overflow`; characters and schema-less payloads summarise to `null`. Stored alongside a `template_name` column so the card subtitle and preview don't pull the gzip payload.
- **Marketplace preview dialog + richer cards** — A new preview dialog renders the captured summary as collapsed per-category sections (counts + names), and the listing tile (`MarketplaceListingTile`) surfaces template name and totals on the card. Both degrade gracefully on pre-existing listings that have `NULL` summary columns.
- **Migration 071 — two read-only listing columns** — `marketplace_listings.template_name` (TEXT) and `content_summary` (JSONB), captured at publish time. `publish_listing_snapshot` recreated with two appended optional params (`p_template_name`, `p_content_summary`); still beta-gated server-side. Old listings keep `NULL` and backfill on re-publish; the immutability trigger needs no change.

#### Official Content channel

- **Official package details dialog (`OfficialPackageDialog`)** — A first-party-catalog parallel to the marketplace preview: opened from an official card's Get button (or tap), it shows pills (template / license / version), per-category entity counts from `CatalogEntry.counts`, and installs through the `firstPartyInstallProvider` state machine.
- **Banner art → local cover** — Official banners now ship as JPEG (`{worker}/catalog/banners/<slug>.jpg`); the bundled built-in template + SRD-package banners switch PNG → JPG (~20× smaller). At install, `FirstPartyCatalogService.fetchBanner` downloads the banner and `CoverImageBundler.restore` materialises it as the local package cover, so the Packages tab shows the same art. Missing/offline banners degrade silently.
- **Upload helper (`cloudflare/upload_banners.sh`)** — Script to push the banner set to the R2 worker under `catalog/banners/`.

#### Fixes

- **Publish no longer silently no-ops on stale beta flag** — The publish path used a client-side `isBetaActiveProvider` pre-check that could be stale-false (async / offline refresh), swallowing the publish with no error. Removed: the `publish_listing_snapshot` RPC is the authoritative beta gate (migration 057), and any `42501 beta membership required` now surfaces through the dialog's catch instead of a silent return.

### Upgrade notes

- **App version bump:** `10.1.0` → `10.2.0`.
- **Local DB:** schema v12, unchanged. No client migration.
- **Cloud migration:** `071_marketplace_listing_summary.sql` — adds the two read-only listing columns and recreates `publish_listing_snapshot` with the two new optional params. Apply via Supabase Dashboard → SQL Editor. Pure additive; existing listings keep `NULL` and backfill on re-publish.
- **Banner upload (optional):** run `cloudflare/upload_banners.sh` to publish official banner art to the R2 worker. Without it, official packs still install (banner just absent).

### Known issues

- **Content summary backfills on re-publish only** — Listings published before migration 071 show no contents breakdown until re-published.
- Carry-over from v10.1.0: official catalog R2 publish awaits worker deploy + licensing sign-off; full WYSIWYG editors for schemas/templates/packages still in progress; feat-ASI honoring applies only to newly-recorded picks; Tier-4 combat-tracker-dependent effects pending; D7 Drift v12 round-trip test harness pending.

---

## Dungeon Master Tool v10.1.0 — Official Content Channel, Open5e Import Pipeline (Beta)

**Release date:** June 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v10.1.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Patch release on top of v10.0.0. Adds an app-owned **Official Content** channel: a curated catalog of first-party packages served from a public Cloudflare R2 endpoint and surfaced inside the Marketplace, with a bundled offline fallback so the packs install without a network. Behind it sits a new offline **Open5e import pipeline** that maps the Open5e API into shareable, chargen-wired packages — 22 packs (≈31 MB) covering 3,540 monsters, 1,955 spells, 2,319 magic items, and full character-creation data (26 classes, 125 subclasses, 63 species, 58 backgrounds, 91 feats). No DB changes; the catalog is read-only on the client and admin-gated on write.

### Highlights

#### Official Content channel (new)

- **First-party catalog served from R2** — New Cloudflare Worker `catalog/*` routes: public `GET` (per-IP hourly rate limit, `manifest.json` short-cached, versioned payloads cached hard/immutable) and `Bearer ADMIN_TOKEN`-gated `PUT`/`DELETE` for publishing and retiring versions. Objects live under the `catalog/` R2 prefix as `catalog/{type}/{slug}@{ver}.json.gz`.
- **Read path with offline fallback (`FirstPartyCatalogService`)** — Resolves the catalog online (R2 manifest → gzipped payload) and degrades to the bundled `assets/first_party/manifest.json` when the worker URL is unset, offline, or a fetch fails. Unlike the soundpack service it never surfaces an offline error — official packs stay installable without a network.
- **Marketplace surface (`OfficialPackagesCatalogView`)** — The Marketplace **All** and **Packages** tabs render the official catalog below the Supabase listings, each entry with an Install / Installing… / Installed action. Pull-to-refresh invalidates the catalog; an empty Supabase feed yields to the catalog instead of an empty state.
- **Publish CLI (`tool/catalog_publish`)** — `build_catalog.dart` assembles `assets/first_party/manifest.json` from the bundled packs; `publish_catalog.dart` uploads manifest + payloads to the worker behind the admin token.
- **Admin asset-pack installer** — A dashboard toggle installs/removes the shipped `assets/open5e_packs/` content locally (stamped `metadata.installed_from = 'assets'`, tagged "(assets)" in the package list) so a maintainer can inspect the bundled content and diff it against a published version.

#### Open5e import pipeline (new)

- **Offline import tool (`tool/open5e_import`)** — Maps the Open5e dataset into the app's package/entity schema: dedicated mappers for monsters, spells, magic items, and chargen (classes/subclasses/species/backgrounds/feats), plus normalization, a cross-pack reference graph (`softRef`), and a monster-mapper sanity-check harness.
- **22 shareable packages (≈31 MB)** — Bundled under `assets/open5e_packs/` with a manifest: 1,955 spells, 3,540 monsters, 2,319 magic items, 26 classes, 125 subclasses, 63 species, 58 backgrounds, 91 feats across SRD 2014/2024, A5E, Kobold Press, Tome of Beasts, and more. Chargen content is wired to typed mechanics (subclass→parent, caster kind, species resistances/skills/spells, feat prereqs, background origin feats); an `unmapped_report.json` records source fields with no mechanical target.

#### Performance & build (new)

- **Editor & sync hot paths** — The character editor resolves a sheet once per frame instead of twice per keystroke, and the effective-character recompute no longer re-runs on every unrelated world-entity edit. Warm cold-starts skip the full SRD pack rebuild via a version-gated bootstrap; the package list and per-row saves use indexed lookups + count queries instead of full-table scans, and the sync layer skips redundant asset-ref diffs.
- **Leaner builds** — The ≈31 MB Open5e packs are now excluded from release builds (loaded from a debug build for the admin installer). Mobile image-cache cap lowered for lower-RAM devices.
- **Perf probe** — In-memory frame + save-latency histograms in debug/profile builds (no-op in release).

### Upgrade notes

- **App version bump:** `10.0.0` → `10.1.0`.
- **Local DB:** schema v12, unchanged. No client migration.
- **No new cloud (Supabase) migrations.**
- **Worker deploy required for online catalog:** `wrangler deploy` to publish the `catalog/*` routes; set `CATALOG_GET_LIMIT_PER_HOUR` (optional, default 600). Without the deploy, official packs still install from the bundled fallback.
- **Catalog publish is admin-only** — `tool/catalog_publish/bin/publish_catalog.dart` requires the worker `ADMIN_TOKEN`.
- **Bundle size** — The Open5e packs (≈31 MB) are excluded from release builds; the admin asset-pack installer reads them from a `flutter run` (debug) build instead, so production ships leaner.

### Known issues

- **Official catalog publish pending** — Bundled packs ship and install locally; the R2-published catalog awaits worker deploy and licensing sign-off for full Open5e content distribution.
- Carry-over from v10.0.0: full WYSIWYG editors for schemas/templates/packages still in progress; feat-ASI honoring applies only to newly-recorded picks; Tier-4 combat-tracker-dependent effects pending; D7 Drift v12 round-trip test harness pending.

---

## Dungeon Master Tool v10.0.0 — Rule & Effect Authoring Engine, Feat Effects That Actually Apply, Editable Core Rules (Beta)

**Release date:** May 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v10.0.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Major release. Custom content gets its first real authoring surface: a catalog-driven **Rule & Effect editor** replaces hand-editing the `effects` JSON, and the numeric rules that were hardcoded in the resolver (ASI levels, HP-per-hit-die, AC constants, proficiency-bonus progression) become a **per-template, DM-editable config**. On the consumption side, feats now actually *apply their effect* whether granted at level-up or added by hand — the long-standing "I took the feat but nothing changed" class of bug is closed for ability-score, proficiency, and choice-bearing feats. Plus the Marketplace "All" tab finally shows soundpacks, and admin-broadcast notifications stop overwriting earlier answers when a notification has multiple poll/input blocks.

### Highlights

#### Rule & effect authoring (new)

- **Catalog-driven Rule Catalog (`RuleDefinition` / `RuleCatalog`)** — Every effect `kind` the resolver understands is now declared as a named, introspectable `RuleDefinition` (label, description, category, authorable params, accepted target kinds, capability flags, `applied` vs `deferred` status). A debug-only drift guard cross-checks `CharacterResolver.knownEffectKinds` against the catalog at startup, so the declared and executable surfaces can never silently diverge. The catalog is pure code-declared data — never persisted into the schema, never hashed by `computeWorldSchemaContentHash`.
- **Guided feat-effect editor (`_FeatEffectRow`)** — The feat/feature effect list field is now a structured editor instead of raw JSON: an effect-kind dropdown, a target-kind dropdown filtered to what the rule accepts, per-rule param inputs (int / string / bool / enum / relation / ability-list / dice), and full predicate / scales-with / activation sub-editors that surface only for rules that support them. Legacy/unknown kinds degrade gracefully to a bare Value field so existing content never becomes uneditable.
- **Non-blocking authoring validation (`validateEffectRow`)** — High-confidence warnings (no/unknown rule, a target kind the rule doesn't accept, an unknown predicate, a missing required param) render inline as the author edits. Warnings never block save or mutate data — conservative capability flags don't nag on valid SRD content.
- **Editable core rules (`RuleConfig`)** — The proficiency-bonus progression, the hit-die→HP table, the ASI/feat levels, and the AC base/shield constants move out of hardcode into a template-scoped `RuleConfig`, threaded as a value param through `CharacterResolver` and `planLevelUp`. `RuleConfig.dnd5eDefaults` reproduces the old hardcoded values byte-for-byte, so a world with no override resolves identically; a world only diverges when a DM writes `metadata['rule_config']`, which is also the correct moment for the template content-hash to change. Value-equal, so an override that round-trips to the same numbers doesn't churn provider rebuilds.

#### Characters & SRD — feats now apply their effect

- **Manually-added feats reach the resolver** — The resolver enumerates feats from `feat_ids`, but a manual edit of the Feats relation field only wrote `feats`, so a hand-added feat was mechanically invisible (no ASI, no proficiency, no picks). Manual edits now mirror `feats` → `feat_ids`, seed the same follow-on Pending Choices a level-up pick would (skill / expertise / feat-ASI / `choice_group`), and prune recorded picks + pendings for any removed feat so no ghost bonuses linger.
- **Feat ASI honors your chosen ability** — Ability-bump feats (Moderately Armored, Lightly Armored, the Ability Score Improvement feat, Resilient, …) were applied by a resolver heuristic that always bumped the *first* eligible ability, ignoring the pick. The exact pick is now recorded (`feat_asi_choices`, keyed by feat id) and applied verbatim by the resolver; the heuristic remains only as the fallback for old/unresolved characters, so there is no double-count and no regression.
- **Plain ASI no longer masked on modern characters** — A plain Ability Score Improvement wrote to `stat_block`/per-ability keys, but a character with a populated `base_abilities` displays via the resolver, which seeds only from `base_abilities` — so the bump was invisible. Plain ASI now also folds into `base_abilities` (guarded to non-empty maps only, so legacy characters keep their raw-write fallback intact).
- **Armor / weapon proficiency grants surfaced** — Feats like Moderately Armored (Medium Armor + Shields) now show their granted armor/weapon proficiencies read-only in the Resolved Grants card, alongside the existing skill/tool-proficiency, HP, and initiative rows.
- **Shared follow-on seeding (`seedFeatFollowOns`)** — Level-up and manual-add now route through one helper, so the two paths can't drift on what a taken feat prompts for.

#### Marketplace & notifications

- **"All" tab shows soundpacks** — The Marketplace "All" view now merges the Supabase listing feed with the soundpack catalog, so curated soundpacks are no longer hidden behind their dedicated tab. Pull-to-refresh invalidates both sources; an empty listing feed yields to the catalog instead of an empty state.
- **Notification multi-block answers preserved** — In a broadcast notification with several poll/input blocks, the detail dialog captured `myAnswers` once at construction, so submitting one block overwrote answers from the others. The dialog now watches the live notification provider and merges against the freshest answer map, so each block's submission accumulates correctly.

### Upgrade notes

- **App version bump:** `9.5.0` → `10.0.0`.
- **Local DB:** schema v12, unchanged. No client migration.
- **No new cloud migrations.** Pure client-side work (rules engine + resolver/editor changes + UI fixes).
- **No new runtime dependencies.** `flutter pub get` not required for new packages.
- **Existing characters/worlds are unaffected** until re-resolved. The default `RuleConfig` matches the previously-hardcoded values exactly, so nothing changes for a world that never edits its rule config. Feats resolved *before* this release keep their old heuristic ability until re-resolved (no migration) — only new picks are honored.

### Known issues

- Feat-ASI honoring applies to newly-recorded picks; characters who resolved an ability-bump feat under an older build keep the first-eligible-ability heuristic until the feat is re-resolved.
- The rule/effect editor covers feat/feature effect rows; full WYSIWYG editors for schemas, templates, and packages are still in progress.
- Carry-over from v9.5.0: no publishing/sharing of user soundpacks (curated catalog only); Tier-4 combat-tracker-dependent effects pending; D7 Drift v12 round-trip test harness pending.

---

## Dungeon Master Tool v9.5.0 — Soundpack Marketplace, Admin Broadcast Notifications, Involuntary Beta-Loss Data Guard, 14-Day Inactivity Window (Beta)

**Release date:** May 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v9.5.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Patch release on top of v9.4.0. Adds a curated soundpack catalog so the Soundpad ships with downloadable audio instead of empty folders, an admin-to-everyone broadcast notification system with interactive content, hardens the beta program against silent data loss when access is lost involuntarily, and doubles the beta inactivity grace period from 7 to 14 days.

### Highlights

#### Soundpacks

- **Soundpacks marketplace item** — A new **Soundpacks** filter in the Marketplace tab and a "Download soundpacks" section in Settings → Soundpad both render a curated catalog. Each pack shows name, description, size, and a **Get → Downloading… → Installed** action. No user sharing yet — the catalog is read-only, fetched from a manifest hosted in the GitHub repo, so new packs can be added without an app release.
- **Two pack kinds** — `theme` packs install as a self-contained theme folder (`theme.yaml` + audio) under the soundpad root and are auto-discovered by `loadAllThemes`; `library` packs download ambience/SFX audio and merge their entries into `soundpad_library.yaml`. Downloaded music themes, ambience, and SFX appear in the Soundpad sidebar immediately (theme/library providers are invalidated on install).
- **Catalog source** — Manifest at `soundpacks/manifest.json` in the repo lists each pack (`id`, `kind`, `name`, `baseUrl`, `files`, optional `entries`). The launch catalog ships three music themes (Samurai, Medieval Meditation, Salute), four ambience packs (Rain, Crowd, Fireplace, Dungeon), and three SFX packs (Sword Slice, Arrow Swish, Door Creak).
- **Resilient fetch** — Downloads use the native `HttpClient` with a path-traversal guard and atomic `.tmp`→rename writes; a failed download rolls back its files. A missing manifest (404) shows an empty catalog rather than a false "you're offline" state, which is reserved for genuine network failures.

#### Notifications

- **Admin broadcast notifications** — Admins compose a notification (title + ordered content blocks) from a new "Notifications" admin tab and publish it to every user. Three block types: `markdown` (rendered rich text), `poll` (single- or multi-select question), and `input` (free-text prompt, multiline by default). Backed by new `notifications`, `notification_responses`, and `notification_reads` tables (migration 069). Writes go only through `SECURITY DEFINER` RPCs; RLS lets every user read published notifications while clients cannot write directly.
- **Inbox + unread badge** — A notification icon button with an unread-count badge sits in the hub. Users open an inbox dialog to read notifications and answer polls / inputs inline; one response row per user per notification, upsert-on-edit. Read tracking drives the badge.
- **Admin response viewer** — Admins open a per-notification responses dialog to see aggregated poll tallies and individual free-text answers. `notifications` + `notification_responses` are added to the realtime publication so the inbox and the response viewer update live.

#### Beta program

- **Involuntary beta-loss data guard (`BetaLossGate`)** — When a user loses beta access *involuntarily* (server-side inactivity sweep or admin revoke) rather than via the voluntary exit flow, the server-side cascade DELETE events arriving over realtime (or replayed on cold start) would previously wipe the owner's offline Drift copy of their own worlds. A per-user sentinel now marks the involuntary-loss state and makes CDC DELETE appliers skip purge/trash for rows the user *owns* (`owner_id == uid`). Worlds the user merely plays in (non-owner) are still purged normally on membership removal. Set the instant a `wasActive && !nowActive` transition is detected; cleared on successful beta re-enter.
- **Inactivity window 7 → 14 days** — `beta_inactivity_days()` now returns 14 (migration 070). The single `CREATE OR REPLACE` flows through both the daily `sweep_inactive_beta()` purge cutoff and the client-facing `get_beta_status().inactivity_days`; sweep scope, cron, and RPCs are otherwise unchanged.

### Upgrade notes

- **App version bump:** `9.4.0` → `9.5.0`.
- **Local DB:** schema v12, unchanged. No client migration.
- **New cloud migrations:** `069_notifications.sql` (notification tables + RLS + RPCs + realtime publication) and `070_beta_inactivity_14d.sql` (inactivity threshold). Apply via Supabase Dashboard → SQL Editor before / alongside the client rollout.
- **Pure additive schema.** Existing tables and data are unaffected.
- **Soundpacks:** no migration or new dependency. Requires `soundpacks/manifest.json` on the repo's default branch; the referenced audio already lives under `assets/soundpad/`.

### Known issues

- Soundpacks: no publishing/sharing of user packs (curated catalog only); no in-catalog uninstall — remove installed themes from the Soundpad sidebar as before.
- Carry-over from v9.4.0: full WYSIWYG custom-content editors still deferred; Tier-4 combat-tracker-dependent effects pending; D7 Drift v12 round-trip test harness pending.

---

## Dungeon Master Tool v9.4.0 — Thirteen New Themes, Google Fonts Per-Theme, Dynamic App Version, Heartbeat Service Refactor (Beta)

**Release date:** May 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v9.4.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Patch release on top of v9.3.0. Theme catalog nearly doubles: 13 new palettes ship alongside `google_fonts` integration so themes can pin their own typeface. `appVersion` is now resolved at runtime from the bundled pubspec via `package_info_plus`, so the admin heartbeat always reflects the real installed build instead of a hand-edited constant. Heartbeat itself moves out of `main.dart` into a dedicated service that pings on boot, on every `signedIn` / `tokenRefreshed` / `userUpdated` auth event, and on a 15-minute foreground timer (paused while backgrounded).

### Highlights

#### Theming

- **13 new theme palettes** — `obsidian` (volcanic glass, near-black slate + crimson edge), `sunset` (coral + amber on smoky plum), `nord` (arctic polar night + frost cyan), `rose` (cream pink + magenta pill chips, light theme), `neon` (cyberpunk hot magenta + cyan on near-black), `terminal` (green-on-black CRT), `scroll` (warm parchment + ink, light theme), `terra` (earthy clay), `goldenrod` (heraldic gold + ivory), `jade` (deep jade + bone), `vapor` (synthwave purple/pink), `mono` (pure greyscale), `carmine` (oxblood + cream). Brings the in-app palette picker count from 11 to 24.
- **Google Fonts per theme (`fontFamily`)** — `DmToolColors` gains an optional `fontFamily` field. When set, the theme builder resolves the family via `google_fonts` instead of falling back to the binary `useSerif` toggle, so palettes can ship distinct typefaces (e.g. monospace for `terminal` / `mono`, condensed serif for `scroll`).

#### Admin telemetry

- **Dynamic `appVersion` via `package_info_plus`** — `appVersion` was a hand-edited `const String` in `constants.dart`; every release required a code edit just to keep the admin panel honest. New `initAppVersion()` resolves the bundled pubspec version (Android/iOS/desktop) or the web build's `info.json` and overwrites the fallback before Supabase init, so `user_heartbeat` RPC carries the real installed build on the first ping.
- **`HeartbeatService` refactor** — Old inline `user_heartbeat` RPC in `_initSupabase()` only fired once at boot, missed late sign-ins, and would have paged the radio on backgrounded mobile sessions. New singleton `HeartbeatService` (instance API: `start()` / `stop()` / `send()`) subscribes to the Supabase auth stream and re-pings on `signedIn` / `tokenRefreshed` / `userUpdated`, runs a 15-min foreground timer via `WidgetsBinding` lifecycle observer, and cancels the timer when the app is paused/inactive so it doesn't wake the network for an idle heartbeat. `profiles.last_active_at` / `app_version` / `platform` stay populated across long sessions, late auth, and token refresh boundaries.

### Upgrade notes

- **App version bump:** `9.3.0` → `9.4.0`.
- **Local DB:** schema v12, unchanged. No client migration.
- **No new cloud migrations.** Pure client-side theme + telemetry work.
- **New runtime deps:** `google_fonts: ^6.2.1`, `package_info_plus: ^8.0.2`. `flutter pub get` required after upgrade.
- **`appVersion` is no longer `const`** — Code that imported it expecting a compile-time constant must treat it as a mutable `String` populated by `initAppVersion()` during bootstrap.

### Known issues

- Carry-over from v9.3.0: full WYSIWYG custom-content editors still deferred; Tier-4 combat-tracker-dependent effects pending; D7 Drift v12 round-trip test harness pending.
- Google Fonts at runtime fetch on first use when a system copy is not bundled; first launch on a fresh install may briefly render the fallback family before the network resolve completes.

---

## Dungeon Master Tool v9.3.0 — Class Tool Proficiencies, Weapon Mastery Picker Fix, Silent Auto-Grant Resolver Bugs, Drow 120 ft Darkvision, Formula-Driven Resource Pools (Beta)

**Release date:** May 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v9.3.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Patch release on top of v9.2.0. SRD 5.2.1 class tool proficiencies are finally wired through (Bard / Druid / Monk / Rogue), and three character-creation resolvers — Weapon Mastery, Extra Attack, resource pool grants (Rage, Bardic Inspiration, Ki, …) — get a silent-failure fix that had been hiding **all** auto-granted class effects on built-in SRD content. The two remaining SRD effect gaps close in this release as well: Drow Superior Darkvision now actually overrides the base 60 ft to 120 ft, and `count_formula` resource pool grants (Paladin Lay on Hands, Monk Ki, Cleric Channel Divinity, …) are evaluated end-to-end. Net effect: Barbarian / Fighter / Paladin / Ranger / Rogue L1 now show the Weapon Mastery picker, Fighter L5 shows the correct extra-attack count, Rage / Bardic Inspiration / Ki / Lay on Hands / Channel Divinity uses populate on the PC card with the right per-level max, and Drow PCs render with 120 ft darkvision.

### Highlights

#### Characters & SRD

- **Class tool proficiencies (SRD §1.5)** — Four classes finally pick up the tool proficiencies the SRD grants them. Bard L1 picker offers all musical instruments (cap 3), Monk L1 picker offers artisan's tools + musical instruments (cap 1), Druid L1 auto-grants Herbalism Kit, Rogue L1 auto-grants Thieves' Tools. Wizard step already had the picker UI; the data side was empty on every class until now. Resolver `Pass 8` extended to walk class-side `granted_tool_refs` (previously background-only). Wizard `buildSeedFields()` extended to seed class granted tools so the PC entity's `tool_proficiencies` list opens populated.
- **Weapon Mastery picker now appears for Barbarian / Fighter / Paladin / Ranger / Rogue at L1** — Two layered bugs were hiding the picker. (1) `_passesMasteryFilter` in [proficiencies_step.dart](flutter_app/lib/presentation/screens/characters/wizard/steps/proficiencies_step.dart) only handled Map-shape `category_ref`; the SRD pack-build's `_resolveRefs` rewrites `{_ref, name}` placeholders to String UUIDs before the resolver ever sees them, so every weapon failed the filter → `masteryWeaponIds` was empty → picker hidden. Filter now accepts either shape. (2) Even with the filter fixed, `masteryCap` was still 0 because the resolver's `_isAutoGranted` check matched only Map-shape `source_ref` — same shape mismatch, same silent failure.
- **Silent auto-grant resolver bug fixed across 3 resolvers** — `weapon_mastery_resolver`, `extra_attack_resolver`, and `resource_pool_resolver` all carried the same Map-only `source_ref` check, so every class auto-grant on built-in SRD content was invisible. The pack-build's two-pass `_resolveRefs` pipeline turns `{_ref, name}` placeholders into String UUIDs; resolvers now look up entities by UUID in addition to the legacy Map form. Side-effect fixes: Fighter L5 / L11 / L20 Extra Attack count now resolves to 2 / 3 / 4 as it should, and resource pools (Rage uses, Bardic Inspiration, Channel Divinity, Ki / Focus Points, Wild Shape, Lay on Hands, …) populate on the PC card at the right levels instead of staying blank until manual edit.
- **Drow Superior Darkvision (120 ft) now applies** — `_modifierAsEffect()` in [character_resolver.dart](flutter_app/lib/domain/services/character_resolver.dart) only forwarded a small whitelist of `granted_modifiers` kinds to `applyEffect`; `sense_grant` (plus `truesight_grant`, `blindsight_grant`, `condition_immunity_grant`, and the three `damage_*_grant` kinds) fell through to default and were silently dropped. Drow's subspecies modifier (`sense_grant` with `range_ft: 120`) now reaches the resolver's existing max-wins range logic, so Drow PCs render with 120 ft darkvision instead of the base 60 ft.
- **`count_formula` resource pool grants are now evaluated** — Paladin Lay on Hands (`paladin_level_x5`), Monk Ki / Focus Points (`monk_level`), Cleric Channel Divinity (`cha_mod_min_1`), and any other pool with a formula instead of a literal `count` / scaling table now resolve to the correct max in the level-up plan and on the PC card. The token evaluator (`paladin_level_x5`, `cha_mod_min_1`, `pb`, …) was already complete in `CharacterResolver` for full character resolution but the planner-side `resource_pool_resolver` intentionally skipped it for lack of context. Extracted the evaluator to a shared `count_formula.dart`, threaded `abilities` + `classLevels` through `planLevelUp` from the character editor and wizard, and per-side `classLevels` snapshots so prev/new deltas are correct (e.g. Paladin 4 → 5 shows Lay on Hands 20 → 25).

### Upgrade notes

- **App version bump:** `9.2.0` → `9.3.0`.
- **Local DB:** schema v12, unchanged. No client migration.
- **No new cloud migrations.** Pure client-side data + resolver fixes.
- **Existing characters are unaffected** until they are re-resolved (level-up, edit, re-open). The tool proficiency picker only fires on character creation; existing PCs without the granted tools can add them manually via the editor.

### Known issues

- Carry-over from v9.2.0: full WYSIWYG custom-content editors still deferred; Tier-4 combat-tracker-dependent effects pending; D7 Drift v12 round-trip test harness pending.

---

## Dungeon Master Tool v9.2.0 — Era Timeline Overhaul, Per-Location Maps, Beta Merge Hardening (Beta)

**Release date:** May 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v9.2.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Patch release on top of v9.1.0. World map era timeline becomes a full drill-in system: each location can carry its own nested pin/timeline data per era, with a fresh background image per era resolved straight off the location entity. Beta-enter no longer overwrites offline-only work with stale cloud rows — a dedicated merge service pushes local content cloud-first on first enter, gated by a per-user sentinel. Level-up dialog stops auto-committing on dismiss. Entity card stops crushing the name field next to the portrait on phones. Battle map background can be reused from a location's already-uploaded `battlemaps` field without re-uploading to R2.

### Highlights

#### World map & timeline

- **Epoch → Era rename, drill-in nested maps** — `MapEpoch` / `EpochWaypoint` renamed to `MapEra` / `EraWaypoint`. New `LocationMapData` holds per-location nested pin + timeline collections inside each era, so a location entity can have its own zoomed-in map with its own pins per era. Background image for the nested view comes from the location entity's `map_per_era[eraId]` (falls back to `map`), keeping image storage on the entity instead of duplicated in map state.
- **New `imagePerEra` field type** — Schema-driven image-per-era widget on location entities. DM uploads a different map image for each era and the world map picks the right one automatically when entering the era. New `_FB.image` / `_FB.imagePerEra` schema helpers with `mediaKindWire` plumbed through, so per-era map images count under the correct media quota kind.
- **Per-scope merge strategy on waypoint delete** — `DeleteWaypointDialog` now lists every scope that holds pin data (root world map + each location whose drilled map has pins in either era) so the DM picks merge / keep-left / keep-right independently per scope instead of forcing one strategy across the whole world.
- **Map breadcrumb + location pin preview** — New `map_breadcrumb_bar` and `location_pin_preview_card` widgets surface the current era + drill path and give pins a hover/tap preview before entering. `era_scroll_bar` replaces the old `epoch_scroll_bar`.
- **Battle map "From location" picker** — New `battlemap_picker_flow` lets the DM pick a battle map background from either a fresh device file *or* a location entity's `battlemaps` field. Location refs skip re-upload because they are already `dmt-asset://` refs counted under `MediaKind.battleMap`; `applyMapImage` is shared between the two sources so reused refs flow through the same decode/state pipeline.

#### Characters

- **Level-up dialog stops auto-committing on dismiss** — Previously any exit path (barrier tap, system back, X icon) committed the level up via `PopScope.onPopInvokedWithResult`. Now only the **Apply** button commits; barrier tap / back gesture / new **Cancel** button discard the staged choices and leave the character untouched.
- **Entity selector picks up bundled SRD rows** — Char-sheet relation fields (inventory, equipment) couldn't pick from the bundled SRD 5.2.1 Core rows (longsword, leather armor, …) because those rows live in the in-memory `builtinSrdEntitiesProvider`, not `entityProvider`. New `includeBuiltinSrd: true` flag merges them in for char-sheet pickers (map/session/mindmap pickers default to false to keep the ~7K SRD rows out of those lists). `EntityNameText` also falls back to the SRD map, so previously-picked SRD rows render with their real name instead of a raw UUID.
- **Entity card mobile layout** — On phones, the portrait gallery now stacks above the name/subtitle/description column instead of sitting beside it. The 200 px portrait was crushing the name field on narrow screens; tablet+ layouts are unchanged. The same vertical-stack pattern lands in the projection view.

#### Sync, beta & storage

- **Beta-enter merge service (PR-B1..B6)** — First-time beta-enter on a device used to race the cloud appliers: a stale cloud row from a prior beta session could land before local writes and silently wipe offline work (the "Aleseus" content-loss case). New `BetaEnterMergeService` pushes every piece of owned local content (worlds + their granular tables, orphan characters, personal packages) to the cloud *before* any cloud→local applier runs, with **local-wins** conflict policy on first enter. Gated by a per-user `BetaEnterGate` sentinel; `leaveBeta` clears the sentinel so a re-enter re-runs the merge.
- **Wipe guards in cloud appliers** — `CloudCatchupService`, `PersonalMirrorApplier`, `WorldReconciler` and the world / package repositories now consult the gate and skip applying empty/stale cloud snapshots while a merge is pending, so a partial sync race can no longer publish empty defaults that fan out to other devices.
- **`_saveToDb` merge-mode** — Repository save paths honour the gate too, shallow-merging cloud-derived rows onto local state during the merge window instead of overwriting.
- **`StartupSyncGate` reconciles before splash closes** — Already shipped in v9.1.0 for the worlds tab; v9.2.0 extends it to invalidate hub list providers after merge so a fresh sign-in lands on a populated hub without a manual refresh.
- **Migration 068 — beta quota actually at 100 MB** — `062_double_media_limits.sql` updated the wrong function (`get_beta_quota_bytes`) while every real caller reads `beta_user_quota_bytes()`, so the admin panel and storage checks were stuck at 50 MB. Migration 068 fixes `beta_user_quota_bytes()` to return 100 MB and drops the orphan function.

### Upgrade notes

- **App version bump:** `9.1.0` → `9.2.0`.
- **Local DB:** schema v12, unchanged. No client migration.
- **Cloud migration:** `068_fix_beta_quota_100mb.sql` — required to surface the correct 100 MB quota in the admin panel and storage checks. No data change beyond the function body.
- **No new Edge Function or Worker deploys** required for this release; v9.1.0's `beta_purge_with_cleanup` deploy is still the gate for full R2 + Supabase Storage cleanup on beta exit / admin revoke.
- **Stored map data** is forward-compatible: the JSON keys for `MapEra` / `EraWaypoint` / `LocationMapData` are new; old `MapEpoch` / `EpochWaypoint` worlds still load via the rename.

### Known issues

- Carry-over from v9.1.0: full WYSIWYG custom-content editors still deferred; remaining SRD effect gaps (Drow 120 ft superior darkvision, Tier-4 combat-tracker-dependent effects); D7 Drift v12 round-trip test harness pending.
- `imagePerEra` field type is only wired into the location entity schema; custom packages cannot yet declare their own per-era image fields through the JSON editor.

---

## Dungeon Master Tool v9.1.0 — Cross-Device Sync Hardening, Storage Cleanup, Map Persistence (Beta)

**Release date:** May 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v9.1.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

Patch release focused on cross-device reliability and storage hygiene on top of v9.0.0. Online worlds opened from a second device now populate Session, Mind Map and World Map tabs correctly; empty-state clobbers during the initial sync race no longer wipe cloud state; world map data persists across reopens via granular Drift mirrors; beta exit and admin revoke now fully purge Cloudflare R2 and all Supabase Storage buckets, not just DB rows.

### Highlights

#### Cross-device sync

- **Tabs no longer empty on second-device open** — Cloud settings blob was being stuffed under `data['settings']` while screens read top-level keys (`combat_state`, `mind_maps`, `map_view`, …). `_applySettingsRow` / `_applyWorldsEvent` now spread cloud subkeys to top-level with a blocklist for granular-table owners (entities/sessions/map_data) and identity fields. Pending-write merges are preserved subkey-by-subkey.
- **Screens re-initialise after cloud arrives** — `MindMapScreen` gained a `_consumedRealData` flag and `WorldMapNotifier` exposes `hasContent`. If first init happened against an empty Drift snapshot and the user has not edited yet, a revision bump now triggers re-init; user edits or real data still block clobber. `applyInitialState` early-return widened to also continue when only `mapData`/`sessions`/`settings` are populated.
- **Empty-state clobber guard** — A cross-device open used to surface empty defaults before cloud sync, and the first auto-save would write that empty state back to the cloud and fan it out. Three gates added: (1) `combatProvider._loaded` now requires either real `combat_state` or a `worldInitialSyncSettledProvider` signal so `session_screen`'s auto-create-encounter cannot publish a phantom "Encounter 1"; (2) `WorldMapNotifier.syncToCampaignData` only writes when init had real data or the user added content; (3) `MindMapScreen.deactivate` skips save when init was empty and the notifier is still empty.
- **Worlds tab populates on startup** — `StartupSyncGate` now runs `worldReconciler.reconcile()` after beta/auth ready and invalidates the three hub list providers (worlds, packages, characters) before the splash closes, so sign-in / cache-wipe / new-device opens no longer require a manual hub refresh. Stays inside the 8 s startup ceiling.

#### Storage & persistence

- **World map + sessions persist locally** — `world_map_data` and `world_sessions` have had Drift tables for a while but the campaign load path was only reading the `settings_json` dual-write, so a force-close or partial sync could lose the battle map image. `CampaignRepository` now exposes `saveMapData`, `saveSessions`, `saveSession`, `deleteSession` against the typed DAOs; `_loadFromDb` overlays the typed rows on top of `settings_json` (granular = source of truth); cloud appliers (`_applyMapDataRow`, `_applySessionEvent`, `_applySessionsList`) write through to disk too.
- **Full R2 + Supabase Storage cleanup on beta exit & admin revoke** — Previously the admin "Revoke" button only called `admin_revoke_beta`, leaving Supabase Storage (`campaign-backups`, `free-media`, `shared-payloads`) and Cloudflare R2 (`{userId}/`, `transient/{userId}/`) orphaned. Self-exit cleaned Supabase Storage but couldn't touch R2 from the client. Three-tier fix: (1) new Cloudflare Worker endpoint `POST /admin/purge-user` does cursor-paginated list + batch delete of both prefixes behind `ADMIN_TOKEN`; (2) new Supabase Edge Function `beta_purge_with_cleanup` orchestrates everything — verifies caller JWT, picks self-exit vs. admin-gate path, runs the corresponding RPC, sweeps the three Storage buckets with the service role, then calls the Worker; (3) Flutter `admin_beta_requests_remote_ds.revoke` and `beta_provider.leaveBeta` route through the Edge Function, with a legacy fallback on self-exit when the function is not deployed.

### Upgrade notes

- **App version bump:** `9.0.0` → `9.1.0`.
- **Local DB:** schema v12, unchanged.
- **No new SQL migrations.**
- **Deploy required for full beta-exit cleanup:** `wrangler deploy` (Worker) + `supabase functions deploy beta_purge_with_cleanup`. Edge Function secrets `R2_WORKER_URL` and `R2_ADMIN_TOKEN` must match the Worker's `ADMIN_TOKEN`. Without the deploy, self-exit still works via the legacy fallback but leaves R2 objects behind.

### Known issues

- Carry-over from v9.0.0: full WYSIWYG custom-content editors still deferred; remaining SRD effect gaps (Drow 120 ft superior darkvision, Tier-4 combat-tracker-dependent effects); D7 Drift v12 round-trip test harness pending.

---

## Dungeon Master Tool v9.0.0 — Online Play, Second Screen, Free Session Media, Admin-Gated Beta (Beta)

**Release date:** May 2026
**Downloads & source:** [GitHub release](https://github.com/elymsyr/dungeon-master-tool/releases/tag/v9.0.0) · [dungeon-master-tool.com](https://dungeon-master-tool.com/)

The biggest release since v8.0. The closed beta now powers full online play: every character of a beta member becomes online, worlds and packages can be published, and **only the DM needs a beta slot** for the whole table to play together. The DM second screen is live for all connected players (entity cards, world map, battle map, images) and players can now mark up the projected battle map. Cloud media is split into free vs. counted kinds and a shared transient pool means images and battle maps shared in a live session no longer count against your save quota. Beta enrolment moved to admin-reviewed requests with a slot cap of 90.

### Highlights

#### Online play (experimental)

- **All-characters-online on beta join** — Joining the beta auto-mirrors every character you own to your cloud account and unlocks "Publish online" on worlds and packages. Leaving the beta hydrates the rows back into local-only storage instead of dropping them, so a beta exit no longer destroys work (migration 057 + 064).
- **DM-only beta requirement** — Only the DM has to be a beta member. Players connect, claim characters, see live updates, and use the projected second screen without their own beta slot.
- **DM-driven second screen for every player** — The DM's projection output (entity cards, images, world map, battle map) replicates to every connected player's client. A per-world manifest stores the active view so a late-joining or reconnecting player catches up instantly. Player tab gained a "second screen" view that mirrors what the DM is projecting (migrations 059, 061, 062).
- **Player marks on battle map** — Players can now place rulers, circles and free strokes on the DM-projected battle map (battlemap_marks_protocol). Marks stream through CDC with optimistic ghost + 50 ms debounce.
- **Row-level online sync, F1–F12** — Outbox + change-bus + per-row CDC apply replaces the legacy blob mirror for worlds, characters, packages and projection state. Schema versioning, reference graph, LRU sweeper, prefetch/prewarm, fog externalisation, raw-path migrator and telemetry shipped together.
- **Shared real-time visibility** — World members see each other's character changes live; member CDC + character CDC use granular notifiers; MembersStrip surfaces who's online on the player tab.

#### Media & storage

- **Free vs. counted media** — Character portraits and world/package cover art now sync free of your beta quota. Entity images and battle map media count against it, with per-kind size limits and a separate counted-asset bucket (migrations 053, 058, 060).
- **Free session-media pool** — Images and battle maps shared during a live online session use a shared transient pool (100 MB/user, 10 GB global LRU). Sharing live content with players no longer eats into your personal cloud save (migration 065 + worker evict-sweep + admin-purge).
- **Doubled cloud media limits** for paid kinds (migration 062).
- **Marketplace cover updates** — Cover images on marketplace listings are now mutable and re-encoded with a dedicated cover-sync service (migration 056).
- **Cloud media cleanup on delete** — Deleting a character, world or package now sweeps the associated cloud images server-side (`EntityMediaCleanupService`); local cache is preserved.

#### Beta program

- **Admin-reviewed beta requests** — Beta enrolment is now a request → admin review → approve/reject flow with a "Beta Requests" admin tab. Slot cap raised to 90 (migrations 063, 066, 067).
- **Hard reset path** — Mass beta wipe is available to admins for emergency resets (migration 064).
- **Beta exit preserves your data** — `BetaExitPreserveService` hydrates owned worlds, orphan characters and personal packages into offline-only storage on leave, with CDC purge guards and a summary dialog of what stayed local vs. what was uploaded.

#### Characters & SRD

- **"~3 HP at level 1" bug fix** — Wizard wrote HP to `combat_stats` while editor/rest/level-up paths read top-level fields, so newly-created characters showed 0/0 and the first level-up landed them in the 3–6 band. HP now uses `combat_stats.{hp,max_hp}` as the single source of truth via `_readHp`/`_writeHp` helpers; level-up, short rest, long rest and damage flows are all aligned.
- **Locked HP, new Extra HP field** — `combat_stats.hp` / `combat_stats.max_hp` are now read-only in the character editor (mid-session damage/heal still goes through the combat tracker and rest buttons). A new top-level **Extra HP** field above Death Save Successes accepts a signed value (`+5`, `-3`, `0`) and propagates the delta to `max_hp` + current HP atomically.
- **Subclass skill picks** — `bonus_skill_pick_count` / `bonus_expertise_pick_count` on subclasses now seed the wizard's pending-choice pipeline (e.g. College of Lore L3 → 3 skill picks at higher-level start). Subclass auto-grants are gated by parent class level, so a level-3 subclass selection no longer fires its L6 features.
- **Berserker Mindless Rage as a mechanical grant** — L6 Mindless Rage now grants both the narrative trait and the `Mindless Rage` feat so the resolver actually walks its effects; condition-immunity-while-raging surfaces in ResolvedGrantsCard instead of staying narrative-only.
- **Higher-level start gold (SRD §1 "Starting at Higher Levels")** — Wizard now auto-adds the SRD higher-level GP bundle when starting above L1 (L5–10 +500, L11–16 +5 000, L17+ +20 000, plus 1d10×25/L5+ avg-fixed) instead of leaving it as advisory-only text.
- **Template re-apply preserves combat_stats subfields** — `applyTemplateUpdate` now shallow-merges Map fields so re-running a template against an existing character doesn't wipe HP/AC sub-values back to defaults.

#### App-wide

- **Unified debounce + tier-1 perf wins** — 5-tier SyncTier classifier, batched package_sync upsert+delete, combat event log capped at 500, startup AppIconImage swap, CDC race guard.
- **Offline guard** — Network-backed screens (feed, marketplace, messages, profiles, game listings) render a single "You're offline" placeholder via the new `OfflineGuard` widget + `guardedNetwork` helper instead of infinite spinners. Auto-recovers on reconnect; outbox writes hold and flush.
- **Mobile responsiveness** — Keyboard relayout fixes (K1/K3/K4), mention input fix (M1/M2), single-axis image decode for portraits and `AssetRefImage`.
- **Workspace + map fixes** — Battle-map snapshot + snapshot builder reworked; mind-map node rebuilds reduced; world-map notifier streamlined.
- **Soundpad sidebar rebuilt** — Layout and theming overhaul (≈670 LoC churn).

### Upgrade notes

- **App version bump:** `8.4.0` → `9.0.0`.
- **Local DB:** schema v12, unchanged. No client migration.
- **Cloud migrations 053 → 067** — All required, in order. Run via `supabase/migrations/`.
- **Beta members re-enrolled via request flow** — Existing beta slots are preserved; new members go through the admin-reviewed request.
- **No user action required for offline players** — Players connecting to a DM's world don't need a beta slot.

### Known issues

- **Custom content editors (full WYSIWYG)** — Still deferred; JSON editing remains the workaround for schemas and templates.
- **Remaining SRD effect gaps** — Drow 120ft superior darkvision still needs resolver `sense_grant range_ft` wiring; Tier-4 combat-tracker-dependent effects (aura predicates, advantage/disadvantage grants, on-hit extra damage, condition writers, pool spending automation) remain unimplemented.
- **D7 test harness** — Drift v12 round-trip test harness for the auto-migration path is still pending.
- **Online play is experimental** — Expect occasional desync; report cases via Settings → Report a bug.