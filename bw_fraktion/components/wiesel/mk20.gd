extends RefCounted

func definition(chassis) -> Dictionary:
    return {"id":"bw_wiesel_mk20", "title":"Wiesel 1 MK20", "card":"WIESEL MK20",
        "icon":"MK20.png", "note":"Light tracked vehicle with a 20 mm cannon. No passengers or missiles. Experimental: saves with this vehicle cannot be loaded.",
        "kind":Vehicle.Kind.BRADLEY, "tool":CommandLayer.Tool.BRADLEY,
        "price_factor":0.40, "crew":2, "fit":chassis.fit if chassis else Callable()}
