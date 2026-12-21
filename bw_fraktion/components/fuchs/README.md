# TPz Fuchs

Offline DefiladeSE companion to the Marder mod. Copy this folder to mods/bundeswehr_fuchs and reload mods. Select the western Utility Vehicle. The APC retains its original transport, ammunition, crew, damage, movement, collision and audio settings. The utility variant has no roof gun. Only the model, animations and UI change. The original vehicle script controls all gameplay. The wheels, front two steering axles, and rear doors follow game state.

The rear doors follow the original ramp, passenger movements, active bearers, incoming captives and changes in wounded or prisoner counts. They close on departure. Transfer events appear in the DefiladeSE log.

The western Ammo Truck also uses the Fuchs model, wheels, icons and portrait. It retains its original name, tooltips, supply logic and vehicle settings.

## Attribution

[TPz Fuchs](https://sketchfab.com/3d-models/tpz-fuchs-81658d958dd941bf9d03ad7394933afe) by [42manako](https://sketchfab.com/42manako), [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/). The model and its rendered icon are for noncommercial use. Changes include axis conversion, centered hull, removal of the weapon assembly, articulated wheel and door pivots and a preview render. No endorsement implied.

Rebuild from the original download with Python and NumPy using `python werkzeug/fuchs.py path/to/tpz_fuchs.glb`. Generate the icon with `node werkzeug/fuchs-icon.cjs` and Playwright installed.
