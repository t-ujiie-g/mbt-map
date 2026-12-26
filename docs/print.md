# Printing (`mbt-map/print`)

`mbt-map/print` lays a page out and writes it as a PDF, all in the browser. `createPrint` is a headless controller in the shape of the [UI controllers](./ui.md#the-controller-model): it holds the page (paper, margins, resolution, scale, the title, legend, scale bar, north arrow and attribution) and the frame of ground that prints as `state`; `toPDF` writes the page, and `renderMap` gives the map's image alone.

```js
import { createPrint } from "mbt-map/print";

const print = createPrint(map, {
  paper: "A3",
  dpi: 300,
  scale: 25000,
  title: { text: "Tokyo" },
  attribution: { text: "© OpenStreetMap contributors" },
  scaleBar: {},
  northArrow: {},
  legend: { items: [{ label: "Park", color: "#d8e8c8", outline: "#9db38a" }, { label: "Road", shape: "line", color: "#fc8" }] },
});
const pdf = await print.toPDF(); // a Blob
```

## The page: `createPrint(map, options)`

| Option | Description |
|---|---|
| `paper` | `"A2"`, `"A3"`, `"A4"`, `"A5"`, `"letter"`, `"legal"`, `"tabloid"`, or `[width, height]` in mm (upright). |
| `orientation` | `"portrait"` (default) or `"landscape"`. |
| `margin` | The margin around the page in mm. Default 10. |
| `dpi` | The resolution of the map image. Default 300. |
| `scale` | The denominator to print at (25000 for 1 : 25,000), or null (the default): the page then shows the ground the screen shows across its width. |
| `title` | `{ text?, size? }`: a strip above the map for a title of `size` points (default 18). |
| `attribution` | `{ text?, size? }`: a strip below the map (default 7 points), its text at the right. |
| `scaleBar` | `{ corner?, maxWidth? }`: a scale bar in a corner of the map (default `"bottom-left"`), in a box up to `maxWidth` mm wide (default 50; the bar keeps 1 mm from its edges). |
| `northArrow` | `{ corner?, size? }`: a north arrow (default `"top-right"`, 12 mm). |
| `legend` | `{ corner?, width?, items?, rows?, rowHeight? }`: a legend box (default `"bottom-right"`, 50 mm wide) with a row of `rowHeight` mm (default 5) for each of `items`, or `rows` rows. An item is `{ label, color, shape?, outline? }`: `shape` is `"fill"` (default), `"line"` or `"circle"`, `color` and `outline` are CSS colors. |
| `exclude` | Ids of layers left out of the page: a preview of the frame, drawing handles. |
| `mapOptions` | Options for the map that draws the page, besides those the print sets: `transformRequest`, `fontFamily`, `workerCount`, … |

Corners are `"top-left"`, `"top-right"`, `"bottom-left"` and `"bottom-right"`. Furniture left out (or null) takes no room.

State:

- `page`: the options above as they are now.
- `layout`: the page in millimeters from its top-left corner: `page` (`{ width, height }`), `frame` (the map's box), and `title`, `attribution`, `scaleBar`, `northArrow`, `legend` (boxes, or null). Also the map image's size: `pixels` at `dpi`, `css` in CSS pixels (96 to the inch) and `ratio` between the two.
- `scale` and `zoom`: the map prints at 1 : `scale` at its center, drawn at `zoom`. `fixedScale` is the scale asked for, or null.
- `frame`: the ground that prints, as a closed ring of `[lng, lat]`. Draw it on the map as a preview. It is exact when the map is not tilted.
- `bar`: the scale bar when the page has one: `{ meters, width, label }`, a round distance and its length on paper in mm.
- `printing` while `toPDF` or `renderMap` runs, and `progress` (0 to 1) of the map's image.

Operations: `setPage(change)` merges a change into the page, `setScale(scale)` sets or clears the scale. Both throw on a value that cannot be printed (unknown paper, margins that leave no map, an image over 80 million pixels) and keep the state they had.

The page takes the map's center, bearing and pitch. The scale is that of a mercator map at the center's latitude; it changes with latitude across the page, as on any mercator map. An A3 page at 300 dpi with 10 mm margins is a 3272 × 4725 pixel image: the frame is a whole number of CSS pixels, so the image can be a pixel or two off the exact size.

## The PDF: `toPDF(options)`

`toPDF` resolves to a `Blob` of type `application/pdf`: one page of the paper's size, with the map as an image at the page's resolution, and the frame's line, scale bar, north arrow and legend as shapes. The north arrow turns with the map's bearing. The texts are drawn with the page's fonts and stored as images, so any font and script the browser shows prints; give a `font` to store them as text instead, which stays sharp at any zoom and can be selected and searched ([below](#text-in-an-embedded-font)).

| Option | Description |
|---|---|
| `vector` | `true` writes the map's lines and areas as paths ([below](#the-map-as-paths)). Default false: the map is an image. |
| `image` | How the map is stored: `"flate"` (default) keeps every pixel; `"jpeg"` is smaller. |
| `quality` | JPEG quality from 0 to 1. Default 0.9. |
| `font` | A TrueType font file's bytes (`ArrayBuffer` or a typed array) to embed for the page's text. |
| `fontFamily` | The CSS font family of the text stored as images: every string without a `font`, the strings it cannot draw with one. Default `"sans-serif"`. A web font must be loaded in the page. |
| `color` | The text's CSS color. Default black. |
| `border` | The width of the line around the map in mm. Default 0.25; 0 for none. |
| `title` | The document's title. Default the page's title. |
| `date` | The document's creation date. Default now; `null` for none. |
| `maxSize` | The map is drawn in parts of up to this many pixels a side. Default 1024. |
| `workerUrl`, `wasmUrl` | Where `print-worker.js` and `print.wasm` are served, when not next to the module (see [Getting started](./getting-started.md)). |

The file is written in a worker of its own, started with the first call (`print-pdf.js`, `print-worker.js` and `print.wasm` load then). The map's image goes to it part by part as it is drawn and is compressed on the way, so the page never holds the whole image: an A3 page at 300 dpi (3272 × 4725 pixels) is about 7 MB lossless and 3.6 MB as JPEG for a street map, in about a second on a laptop once its tiles are loaded. `terminate()` stops the worker.

Where the map is see-through (around a globe, a style without a background), the page is white. `"jpeg"` draws the image on a canvas in the worker (`OffscreenCanvas`), which limits its size to what the browser gives a canvas; `"flate"` has no such limit.

```js
const pdf = await print.toPDF({ image: "jpeg", fontFamily: "Noto Sans JP" });
const link = Object.assign(document.createElement("a"), { href: URL.createObjectURL(pdf), download: "map.pdf" });
link.click();
```

### The map as paths

```js
const pdf = await print.toPDF({ vector: true });
```

With `vector: true` a background of one color and the `fill` and `line` layers are written as paths, which stay sharp at any zoom and can be edited in a drawing program. Their paint is taken at the page's zoom feature by feature, as the map draws it (colors, opacities, widths, dashes, caps, joins, offsets, `line-gap-width` and translations). The other layers (labels, circles, rasters, hillshading, extrusions, heatmaps) and those with a pattern, a gradient or a blur are drawn as see-through images over the paths below them, in the style's order: at most three images, the layers past the third drawn in it. These images are stored with `"flate"` whatever `image` says.

- The map must be flat: `toPDF` rejects when it is tilted, has terrain or is not in mercator.
- Each tile's paths are clipped to the tile, as the map clips them. Where two tiles of a see-through layer meet, viewers that smooth each path separately (pdf.js, Preview, poppler's cairo) can show a faint line; opaque layers overlap their neighbours by half a pixel to hide it.
- A street map at 1:10,000 is smaller as paths than as an image (A3 at 300 dpi: about 2.9 MB against 7 MB); a dense city at smaller scales holds hundreds of thousands of points, which some viewers draw slowly.
- A fill's outline is drawn only with `fill-outline-color`, 1 CSS pixel (0.26 mm) wide.

### Text in an embedded font

```js
const font = await (await fetch("/fonts/NotoSansJP-Regular.ttf")).arrayBuffer();
const pdf = await print.toPDF({ font });
```

The file then holds the font, cut down to the glyphs the page uses (a title and a legend in Japanese add some tens of kilobytes), and the title, attribution, labels and the arrow's N are text in it.

- The font is a single TrueType font with `glyf` outlines (`.ttf`). OpenType fonts with CFF outlines (most `.otf`), collections (`.ttc`), variable fonts and WOFF files are refused: `toPDF` rejects with what the file is.
- A font whose license bits (`fsType` of its `OS/2` table) forbid embedding or subsetting, or allow only bitmaps, is refused. Whether a font may be embedded in documents you give away is its license's matter: check it.
- Each character is drawn with its own glyph, one after another, at the font's advance widths: no kerning, ligatures or other shaping. A string with a character the font lacks, or one of a script that needs shaping (Arabic, Hebrew, the Indic scripts, Thai, combining marks), stays an image drawn with `fontFamily`, so nothing goes missing; that string alone cannot be selected.
- Text is composed (NFC) first, so an accented letter typed as two characters uses the font's one glyph.

## Drawing the map: `renderMap(part, options)`

```js
const { width, height } = print.state.layout.pixels;
const canvas = Object.assign(document.createElement("canvas"), { width, height });
const ctx = canvas.getContext("2d");
await print.renderMap((rgba, x, y, w, h) => ctx.putImageData(new ImageData(rgba, w, h), x, y), { maxSize: 2048 });
```

`renderMap` is the map's image without the PDF, for a page that composes its own output. Both make a second map off screen, the size of the page's frame, with the map's style and camera as they are when called, and draw it at `dpi / 96` device pixels per CSS pixel: lines, labels and symbols keep the proportions they have on screen. The image comes as RGBA (premultiplied by its opacity, as the canvas is) in parts of up to `maxSize` pixels a side (the GPU's limit by default), rows from the top and left to right in a row; `part` may return a promise, which is awaited. It resolves to the image's size, and removes the second map whether it succeeds or not. One print runs at a time: a second call rejects while one is under way.

What the second map does not get from the first: images added with `addImage`, feature state, custom layers and `mbt-map/3d` layers. Pass request settings again in `mapOptions`. Raster tiles are those of the page's zoom, enlarged by `dpi / 96`, so raster basemaps print softer than vector ones.

The pure functions are exported too: `pageLayout(spec)`, `scaleAtZoom(zoom, lat)`, `zoomAtScale(scale, lat)`, `scaleBar(scale, maxWidth)`, `PAPERS` and `MAX_PRINT_PIXELS` (80 million, the largest map image).
