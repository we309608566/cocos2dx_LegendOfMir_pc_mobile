# UI-first port inventory (2026-12-13)

Target repository: `we309608566/cocos2dx_LegendOfMir_pc_mobile`

## Scope and rule

This phase ports and exposes the existing server-management UI before implementing business actions. UI presence is not evidence that the underlying operation works. Keep every original PC UI project and form buildable; do not replace the Windows management UI with an Android-style redesign. Add the user's separate Android client-settings UI as a distinct client feature.

Use the target repository's current Cocos server UI as the primary source of truth. Use `legend176/LegendOfMir2_VC` only as a visual/functional reference for original per-process windows and resource layouts; do not copy its server implementation or imply its programs already exist in the target.

## Confirmed UI already in target

Path: `server/Mir2Server/Mir2ServerProject/Mir2Server/`

- `Form1.cs` + `Form1.Designer.cs`: main WinForms shell. Menu includes Service (start, pause, exit) and Database (map, monster, item); tabs and rich-text log areas; player list and item selection controls; GM-like command textbox/button.
- `MapFrame.cs` + designer: map list and map name/path, monster config, portal config, minimap config fields.
- `MonFrame.cs` + designer: monster list and fields such as body id, movement/attack/cast timing, run flag and attribute/config references.
- `ItemFrame.cs` + designer: item list and fields for name/type/level/sprite/icon, HP/MP, physical/magic/tao attack and defense, critical, accuracy, dodge, luck, slash speed, description and requirement level.
- `CocosCom.cs` / `CocosConnecter.cs`: bridge from the WinForms UI to the Cocos native server module. This phase must not assume every visible control is fully wired or operational.

## Reference UI inventory

Reference repository: `legend176/LegendOfMir2_VC`, under `LegendOfMir2_Server/`.

Existing Windows resource/form projects include:
- `GameSvr/GameSvr.rc`, `GameSvr/ConfigDlgFunc.cpp`, `GameSvr/MainWndProc.cpp`
- `LoginSvr/LoginSvr.rc`, `LoginSvr/ConfigDlgFunc.cpp`, `LoginSvr/MainWndProc.cpp`
- `LoginGate/LoginGate.rc`, `LoginGate/ConfigDlgFunc.cpp`, `LoginGate/MainWndProc.cpp`
- `SelGate/SelGate.rc`, `SelGate/ConfigDlgFunc.cpp`, `SelGate/MainWndProc.cpp`
- `GameGate/GameGate.rc`, `GameGate/ConfigDlgFunc.cpp`, `GameGate/MainWndProc.cpp`
- `DBSvr/DBSvr.rc`, `DBSvr/ConfigDlgFunc.cpp`, `DBSvr/MainWndProc.cpp`
- `AdminCmd/AdminCmd.rc`, `AdminCmd/AdminCmd.cpp`

These are reference UI resources, not proof that all these separate executables or subsystems are implemented in the Cocos target. Map each reference screen to an actual target screen or mark it as a missing-UI placeholder; do not invent backend processes.

## UI migration checklist

1. Preserve and inventory the target WinForms main window, menus, tabs, log panes, player list and GM command surface.
2. Expose the existing map, monster and item configuration forms without changing their data/behavior semantics.
3. Extract the reference server windows' visible menus, dialogs, fields, list columns, toolbar actions and status areas into a screen-by-screen UI specification.
4. Add missing screens as UI-only forms/pages, visibly marked `未接入` where no target implementation exists.
5. Add a distinct Android client settings page: server host default `127.0.0.1`, port default `7000`, resource root default `mir2`. This is client connection/resource configuration, not server process configuration.
6. Keep the PC WinForms management UI and its project intact. Any future cross-platform UI work must be additive and must not remove the PC UI.
7. No business operation is considered implemented merely because its button, menu item or configuration field is visible.

## Initial gap classification

- Existing UI: main shell/logs/player & command surface; map, monster and item forms.
- Needs reference extraction: original per-process server configuration dialogs, service status/list panels, gateway configuration, login/server-list configuration, database management dialogs, AdminCmd/GM command surface.
- Not yet established: which reference-only screens map to actual target subsystems, which controls are connected end-to-end, and which are stale/inert. Verify source call paths before assigning implementation status.

## Acceptance for this phase

- A complete screen inventory exists, with each screen classified as existing / UI-only placeholder / not applicable to target architecture.
- Original PC forms/resources remain in the repository and are not deleted.
- Missing screens can be opened and visually inspected without requiring live server functions.
- UI-only actions are clearly marked and do not issue fake commands.
- No claim of service functionality, protocol compatibility, or successful server operation is made in this phase.
