extends SupplyNet

const MARS_PRICE := 1000.0
const TIGER_PRICE_FACTOR := 0.85

func unit_price(team: int, tool: int) -> float:
    if tool == CommandLayer.Tool.GRAD and team >= 0 and Game.faction_of(team) == Faction.Kind.BLUE:
        return MARS_PRICE
    # WEST orders the Apache through the same action as the eastern Hind.
    # Apply the discount after the game has calculated the team's current quote.
    var cost := super.unit_price(team,tool)
    if tool == CommandLayer.Tool.HIND and team >= 0 and Game.faction_of(team) == Faction.Kind.BLUE:
        return roundi(cost * TIGER_PRICE_FACTOR)
    return cost
