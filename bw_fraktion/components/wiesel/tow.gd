extends RefCounted

func definition(chassis) -> Dictionary:
    return {"id":"bw_wiesel_tow", "title":"Wiesel 1 TOW", "card":"WIESEL TOW",
        "icon":"TOW.png", "note":"Anti-tank carrier with four TOW missiles. No cannon or passengers. Experimental: saves with this vehicle cannot be loaded.",
        "kind":Vehicle.Kind.BRADLEY, "tool":CommandLayer.Tool.BRADLEY,
        "price_factor":0.55, "crew":2, "fit":chassis.fit if chassis else Callable()}
