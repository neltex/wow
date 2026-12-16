# ElvUI Legion 7.3.5 custom build

This repository contains the customized ElvUI addon distribution. The features of
DejaCharacterStats and MinimapButtonFrame are integrated into ElvUI itself rather
than loaded as separate addons.

## Integrated features

- `ElvUI/Modules/integrated_adventure.lua` adds character-sheet stat rows using
  the Blizzard/PaperDoll stat renderers, plus the ElvUI-themed minimap icon drawer
  and related map/gear helpers.
- The minimap drawer is enabled by default (`unitframe.modern.minimapDrawer`).
  Character-sheet stat enhancements are enabled by default
  (`unitframe.modern.integratedStats`).
- Both settings are profile data in `ElvUI/Settings/Profile.lua`; disabling a
  feature does not require removing any addon files.

Install the `ElvUI` and `ElvUI_Config` folders together as usual for ElvUI. Do not
install DejaCharacterStats or MinimapButtonFrame alongside this build; their
functionality is supplied by ElvUI and running both implementations can cause
conflicts.
