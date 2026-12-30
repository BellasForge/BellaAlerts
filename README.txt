Bella's Alerts 1.9 (Forever edition)
================
This package is for World of Warcraft Forever 1.60.1 (interface 16001).

Install:
1. Close WoW. Extract the BellaAlerts folder into _forever_\Interface\AddOns
   and enable the addon at character selection.
2. Open Options > AddOns > Bella's Alerts, or enter /bellaalerts.
3. Search localized text or ERR_* names. Choose a category by clicking the category
   button. The list is paginated. Message templates are presented as readable text
   with descriptive placeholders, not internal error codes.
4. Each row's Visible/Hidden button reports the selected state and toggles it.
   Hide combat spam is an optional starting preset (cooldowns and resource-related
   messages). Keep all removes all custom selections. The changes are saved when
   you reload or log out.
5. Use Apply & Reload, or type /reload. New choices take effect after reload.

What it does:
- Uses Blizzard's native UIErrorsFrame:SetMessageTypeEnabled per message ID.
- Lists only selected native on-screen alert types, not the entire ERR_* registry.
  The starting catalog comes from explicit Blizzard UIErrorsFrame throttle/
  blacklist tables and corroborated red on-screen errors. It can learn additional
  non-chat alert types when a readable native UI_ERROR_MESSAGE actually occurs.
  Localized labels are shown; stable keys, not numeric IDs, are saved account-wide.
- Version 1.2 removes the old chat-tab/progress catalog and prunes corresponding
  old selections on startup. Reinstall only while WoW is closed, then log in
  normally: Blizzard initializes its native alert defaults again, and BellaAlerts
  applies only retained settings. No chat state or channel is changed.
- A newly installed copy starts with no custom filters. Visible respects Blizzard's
  default display behavior, including any errors the client already hides.
- Explicitly hidden game messages also silence their accompanying vocal/sound
  notification if the native UI normally plays it.
- An allowed alert can share its ID with a yellow on-screen alert. Hiding it
  suppresses that native alert type; never chat-tab output. Broad generic
  SYSMSG/system types, quest progress, social/chat, currency or loot
  announcements, third-party addon messages, external warnings without their own
  native ID, raid/boss warnings, popups and private/chat messages are not listed.
- No combat API changes, frame replacement, hooks, polling, or attempts to force
  a Blizzard-hidden message back on. Choices apply at login/reload to avoid
  potentially tainting native repeat-flashing code. Disable similar error-filter
  addons if their settings overlap.
- Additional native red error IDs are learned using stable metadata only;
  unknown/secret message payloads are not stored. No player names, dynamic message text, or combat logs are saved.

Verified against the Blizzard UI source snapshots for Forever (1.60.1).
Regression tests use a mocked client. No live client is included in these tests.

1.1: Fixed tooltip argument crashes in current Forever and Retail clients;
normal rows display localized message text and descriptive categories.

1.2 evidence: the shipped UIErrorsFrame code in Gethe/wow-ui-source (forever and
live), plus the UI_ERROR_MESSAGE documentation (inventory full, range) and
Wanderer's specific targeting/facing errors. The complete ERR_* registry does
not identify chat versus screen delivery; therefore only these seeded types
or actual readable native red error events qualify. This is intentionally not
an exhaustive list of every possible alert in the game.

1.3: Distinct Forever and Retail archives, retaining the BellaAlerts folder
and BellaAlertsDB settings. Generic argument-only alerts are excluded from
both editions, including newly discovered ones. The five reported rows came
from the native Totems, Reagents, Spell Failed, Shapeshift Form and Equipped
Item Class message IDs (their localized templates are only %s). Other
meaningful sentences containing a descriptive placeholder still work.

Forever additionally excludes non-existent modern resource bars (Chi, Runes,
Runic Power, Holy Power, Arcane Charges, Insanity, Lunar Power, Maelstrom,
Fury, Pain and Essence) and flying restriction alerts. Mana, rage, energy,
combo points, health, pet Focus, and physical Soul Shards remain relevant.
Sources: Blizzard Forever class deep dives (Paladin, Hunter/Druid,
Rogue/Warlock, Priest/Warrior, Mage/Shaman) and the UI_ERROR_MESSAGE
GlobalString index on Warcraft Wiki. Retail keeps all supported resource
types and the flying restriction alert.

1.4: Individual buttons show status (Visible or Hidden). The existing bulk
buttons and alert-filtering behavior are unchanged.

1.5: Standardized settings portrait with Bella's original concept art, in
the same header size and placement as BellaFrames. Header controls are
positioned below the image; filter behavior and all settings are unchanged.

1.6: Removed the settings portrait and restored the compact layout.
      Addon-list icon, filtering behavior and saved choices are unchanged.

1.8: Refreshed Settings-only Bella suite branding and colors; functionality unchanged.

1.9: Standardized Settings heading; removed category moon prefix.
