# TPz Fuchs

The Fuchs replaces the western Utility Vehicle. The APC retains its original transport, ammunition, crew, damage, movement, collision and audio settings. The utility variant has no roof gun. Only the model, animations and UI change. The original vehicle script controls all gameplay. The wheels, front two steering axles, and rear doors follow game state.

The rear doors follow the original ramp, passenger movements, active bearers, incoming captives and changes in wounded or prisoner counts. They close on departure. Transfer events appear in the DefiladeSE log.

The western Ammo Truck also uses the Fuchs model, wheels, icons and portrait. It retains its original name, tooltips, supply logic and vehicle settings.

Rebuild from the original download with Python and NumPy using `python tools/fuchs.py path/to/tpz_fuchs.glb`. Install Three.js, Playwright and Edge, then run `node tools/fuchs-icon.cjs` to generate the icons.

[Model credits](../../CREDITS.md#tpz-fuchs)
