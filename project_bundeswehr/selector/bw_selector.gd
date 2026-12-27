extends Node

# DefiladeWorks discovers the profile on the mod entry node and creates this
# layer only for battles in which the picker resolved a Bundeswehr team.
# "Germany" would also activate the selector's legacy bundeswehr_blau models.
const PROFILE = {
    "id": "project_bundeswehr", "name": "Bundeswehr", "roster": 0,
    "order": 20, "needs": 1, "paint": 0,
    "line": "German forces with G36 rifles, Marder and Puma IFVs, and MARS II artillery.",
    "about": "Project Bundeswehr for two-sided Skirmish RTS. Choose Original for Flecktarn.",
    "layers": [["bw_selector.gd", 110]],
    "tables": {
        "preview.gd": {"SHOW": {"flag": "bw_flag.svg", "tank": "leopard.scn", "title": "Leopard 2"}},
        "flags.gd": {"NATION": "bw_flag.svg"},
        # Names only. Changing FIELD would replace the shared BLUE roster,
        # including the other team in NATO vs Bundeswehr.
        "roster.gd": {"NAMES": {
            1: ["TPz Fuchs", false], 2: ["Zetros", false], 3: ["MARS II", false],
            5: ["PzH 2000", false], 7: ["Leopard 2A7V", false], 9: ["Marder 1A3", false],
            10: ["Fuchs Ammo", false], 13: ["Gepard", false], 15: ["Tiger UHT", false],
            16: ["NH90 TTH", false], 19: ["Patria 6x6", false], 22: ["Dingo 2", false]
        }}
    }
}

var cfg
var sides := []

func setup(api, teams: Dictionary):
    var game = api.get_game()
    var mod = api.get_se().mods.get(PROFILE.id, {}).get("instance")
    if not is_instance_valid(mod) or not is_instance_valid(game) or api.is_online_mp():return
    if not mod.has_method("queue_selector_match") or not mod.is_in_group(&"defilade_factions"):return
    cfg = game.cfg
    for side in [0, 1]:
        if teams.get(side) == PROFILE.name:sides.append(side)
    if not sides.is_empty():mod.queue_selector_match(self)

func cleanup():
    # The selector also removes its layers temporarily while saving.
    # Invalidate a pending start, but leave a running session alone.
    cfg = null
    sides.clear()
