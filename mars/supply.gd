extends SupplyNet

const MARS_PRICE := 1200.0

func unit_price(team: int, tool: int) -> float:
    if tool == CommandLayer.Tool.GRAD and team >= 0 and Game.faction_of(team) == Faction.Kind.BLUE:
        return MARS_PRICE
    return super.unit_price(team,tool)
