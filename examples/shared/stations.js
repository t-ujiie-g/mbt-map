// The Yamanote Line's stations as a clustered GeoJSON source (positions rounded
// to about 10 m): circles sized by the number of stations in each cluster, its
// count as a label, and a click on a cluster zooming to where it breaks apart.

// [name, longitude, latitude, the year it opened]
const POINTS = [
  ["東京", 139.7671, 35.6812, 1914], ["有楽町", 139.7631, 35.6751, 1910], ["新橋", 139.7583, 35.6663, 1909],
  ["浜松町", 139.757, 35.6555, 1909], ["田町", 139.7476, 35.6457, 1909], ["高輪ゲートウェイ", 139.7405, 35.6355, 2020],
  ["品川", 139.7387, 35.6285, 1872], ["大崎", 139.7284, 35.6197, 1901], ["五反田", 139.7236, 35.6262, 1911],
  ["目黒", 139.7157, 35.6339, 1885], ["恵比寿", 139.7101, 35.6467, 1901], ["渋谷", 139.7016, 35.658, 1885],
  ["原宿", 139.7027, 35.6702, 1906], ["代々木", 139.702, 35.6831, 1906], ["新宿", 139.7006, 35.6896, 1885],
  ["新大久保", 139.7003, 35.7012, 1914], ["高田馬場", 139.7038, 35.7126, 1910], ["目白", 139.7066, 35.7212, 1885],
  ["池袋", 139.7109, 35.7295, 1903], ["大塚", 139.7286, 35.7317, 1903], ["巣鴨", 139.7393, 35.7334, 1903],
  ["駒込", 139.7468, 35.7365, 1910], ["田端", 139.7608, 35.7381, 1896], ["西日暮里", 139.7668, 35.732, 1971],
  ["日暮里", 139.771, 35.7278, 1905], ["鶯谷", 139.7781, 35.7214, 1912], ["上野", 139.7774, 35.7141, 1883],
  ["御徒町", 139.7748, 35.7074, 1925], ["秋葉原", 139.7731, 35.6984, 1890], ["神田", 139.7708, 35.6918, 1919],
];

export const STATIONS = {
  type: "FeatureCollection",
  features: POINTS.map(([name, lng, lat, opened]) => ({ type: "Feature", properties: { name, opened }, geometry: { type: "Point", coordinates: [lng, lat] } })),
};

/** The stations open by the end of `year` (all of them with Infinity). */
export const stationsOpenBy = (year) => ({ ...STATIONS, features: STATIONS.features.filter((f) => f.properties.opened <= year) });

/** The last year the clustered source shows (the time slider's), which every new style keeps. */
export const shownYear = { until: Infinity };

/** The source: the stations open by `shownYear`, in clusters of 50 px up to zoom 14. */
export const stationsSource = () => ({ type: "geojson", data: stationsOpenBy(shownYear.until), cluster: true, clusterRadius: 50, clusterMaxZoom: 14 });

/** The stations unclustered, for the heatmap. */
export const STATIONS_HEAT_SOURCE = { type: "geojson", data: STATIONS };

/** How densely the stations lie (a heatmap, an overlay), fading out as the map zooms in. */
export function stationHeatLayer(metadata) {
  return {
    id: "stations-heat", type: "heatmap", source: "stations-heat", metadata,
    paint: {
      "heatmap-radius": ["interpolate", ["exponential", 2], ["zoom"], 10, 12, 16, 400],
      "heatmap-intensity": ["interpolate", ["linear"], ["zoom"], 10, 0.6, 16, 1.5],
      "heatmap-opacity": ["interpolate", ["linear"], ["zoom"], 12, 0.7, 17, 0.2],
    },
  };
}

/**
 * The layers (overlays, kept across basemaps): clusters, their counts, and single stations as the
 * sprite's icon (their `text-color` only names their color for the legend).
 */
export function stationLayers(metadata) {
  const clustered = ["has", "point_count"];
  return [
    {
      id: "stations-cluster", type: "circle", source: "stations", filter: clustered, metadata,
      paint: {
        "circle-color": "#5a9e3a",
        "circle-opacity": 0.85,
        "circle-radius": ["step", ["get", "point_count"], 12, 5, 16, 10, 22],
        "circle-stroke-width": 2,
        "circle-stroke-color": "#ffffff",
      },
    },
    {
      id: "stations", type: "symbol", source: "stations", filter: ["!", clustered], metadata,
      layout: { "icon-image": "station", "icon-size": ["interpolate", ["linear"], ["zoom"], 11, 0.8, 16, 1.3], "icon-allow-overlap": true },
      paint: { "text-color": "#5a9e3a" },
    },
    {
      id: "stations-count", type: "symbol", source: "stations", filter: clustered, metadata,
      layout: { "text-field": "{point_count_abbreviated}", "text-size": 12, "text-allow-overlap": true },
      paint: { "text-color": "#ffffff" },
    },
  ];
}

/** A click on a cluster eases the map to the zoom at which it breaks apart, centered on it. */
export function zoomIntoClusters(map) {
  map.on("click", "stations-cluster", async (e) => {
    const f = e.features[0];
    const zoom = await map.getSource("stations").getClusterExpansionZoom(f.properties.cluster_id);
    map.easeTo({ center: f.geometry.coordinates, zoom });
    window.__clusterZoom = zoom;
  });
}
