extends RefCounted

# A separate purchase on the native IFV chassis. The six seats are for
# soldiers ordered aboard in the match; the factory only charges the crew.
func definition(chassis) -> Dictionary:
    return {"id":"bw_puma_s1", "title":"Puma S1", "card":"PUMA S1",
        "icon":"Puma.png", "note":"30 mm MK30, MG4 and two MELLS missiles · 6 passengers",
        "kind":Vehicle.Kind.BRADLEY, "tool":CommandLayer.Tool.BRADLEY,
        "price":950, "crew":3, "fit":chassis.fit if chassis else Callable()}
