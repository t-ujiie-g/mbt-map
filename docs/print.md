# Printing (`mbt-map/print`)

`mbt-map/print` lays a page out and draws the map for it, all in the browser. `createPrint` is a headless controller in the shape of the [UI controllers](./ui.md#the-controller-model): it holds the page (paper, margins, resolution, scale, where the title, legend, scale bar, north arrow and attribution go) and the frame of ground that prints as `state`, and `renderMap` draws the map at the page's resolution.

```js
import { createPrint } from "mbt-map/print";

const print = createPrint(map, { paper: "A3", orientation: "landscape", dpi: 300, scale: 25000, scaleBar: {}, northArrow: {} });
```

## The page: `createPrint(map, options)`

| Option | Description |
|---|---|
| `paper` | `"A2"`, `"A3"`, `"A4"`, `"A5"`, `"letter"`, `"legal"`, `"tabloid"`, or `[width, height]` in mm (upright). |
| `orientation` | `"portrait"` (default) or `"landscape"`. |
| `margin` | The margin around the page in mm. Default 10. |
| `dpi` | The resolution of the map image. Default 300. |
| `scale` | The denominator to print at (25000 for 1 : 25,000), or null (the default): the page then shows the ground the screen shows across its width. |
| `title` | `{ size? }`: a strip above the map for a title of `size` points (default 18). |
| `attribution` | `{ size? }`: a strip below the map (default 7 points). |
| `scaleBar` | `{ corner?, maxWidth? }`: a scale bar in a corner of the map (default `"bottom-left"`), up to `maxWidth` mm long (default 50). |
| `northArrow` | `{ corner?, size? }`: a north arrow (default `"top-right"`, 12 mm). |
| `legend` | `{ corner?, width?, rows, rowHeight? }`: a legend box (default `"bottom-right"`, 50 mm wide, rows of 5 mm). |
| `mapOptions` | Options for the map that draws the page, besides those the print sets: `transformRequest`, `fontFamily`, `workerCount`, … |

Corners are `"top-left"`, `"top-right"`, `"bottom-left"` and `"bottom-right"`. Furniture left out (or null) takes no room.

State:

- `page`: the options above as they are now.
- `layout`: the page in millimeters from its top-left corner: `page` (`{ width, height }`), `frame` (the map's box), and `title`, `attribution`, `scaleBar`, `northArrow`, `legend` (boxes, or null). Also the map image's size: `pixels` at `dpi`, `css` in CSS pixels (96 to the inch) and `ratio` between the two.
- `scale` and `zoom`: the map prints at 1 : `scale` at its center, drawn at `zoom`. `fixedScale` is the scale asked for, or null.
- `frame`: the ground that prints, as a closed ring of `[lng, lat]`. Draw it on the map as a preview. It is exact when the map is not tilted.
- `bar`: the scale bar when the page has one: `{ meters, width, label }`, a round distance and its length on paper in mm.
- `printing` and `progress` (0 to 1) while `renderMap` runs.

Operations: `setPage(change)` merges a change into the page, `setScale(scale)` sets or clears the scale. Both throw on a value that cannot be printed (unknown paper, margins that leave no map, an image over 80 million pixels) and keep the state they had.

The page takes the map's center, bearing and pitch. The scale is that of a mercator map at the center's latitude; it changes with latitude across the page, as on any mercator map. An A3 page at 300 dpi with 10 mm margins is a 3272 × 4725 pixel image: the frame is a whole number of CSS pixels, so the image can be a pixel or two off the exact size.

## Drawing the map: `renderMap(part, options)`

```js
const { width, height } = print.state.layout.pixels;
const canvas = Object.assign(document.createElement("canvas"), { width, height });
const ctx = canvas.getContext("2d");
await print.renderMap((rgba, x, y, w, h) => ctx.putImageData(new ImageData(rgba, w, h), x, y), { maxSize: 2048 });
```

`renderMap` makes a second map off screen, the size of the page's frame, with the map's style as it is now, and draws it at `dpi / 96` device pixels per CSS pixel: lines, labels and symbols keep the proportions they have on screen. The image comes as RGBA in parts of up to `maxSize` pixels a side (the GPU's limit by default), rows from the top and left to right in a row; `part` may return a promise, which is awaited. It resolves to the image's size, and removes the second map whether it succeeds or not. One print runs at a time.

What the second map does not get from the first: images added with `addImage`, feature state, custom layers and `mbt-map/3d` layers. Pass request settings again in `mapOptions`. Raster tiles are those of the page's zoom, enlarged by `dpi / 96`, so raster basemaps print softer than vector ones.

The pure functions are exported too: `pageLayout(spec)`, `scaleAtZoom(zoom, lat)`, `zoomAtScale(scale, lat)`, `scaleBar(scale, maxWidth)` and `PAPERS`.
