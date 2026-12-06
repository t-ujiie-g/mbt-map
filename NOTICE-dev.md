# NOTICE-dev: test data, fixtures and development dependencies

Not distributed. What is listed here is used only in this repository, to test mbt-map and to
compare it with other implementations; none of it is part of the npm package `mbt-map` or of
the MoonBit modules `t-ujiie-g/mbtmap` and `t-ujiie-g/mbtmap_rabbita`. The third-party code
that is distributed is in [NOTICE](NOTICE).

## Test and benchmark data

Downloaded into `bench/fixtures/` (gitignored; only the sha256 manifests are committed) unless
an entry says otherwise.

- bench/fixtures/draco/ (downloaded by bench/draco/golden.mjs, not committed): files of Draco
  1.5.7's testdata/ (https://github.com/google/draco), Apache License 2.0, Copyright 2016 The
  Draco Authors. ports/draco/decode_test.mbt and point_cloud_test.mbt embed small meshes and point
  clouds encoded by draco3d 1.5.7.
- bench/dist/lepcc/ (downloaded and built by bench/lepcc/upstream.mjs, not committed): Esri's LEPCC
  sources (https://github.com/Esri/lepcc), Apache License 2.0, Copyright 2016 Esri.
  ports/lepcc/decode_test.mbt embeds small blobs, and bench/npm/pages/i3s/pcsl/ synthetic point clouds,
  encoded by its encoder.
- bench/fixtures/pdal-las/ (downloaded by bench/las/golden.mjs, not committed): LAS files of PDAL
  2.8.0's test/data/las/ (https://github.com/PDAL/PDAL), BSD license, Copyright (c) Hobu, Inc.
- bench/fixtures/gsi-bvmap/ (downloaded, not committed):
  国土地理院ベクトルタイル提供実験 (GSI Japan, experimental_bvmap)
  https://maps.gsi.go.jp/development/vt.html
  Used under the GSI content terms of use (国土地理院コンテンツ利用規約).
- bench/fixtures/gsi-dem/, bench/fixtures/gsi-dem-fuji/ (downloaded, not committed):
  国土地理院 標高タイル (GSI Japan, dem_png)
  https://maps.gsi.go.jp/development/ichiran.html#dem
  Used under the GSI content terms of use (国土地理院コンテンツ利用規約).
- bench/fixtures/gsi-std/ (downloaded, not committed):
  国土地理院 標準地図 (GSI Japan, std)
  https://maps.gsi.go.jp/development/ichiran.html
  Used under the GSI content terms of use (国土地理院コンテンツ利用規約).
- bench/fixtures/styles/ (downloaded, not committed): public MapLibre styles read by
  bench/style/compat.mjs and bench/style/public.mjs, pinned by sha256 in
  bench/style/public-styles.mjs. OpenMapTiles styles (OSM Bright, Positron, Dark Matter,
  MapTiler Basic): design CC-BY 4.0 © OpenMapTiles, code BSD-3-Clause. OpenFreeMap styles
  (liberty, bright, positron): MIT. MapLibre demotiles: BSD-3-Clause.
- bench/fixtures/sprites/ (downloaded, not committed): those styles' sprites, from the
  OpenMapTiles style repositories' gh-pages branches (CC-BY 4.0 © OpenMapTiles) and
  OpenFreeMap (ofm_f384, MIT).
- bench/fixtures/ofm-planet/ (downloaded, not committed): OpenFreeMap vector tiles
  (OpenMapTiles schema, build 20261101_080013_pt) of the GSI fixtures' area.
  © OpenMapTiles, Data © OpenStreetMap contributors (ODbL 1.0,
  https://www.openstreetmap.org/copyright). Served by https://openfreemap.org.
- bench/fixtures/protomaps/ (downloaded, not committed): Protomaps vector tiles
  (Protomaps basemap schema, daily build 20261115) of the GSI fixtures' area.
  Data © OpenStreetMap contributors (ODbL 1.0, https://www.openstreetmap.org/copyright).
  Served by https://build.protomaps.com.
- bench/fixtures/plateau-chiyoda/ (downloaded, not committed): PLATEAU 3D Tiles
  (3D都市モデル 建築物モデル 千代田区 2025年度, LOD2 without texture) around Tokyo Station.
  出典：「3D都市モデル（Project PLATEAU）千代田区（2025年度）」（国土交通省）（https://www.mlit.go.jp/plateau/）を加工して作成（東京駅周辺のタイルを抜き出したもの）.
  Used under PLATEAU's site policy (Public Data License 1.0, compatible with CC BY 4.0;
  the 3D city models' copyright belongs to the local governments). Catalog: https://api.plateauview.mlit.go.jp/datacatalog/plateau-datasets
  (id 13101_bldg_lod2_no_texture).
- bench/fixtures/i3s-sf/, bench/fixtures/i3s-frankfurt/ (downloaded, not committed): layer
  JSON, node pages and the geometry and attribute resources of a few nodes of Esri's public
  sample I3S scene services on ArcGIS Online, SanFrancisco_Bldgs (3DObject) and
  Frankfurt2017_vi3s_18 (IntegratedMesh), https://tiles.arcgis.com/tiles/z2tnIkrLQ2BRzr6P/
  arcgis/rest/services/. © Esri and its data providers; used for testing under Esri's terms
  of use, not redistributed.
- examples/samples/attribute-table/countries.json (committed; the attribute table sample's data):
  made from Natural Earth's 1:110m Admin 0 – Countries
  (https://www.naturalearthdata.com/, public domain; ne_110m_admin_0_countries.geojson of
  https://github.com/nvkelso/natural-earth-vector, version 5.2.0-pre, the file's commit 9380cca of
  2022-05-13, fetched 2026-11-15, sha256
  6866c877d39cba9c357620878839b336d569f8c662d3cfab4cb1dbe2d39c977f): coordinates rounded to 2 decimals,
  Antarctica left out, the properties kept as `code` (ADM0_A3), `name` (NAME), `continent`
  (CONTINENT), `population` (POP_EST), `gdp` (GDP_MD, million USD) and `income` (INCOME_GRP
  without its number). Made with Natural Earth.

## Development dependencies

The libraries mbt-map is compared with (the `devDependencies` of `bench/package.json`,
`npm/package.json` and `examples/react/package.json`) are installed from npm under their own
licenses and are not redistributed. Those whose terms ask for a notice where they are used:

- hyparquet 1.33.1, hyparquet-writer 0.18.0 and hyparquet-compressors 1.1.3 (bench devDependencies,
  not shipped): the reader and writer bench/table/parquet-golden.mjs compares parquet.wasm with.
  MIT, © Hyperparam. The files in bench/table/parquet/ and bench/npm/pages/data/stations.parquet
  were written by pyarrow 23.0.1 (bench/data/parquet-fixtures.py, feather-fixture.py).
- apache-arrow 21.2.0 and lz4js 0.2.0 (bench devDependencies, not shipped): the reader and writer
  bench/table/arrow-golden.mjs compares arrow.wasm with, and the codec apache-arrow compresses
  with there. Apache-2.0, © The Apache Software Foundation; ISC, © John Chadwick.
  bench/npm/pages/data/stations.feather was written by pyarrow 23.0.1 (bench/data/feather-fixture.py).
- @mapbox/mapbox-gl-sync-move 0.4.0 (bench devDependency, not shipped): the reference bench/ui/sync-golden.mjs
  compares mbt-map/ui's syncMaps with. ISC, Copyright (c) 2016, Mapbox.
- PDF.js 6.5.438 (bench devDependency `pdfjs-dist`, not shipped): reads back the PDFs of
  bench/print/golden.mjs. Apache-2.0, © Mozilla Foundation.
- harfbuzzjs 1.6.4 (bench devDependency, not shipped): HarfBuzz and hb-subset as WebAssembly, the
  reference bench/print/fonts-golden.mjs and golden.mjs compare the print module's font reading and
  subsetting with. MIT, © the HarfBuzz project authors.
- Lato (Copyright (c) 2010-2014 by tyPoland Lukasz Dziedzic, Reserved Font Name "Lato") and
  M PLUS 1p (Copyright 2016 The M+ Project Authors), from github.com/google/fonts: the fonts of
  the print goldens (bench/fixtures/fonts, fetched, not in the repository and not shipped).
  SIL Open Font License 1.1.
- Arquero 8.0.3 (bench devDependency `arquero`, not shipped): the tables bench/table/golden.mjs
  compares table.wasm with. BSD-3-Clause, © 2020-2024 UW Interactive Data Lab.
- @protomaps/basemaps 5.7.2 (bench devDependency, not shipped): builds the Protomaps
  styles compared by bench/style/public.mjs and compat.mjs. BSD-3-Clause,
  © The Protomaps Authors.
- CesiumJS 1.146.0 (bench devDependency `cesium`, not shipped): draws PLATEAU's
  buildings beside mbt-map/3d in bench/cesium/run.mjs. Apache-2.0,
  © 2011-2026 CesiumJS Contributors (https://github.com/CesiumGS/cesium).
