# Commands

The full command list. `AGENTS.md` §1 has the few every session needs (the validation loop, build, test, size, the pack test). A golden compares mbt-map with a reference implementation; "must stay …" is its pass condition.

## MoonBit

Run from the repository root:

```sh
moon check --target all          # type-check every backend (wasm, wasm-gc, js, native)
moon test --target all           # all tests on all backends
moon test <pkg-dir> --target all # one package, e.g. moon test core
moon test <pkg-dir> -F "glob"    # filter tests by name
moon test <pkg-dir> -u           # update snapshots (single target only; -u fails with --target all)
moon fmt && moon info            # before committing; regenerates pkg.generated.mbti
```

## npm package

Run from `npm/`:

- `npm ci && npm run build` writes `dist/` (index.js + .d.ts, worker.js, mbt-map.wasm).
- `npm run size` checks the gzip budgets of VISION §2 (rows in `npm/scripts/size.mjs`).
- `npm test` runs the unit tests (`npm/test/*.test.ts`, `element/*.test.ts` and the `*.test.mjs` of `worker/js`, `geojson_worker/js`, `wasmio/js`, `data_worker/js`) with Node type stripping, so modules under test must be import-free or import other files with their extension (`./images.ts`, `./style.ts`, `./urls.ts`, `./camera.ts`). `worker/js/wasm.test.mjs` instantiates `dist/mbt-map.wasm` (the display worker's input bounds), so build first.
- `worker/js/mirror.test.mjs` checks the constants JS mirrors from MoonBit (`KIND_*`, `LAYER_ENTRY_WORDS`, `ENTRY_*`, label columns).

## Benchmarks and goldens

Run from `bench/` (Node + Playwright), after `npm ci && npx playwright install chromium firefox webkit`.

- Bench entry points that import TypeScript or MapLibre sources run through `node lib/run-bundled.mjs <entry>`; the MoonBit side of every mvt/tess bench is the single export package `bench/entry`.
- Results go to `bench/results/*.json`; numbers in PROGRESS.md must come from there (VISION §2: never claim "fast" without a reproducible script).
- Performance runs (`*:node`, `*:browser`, `render`, `cesium`, `draw:many`, `draw:setdata`) are never run in parallel and count only on the M2 dev machine (`AGENTS.md` §2 and §5).
- Release check: `node lib/release.mjs vX.Y.Z` (tag, versions and CHANGELOG agree; `npm test`'s `release.test.mjs` checks the versions and CHANGELOG without a tag; [RELEASING.md](RELEASING.md)).

### Fixtures, tooling, serving and packaging

- `npm run fixtures`: download GSI tiles, verify against sha256 manifest.
- `npm test`: Node tests for bench tooling (lib/*.test.mjs).
- `npm run example`: serve the repo on 127.0.0.1:8080 (the dev pages bench/pages/{basic,terrain} need only this).
- `npm run examples`: also pack npm/ into examples/{html,element,react} and bench/npm/pages/ (bench/npm/prepare.mjs), then serve /examples/.
- `npm run moonbit:style`: regenerate the MoonBit API's typed layer and source functions (moonbit/mbtmap/style/*.g.mbt) from the pinned style-spec's v8.json, then `moon fmt`; `npm test` fails while they are stale.
- `npm run mutation -- <package dir>…` (e.g. `ports/pbf`): mutation testing of MoonBit packages (bench/mutation/run.mjs). In a throwaway git worktree of HEAD overlaid with the package as it is on disk, it applies one small change at a time (a comparison or arithmetic operator swapped, `&&`/`||`, a literal flipped or nudged, an `if` condition forced; bench/lib/mutants.mjs) and runs the package's tests. It prints the changes no test noticed and the tests that are the only one to catch nothing, and writes bench/results/mutation-<package>.json. `--sample=150` (default; 0 runs every mutant), `--seed=1`, `--target=wasm-gc` (whitebox tests a package keeps off wasm-gc, such as `worker`'s, count only on another target), `--files=a.mbt,b.mbt` (mutate those files only; writes bench/results/mutation-<package>-<files>.json), `--list` (print the mutants only). No pass condition: a survivor is a test gap, an equivalent change or dead code, decided by reading it. About 0.3 s per mutant; not part of CI.
- `npm run site`: the GitHub Pages site into _site/ (site/ home pages, docs/*.md through marked, npm/dist once as lib/, the examples on it); serve it with `npm run example` at /_site/. Published by .github/workflows/pages.yml on a v* tag or by hand.
- `npm run bundlers`: mbt-map under bundlers (bench/bundlers/run.mjs): packs npm/, installs the tarball and pinned versions of Vite, webpack, Rollup, esbuild and Parcel into a temporary directory outside the repository (downloads them from npm; not part of CI) and checks in Chromium, for each dev server and build, that the map draws, a query finds its features and mbt-map/analysis, mbt-map/data (with a CRS) and mbt-map/geodesic answer; builds served from another origin too. Parcel's rows are known failures (it must stay "serve unbundled", which is checked); `-- --only=vite,webpack`, `--no-build` (dist/ as it is), `--keep` (leave the projects). Writes bench/results/bundlers.json.
- `npm run npm:pack`: build + npm pack npm/, install it there, check examples and test pages in Chromium (CI runs this; `-- --browser=firefox|webkit` runs them in Firefox or WebKit, as CI's `pack firefox …` / `pack webkit …` jobs; `--only=a,b` / `--except=a,b` pick checks by name; `--no-prepare` reuses the last packing).

### Engine: decode, tessellation, rendering speed

- `npm run maplibre:parse`: MapLibre WorkerTile.parse baseline.
- `npm run maplibre`: MapLibre first-render / frame-time / bundle-size baseline.
- `npm run mvt:golden`: mvt vs @mapbox/vector-tile on all fixtures (must stay 35/35).
- `npm run mvt:node`: mvt decode bench in Node.
- `npm run mvt:browser`: same, inside a module Worker in Chromium/Firefox/WebKit.
- `npm run tess:golden`: fills vs MapLibre's classifyRings + earcut on all fixtures (must stay 35/35).
- `npm run tess:node`: decode + tessellation vs MapLibre WorkerTile.parse in Node.
- `npm run tess:browser`: same, inside a module Worker in Chromium/Firefox/WebKit.
- `npm run subdivision:golden`: tess's globe subdivision vs MapLibre 6.16's subdividePolygon / subdivideVertexLine on GSI polygons and lines and seeded random ones, poles and zoom 0 included (must stay 0 differ).
- `npm run worker:browser`: worker process_tile per fixture, cold and warm, in three browsers.
- `npm run render`: mbt-map vs MapLibre: first render, frame CPU, bundle sizes (same style); node render/run.mjs --labels adds the label layers, --line-labels contour labels along lines.

### Styles, sources and the map

- `npm run style:golden`: style rendering vs MapLibre 6.16 pixel by pixel, a small style per scene (bench/style/scenes.mjs; each scene's limits must hold).
- `npm run padding:golden`: map padding (`setPadding`) moves the picture: mbt-map's frame under a padding vs its frame without, moved by the padded center's offset, on terrain, with extrusions and on the globe; the center drawn at the padded center, `getPadding`, and eased, flown and fitted moves under padding (mean 0.05, p99 1, 1e-6 px must hold).
- `npm run style:public`: the public styles vs MapLibre 6.16 pixel by pixel on tiles of their schema for the GSI area: OpenMapTiles' on OpenFreeMap's (bench/fixtures/ofm-planet), @protomaps/basemaps' five flavors on a Protomaps build (bench/fixtures/protomaps); symbol layers left out; each scene's limits must hold.
- `npm run style:compat`: public styles (bench/style/public-styles.mjs, pinned by sha256) read with every request refused: what mbt-map leaves out of each.
- `npm run expression:golden`: expressions vs style-spec 26.5.0's createExpression on GSI features, legacy filters/functions vs its convertFilter/convertFunction (must stay 0 problems).
- `npm run color:golden`: style's parse_color vs style-spec 26.5.0's parseCssColor: named, hex, rgb() and hsl() in every syntax (must stay 0 differ).
- `npm run fields:golden`: Map.evaluateExpression (the field editor's expressions) vs style-spec 26.5.0's createExpression(...).evaluate on GSI features as GeoJSON: value-typed expression cases and field formulas (must stay all identical).
- `npm run raster:golden`: raster sources and paint vs MapLibre 6.16, pixel by pixel, also on the globe (needs the gsi-std and gsi-std-world fixtures); the tile URLs both request.
- `npm run pmtiles:golden`: PMTiles archives read by worker/js/pmtiles.mjs vs pmtiles 4.5.0, and drawn vs MapLibre from the files.
- `npm run labels:golden`: label placement vs MapLibre 6.16 in Chromium: the labels shown, their anchors (text-variable-anchor), icons and their boxes, and glyphs along lines (GSI contours), same tiles and camera (must stay all identical).
- `npm run labels:atlas`: the glyph atlas over a long session: Liberty on ofm-planet with CJK labels changed step by step; no "atlas is full", the last step drawn as in a fresh page.
- `npm run query:golden`: queryRenderedFeatures / querySourceFeatures vs MapLibre 6.16 in Chromium, same tiles and camera (must stay all identical).
- `npm run track:golden`: project / unproject / Map.track's `covered` on terrain vs MapLibre 6.16 (Mt Fuji DEM as Terrarium; must stay within 1e-6 px and agree).
- `npm run export:golden`: Map.toBlob: parts joined vs drawn whole, pixelRatio 1 vs the canvas, 2x raster vs MapLibre on a 2x screen.
- `npm run camera:golden`: core's camera math vs MapLibre's Camera in Node with frozen time (constrain, project, unproject, custom layer matrices, getBounds, cameraForBounds, easeTo, flyTo, each also under map padding, and the padding of moves; must stay within 1e-6 px, 1e-7°, 1e-8 zoom).
- `npm run globe:golden`: globe's camera vs MapLibre 6.16's globe projection in Node with frozen time (constrain, project, occlusion, unproject, matrices, getBounds, cameraForBounds, easeTo, flyTo, gestures, inertia, coveringTiles, each also under map padding; the transition taken from the zoom each frame; must stay within 1e-6 px, 1e-7°, 1e-8 zoom and give the same tiles).

### GeoJSON sources

- `npm run geojson:golden`: tiler vs @maplibre/geojson-vt, every tile in range (js in full, wasm-gc by hash; must stay 0 differ).
- `npm run cluster:golden`: tiler's ClusterIndex vs geojson-vt's ClusterTileIndex: tiles, expansion zooms, children, leaves (must stay 0 differ).
- `npm run geojson:diffs`: tiler's updates vs @maplibre/geojson-vt 6.3.0's updateable index after seeded updateData diffs: every tile in range, ids, properties and order (js in full, wasm-gc by hash), clusters and clusterProperties too (must stay 0 differ). An update that removes all properties and adds some is handed to geojson-vt as `removeProperties` of every key plus the adds (`forReference`): its `applyPropertyUpdates` drops the adds, and tiler follows MapLibre's `applySourceDiff` there.
- `npm run geojson:update-node`: setData vs updateData in the GeoJSON worker's wasm and in geojson-vt, a few properties or one geometry on GSI features, tiles recut.
- `npm run geojson:update`: updateData's diffs (npm/src/geojson-diff.ts) vs MapLibre 6.16's applySourceDiff / mergeSourceDiffs and the tiles its GeoJSONSource reloads (must stay all identical).
- `npm run geojson:node`: GeoJSON read + index + tiles vs geojson-vt in Node (also geojson:browser).

### UI and drawing

- `npm run ui:golden`: mbt-map/ui controllers vs MapLibre 6.16's controls: scale bars, zoom buttons, attributions, geolocation (fake Geolocation), legend colors.
- `npm run sync:golden`: mbt-map/ui's syncMaps vs @mapbox/mapbox-gl-sync-move 0.4.0 in Node on mocked maps: every call each makes (on, off, the camera read, jumpTo and its camera), in order, for 200 random moves on 2, 3 and 5 maps and after stopping (must stay 0 differ).
- `npm run print:golden`: mbt-map/print's PDFs, made in Chromium and read by other implementations: `qpdf --check` (structure), PDF.js 6.5.438 (the page, its images' pixels) and poppler's `pdftocairo` (its rendering). The engine's see-through pixels blended over white as the browser blends them (a globe with clear space around it: within 2 levels but for 50 pixels), the print worker alone on a 701 × 503 pattern with see-through pixels (lossless: must stay 0 differ, embedded and rendered; JPEG: mean under 4 levels; as an overlay: its straight colors embedded must stay 0 differ where not clear, and drawn on the white page within a level of the image on white), then pages through `toPDF`: A4 with all its furniture (where poppler draws the frame, legend swatches and scale bar) and A3 at 300 dpi both ways (the map image embedded as `renderMap` draws it: lossless under 0.1% of pixels differing, JPEG a mean under 4 levels; sizes and times are a measurement), the A4 page as paths (`vector: true`; drawn by poppler, at most 0.1% of the map more than 64 levels from its image), A3 at 300 dpi as paths (a measurement), seams (one polygon over every tile of a black background, turned, at a zoom whose tile edges fall inside pixels: opaque, every pixel must stay within 2 levels of the land's; see-through, within 20 levels) and the refusal of a tilted map, and the A4 page with its text in Lato and in M PLUS 1p: pdf.js and `pdftotext` read the strings back (those the font cannot draw stay images), each is as wide as HarfBuzz's advances make it (within 0.01 mm), poppler's ink is on its line and `pdffonts` lists an embedded CID TrueType subset with a Unicode map. Needs `qpdf` and poppler (`brew install qpdf poppler`) and the `fonts` fixture; `-- --keep` leaves the PDFs.
- `npm run print:fonts`: the print module's font reading and subsetting (`sfnt`, through print.wasm in Node) against HarfBuzz (harfbuzzjs 1.6.4), for Lato and M PLUS 1p. Every character of the font: its glyph and advance must stay 0 differ (the characters left to images by `sfnt/script.mbt` aside). Subsets of sample strings and of every glyph against hb-subset with the same glyphs (outline of glyph 0 kept, no layout closure): `cvt`, `fpgm`, `prep`, `head`, `hhea`, `hmtx`, `maxp`, `post` and every glyph's bytes must stay 0 differ, where HarfBuzz cuts the zeros a font pads a glyph with and the print module keeps them (`padded`; `glyf` and `loca` are then compared glyph by glyph); the file's and tables' checksums must hold. 400 damaged copies of each font must be read or refused with a message, never trap. Writes bench/results/print-fonts.json.
- `npm run time:step`: a time slider's step (`setFilter` with the next extent until `idle`, and the call alone) in mbt-map and MapLibre, on GeoJSON points (1,000 to 100,000), eight layers of 10,000 points stepped through `applyTimeFilter`, and the z14 vector tile fixtures; it says when the engines draw different features. A measurement, on the dev machine alone (bench/results/time-step.json).
- `npm run draw:golden`: mbt-map/draw vs terra-draw 1.37 on MapLibre: the same clicks in each mode, shapes compared.
- `npm run draw:many`: pointer moves while drawing over 2000 shapes with mbt-map/draw (frames until on screen).
- `npm run draw:setdata`: setData latency (frames until a moved vertex is on screen), mbt-map vs MapLibre.

### Data (`mbt-map/data`)

- `npm run data:golden`: mbt-map/data's readers (data.wasm) vs papaparse 5.7.0 / betterknown 1.2.0 / wkx 0.5.0 / shpjs 6.2.0 / topojson-client 3.1.0, SRIDs vs proj4 (1e-8°), on hand-written cases and GSI features (must stay 0 differ; `node data/pack-fixtures.mjs` regenerates the pack test's data files).
- `npm run xml:golden`: mbt-map/data's KML and GPX (xml.wasm) vs @tmcw/togeojson 7.1.3 on @xmldom/xmldom 0.9.12: hand-written, hostile and GSI-feature cases, KMZ through the shared zip reader, ids included (must stay 0 differ).
- `npm run fgb:golden`: mbt-map/data's FlatGeobuf (data.wasm, data_worker/js/fgb.mjs) vs flatgeobuf 4.6.1: GSI features, every column and geometry type, bboxes from bytes and over HTTP range requests, hostile files (must stay 0 differ).
- `npm run geotiff:golden`: mbt-map/data's readRaster (geotiff.wasm) vs geotiff 3.0.5's readRasters on the Mt Fuji DEM and a GSI map tile written as TIFFs of every layout read (strips, tiles, planar 2, LZW, Deflate, PackBits, predictors, sample formats, BigTIFF, big-endian, overviews), from bytes and over HTTP (must stay 0 differ).
- `npm run geotiff:tiles`: geotiff sources' tiles (rasterTile in Chromium) vs the pixels they hold: a GSI map COG identical to its PNG tiles, the Mt Fuji DEM as Terrarium within 1/256 m, EPSG:4326 and EPSG:6677 rasters vs an independent sampling (proj4js for 6677), and a map of the COG as the map of the PNGs.
- `npm run write:golden`: mbt-map/data's writers vs papaparse 5.7.0's unparse (WKT by betterknown 1.2.0), @placemarkio/tokml 0.4.0 and JSON.stringify: GSI features and hand-written cases, byte for byte (must stay 0 differ).

### Services (`mbt-map/services`)

- `npm run services:golden`: mbt-map/services vs OpenLayers 10.11.0 (WMS and WMTS capabilities, TileWMS / WMTS / TileArcGISRest URLs) and @camptocamp/ogc-client 2.0.2 (WFS capabilities, OGC API collections and tilesets) on live public services, plus a tile fetched from each source made (needs the services' hosts; must stay all ok).
- `npm run services:style`: ArcGIS VectorTileServer styles (arcgisVectorStyle) drawn by mbt-map and MapLibre 6.16 from the live service, pixel by pixel, symbol layers left out (each scene's limits must hold).
- `npm run esri:golden`: services.wasm's ArcGIS readers vs @terraformer/arcgis 2.2.2 (f=json, exactly) and arcgis-pbf-parser 0.0.4 (f=pbf: attributes and ids, geometry within 1e-7° of f=json) on live public layers, plus malformed input (needs the services' hosts; must stay all ok).
- `npm run reproject:golden`: reprojected sources (wmtsSource / wmsSource of other CRSs, reprojectTile in Chromium) vs proj4js 2.22.0: synthetic WMTS sets and GetMaps in EPSG:4326, 6677 and 32654 whose pixels hold their index (must stay all ok).

### Analysis, geometry, CRS and geodesics

- `npm run analysis:golden`: analysis wasm vs Turf.js 7.4.0 / flatbush 4.6.2 on all fixtures, and a spatial join with a rollup (relate.wasm's `intersects` pairs, table.wasm's count, valid and sum) vs Turf's `collect` (must stay all identical).
- `npm run analysis:node`: analysis vs Turf.js + flatbush in Node (also analysis:browser).
- `npm run terrain:golden`: terrain analysis vs GDAL gdaldem (slope, aspect, hillshade) and gdallocationinfo (bilinear samples) on the Mt Fuji DEM fixtures, also read from a GDAL-written COG by readRaster and loadGrid; needs GDAL.
- `npm run relate:golden`: relate.wasm vs JSTS 2.12.1: DE-9IM matrices and predicates on hand-written, random grid and GSI features (must stay all identical).
- `npm run relate:node`: relate.wasm vs JSTS 2.12.1: predicates on GSI tile pairs and random sets, DE-9IM matrices (tables copied in per call, as the worker does).
- `npm run shapes:golden`: shapes.wasm vs Turf 7.4.0 (simplify, convex, nearestPointOnLine, lineSlice), concaveman 2.0.0 and d3-delaunay 6.0.6 on GSI features and random points (must stay all identical).
- `npm run shapes:node`: shapes.wasm vs Turf (simplify, convex, nearestPointOnLine, lineSlice), concaveman, d3-delaunay and delaunator on GSI features and random points.
- `npm run table:source`: a GeoJSON source loaded from a table's bytes vs from the GeoJSON text it came from (buildings, roads, points, mixed): 13 tiles each must be the same bytes (must stay all identical); also times both paths (`bench/results/table-source.json`).
- `npm run zstd:golden`: zstd.wasm vs Node's zlib (libzstd): data of six kinds and ten sizes compressed at levels -5 to 19 (with and without checksums and content sizes, a small window) must inflate to the same bytes; several frames and skippable ones; damaged input refused without a trap (must stay 0 differ).
- `npm run parquet:golden`: parquet.wasm vs the files in bench/table/parquet/ (written by pyarrow 23.0.1 with every encoding read, data pages of both versions, no compression, Snappy, GZIP and ZSTD, INT96 timestamps, a projected CRS; `bench/data/parquet-fixtures.py` also wrote the rows expected of each, and the LZ4 and Brotli files that must be refused) and vs hyparquet 1.33.1 on files hyparquet-writer 0.18.0 writes from seeded random tables; parts of files by `bbox` and `columns` (from bytes, by range requests to a fake server, from servers without ranges or that hide the size) against the expected rows filtered, and fewer chunks planned with a covering column; damaged input (cut short, bytes changed) refused without a trap (must stay 0 differ).
- `npm run arrow:golden`: arrow.wasm vs apache-arrow 21.2.0 (wkx 0.5.0 for WKB, lz4js 0.2.0 for LZ4 buffers) on seeded random tables: what it writes (streams and files, WKB and GeoArrow's native types) read by apache-arrow, what apache-arrow writes (every type read, the types left out, dictionaries, two batches, LZ4 and ZSTD buffers) read by it, round trips, and damaged input (cut short, bytes changed) refused without a trap (must stay 0 differ).
- `npm run table:golden`: table.wasm vs Arquero 8.0.3 on seeded random tables: select, filter, derive, orderby, slice, rows by number (`reify`), a column's values (`array`), groupby with rollup (every aggregate) and join (inner and left), plus what the module refuses (must stay 0 differ). Selecting no columns keeps the rows, where Arquero has none: checked as such. Rollups are compared with missing keys as null and with `undefined` and NaN results as null.
- `npm run surface:golden`: surface.wasm vs Turf 7.4.0 (grids, interpolate, isolines, isobands, clustersDbscan, clustersKmeans) and d3-contour 4.0.3 (contourDensity) on random points and GSI features (must stay all identical).
- `npm run surface:node`: surface.wasm vs Turf (grids, IDW, isolines, isobands, DBSCAN, k-means) and d3-contour (density).
- `npm run viewshed:golden`: viewshed.wasm vs GDAL 3.13's gdal_viewshed on the Mt Fuji DEM (summit, slope, valley, edge; every mode, range and curvature), size, geotransform and every cell; needs GDAL (M2).
- `npm run viewshed:node`: viewshed.wasm vs gdal_viewshed processes (net of a 2 x 2 run) on the Mt Fuji DEM and a 4096 x 4096 mirror of it; needs GDAL (M2).
- `npm run route:golden`: route.wasm vs geojson-path-finder 2.1.0: shortest paths (every coordinate, weight) on jittered grids and GSI roads (must stay all identical).
- `npm run route:snap`: network({ snap }): noding vs a brute-force oracle, routes over GSI roads cut to their tiles vs uncut, T-junctions and tile-edge offsets (must stay all ok).
- `npm run route:node`: route.wasm vs geojson-path-finder: network build and paths on GSI roads and a jittered grid.
- `npm run classify:golden`: mbt-map/analysis's classBreaks / statistics (npm/src/classify.ts) vs simple-statistics 8.0.0 and geostats 2.1.0 on random numbers and GSI attributes (must stay all identical).
- `npm run classify:node`: classify.ts vs simple-statistics and geostats on random numbers and GSI attributes.
- `npm run clipper:golden`: clipper vs Clipper2 (clipper2-wasm 0.4.0): boolean ops, trees, offsets (must stay all identical).
- `npm run buffer:check`: geodesic buffers measured on WGS84 with GeographicLib. Buffers across the antimeridian and over a pole must come out within ±180° in the expected parts, with their circle's vertices within 0.01% of the distance.
- `npm run geometry:node`: dissolve / buffer / clip on GSI buildings vs Turf.js.
- `npm run proj:golden`: proj vs proj4js 2.22.0: every EPSG code it knows and PROJ strings for each projection, both ways (must stay within 1 mm / 1e-8°); a row that compares no point fails). `node proj/unit-cases.mjs` regenerates `ports/proj/projections_test.mbt` (one point per PROJ string, for `moon test`). `node proj/gen-boundaries.mjs && moon fmt` regenerates `ports/proj/boundaries*_test.mbt` from bench/proj/boundary-cases.mjs (helpers, datum shifts, guards and regime boundaries).
- `npm run proj:node`: proj.wasm vs proj4js speed, 1M points per CRS.
- `npm run geodesic:golden`: geodesic.wasm vs geographiclib-geodesic 2.2.0: inverse, direct, polygons, densified paths (must stay all identical).

### 3D (`mbt-map/3d`), lights and sight

- `npm run meshopt:golden`: meshopt's decoder vs meshoptimizer 1.3.0's MeshoptDecoder (js and wasm-gc builds; must stay 0 differ).
- `npm run draco:golden`: draco's decoder vs draco3d 1.5.7 on seeded meshes and point clouds (sequential and kd-tree, older kd-tree framings too), Draco's test files and PLATEAU's tiles, plus hostile copies (js and wasm-gc; must stay 0 differ).
- `npm run lepcc:golden`: lepcc's decoders vs Esri's LEPCC C++ (pinned commit, fetched and built with g++ by bench/lepcc/upstream.mjs) on blobs its encoder writes (xyz, rgb, intensity), plus hostile copies checked under AddressSanitizer (js and wasm-gc; must stay 0 differ).
- `npm run model:golden`: mbt-map/3d's loadModel in Chromium vs @loaders.gl/gltf 4.5.4 and gltf-transform 4.5.1's world matrices; hostile files refused.
- `npm run tiles:golden`: mbt-map/3d's 3D Tiles selection vs @loaders.gl/tiles 4.5.4's Tileset3D on PLATEAU (plateau-chiyoda fixture) and synthetic tilesets, and b3dm tables (must stay all the same).
- `npm run tiles:contents`: i3dm, pnts and cmpt contents (content.ts) vs @loaders.gl/3d-tiles 4.5.4 on synthetic tiles: instance matrices and batch ids, points (positions, colors, normals, batch ids; RGB565 and oct normals vs Cesium's decoding), inner tiles; hostile files refused (must stay all the same).
- `npm run tiles:properties`: 3D Tiles feature properties (properties.ts: batch tables, EXT_structural_metadata) vs @loaders.gl 4.5.4's Tile3DBatchTable and EXT_structural_metadata on PLATEAU and synthetic b3dm and written glbs (deviations from the spec checked against the values written; must stay all the same).
- `npm run i3s:golden`: mbt-map/3d's I3S node selection (npm/src/i3s/scene.ts: node pages, loaders.gl's getLodStatus / getProjectedRadius on the shared traversal) vs @loaders.gl/tiles 4.5.4's Tileset3D with @loaders.gl/i3s 4.5.4 on Esri's San Francisco sample (i3s-sf-pages fixture), same frame states (must stay all the same).
- `npm run i3s:contents`: I3S node contents (npm/src/i3s/content.ts, Draco by 3d.wasm) vs @loaders.gl/i3s 4.5.4 on Esri's sample layers (i3s-sf 3DObject, i3s-frankfurt IntegratedMesh fixtures) and the synthetic layer (`npm run i3s:synthetic`): positions (loaders.gl's ECEF in our east-north-up frame, rounded to f32), normals, uvs, colors, uv regions, indices, feature ids, attribute buffers; hostile copies refused (must stay 0 differ).
- `npm run i3s:slpk`: mbt-map/3d's SLPK reader (npm/src/i3s/slpk.ts) vs the files packed and @loaders.gl/i3s 4.5.4's parseSLPKArchive: SLPKs written from the synthetic layer and Esri's San Francisco sample (i3s-sf, i3s-sf-pages fixtures, when there), stored, deflated, zip64, with and without the hash table, from bytes, a Blob and a local server with and without ranges; requests and bytes counted, hostile copies refused (must stay 0 differ).
- `npm run las:golden`: mbt-map/3d's LAS reader (npm/src/model/las.ts) vs @loaders.gl/las 4.5.4 (its laz-rs and laz-perf parsers) on synthetic files of every version 1.0-1.4 and point format 0-10 and PDAL 2.8.0's samples (fetched, pinned by sha256), hostile copies refused; the 3D worker's `las` op vs proj4js 2.22.0 and math.gl's east-north-up frame (within 5 mm; must stay 0 differ).
- `npm run sun:golden`: sun.ts's sunPosition vs suncalc 2.1.1's getPosition, 1900-2100 and every kind of place (must stay all identical), and sunDirection vs CesiumJS 1.146.0's Simon1994PlanetaryPositions in east, north, up (1975-2050, its XYS data; within 0.05°).
- `npm run sight:golden`: Map.pickPosition / castRay / setViewshed / setClipping (3D picking, lines of sight, viewsheds and clipping through the shadow map) vs the analytic answers on extrusions and a glTF box of known size (bench/sight/page): segments' first hits within 5 cm, clipped or not, picks on a surface, ground pixels tinted seen or hidden (must stay 0 differ).
- `npm run clip:cesium`: Map.setClipping vs CesiumJS 1.146.0's ClippingPlaneCollection / ClippingPolygonCollection on PLATEAU (plateau-chiyoda): the same planes and polygons at two of bench/cesium's cameras, where buildings are drawn over black (both faces drawn), each clipping within 2% more pixels apart than unclipped.
- `npm run cesium`: mbt-map/3d's tilesLayer vs CesiumJS 1.146.0 on PLATEAU (plateau-chiyoda), same viewport and cameras: tiles selected, tile requests and bytes, time until settled, screenshots side by side (bench/results/cesium/, gitignored), frame CPU over an orbit, code gzip; requests leaving 127.0.0.1 fail it; `-- --gpu` on the M2 (frame numbers count only there).
- `npm run las:synthetic`: writes the pack test's point cloud, bench/npm/pages/pointcloud/cloud.las (gitignored; bench/npm/prepare.mjs writes it before the pack test, and `las:golden` takes the same bytes).
- `npm run tiles:synthetic`: writes the pack test's 3D Tiles (bench/npm/pages/tiles/set/: b3dm, a cmpt with i3dm, pnts with a glTF of points; committed).
- `npm run i3s:synthetic`, `npm run i3s:pcsl-synthetic`: write the pack test's I3S 3DObject layer (bench/npm/pages/i3s/set/) and point cloud layer (pcsl/, LEPCC by Esri's encoder; needs g++), both committed.
