// Keeps the cameras of several maps the same, as @mapbox/mapbox-gl-sync-move 0.4.0 does (ISC,
// Copyright (c) Mapbox; see NOTICE).
import type { Map } from "../index";

/**
 * From now until the returned function is called, a move of one of `maps` is given to the others
 * (center, zoom, bearing and pitch, with `jumpTo`). The maps are not made the same at once: start
 * them with one camera. Padding, projection and terrain are each map's own.
 */
export function syncMaps(maps: Map[]): () => void {
  const moves = maps.map((map, i) => () => {
    // Not listening while the others move: their moves would come back, and would halt a flight.
    off();
    const camera = { center: map.getCenter(), zoom: map.getZoom(), bearing: map.getBearing(), pitch: map.getPitch() };
    maps.forEach((other, j) => j !== i && other.jumpTo(camera));
    on();
  });
  const on = (): void => maps.forEach((map, i) => map.on("move", moves[i]));
  const off = (): void => maps.forEach((map, i) => map.off("move", moves[i]));
  on();
  return off;
}
