// bench/npm/pages/print: the page's map drawn by `renderMap` (a second map made for the print) is the screen's
// map drawn by `toBlob` when the page is the screen's size; a fixed scale gives the zoom and a frame of the
// page's width on the ground; the print leaves no map behind and refuses a second one meanwhile.
export async function printChecks(page) {
  const r = await page.evaluate(async () => {
    const map = window.__map;
    const print = window.__print;
    const first = { layout: print.state.layout, zoom: print.state.zoom, scale: print.state.scale, frame: print.state.frame };
    const bounds = [map.unproject([0, 0]), map.unproject([800, 0]), map.unproject([800, 600]), map.unproject([0, 600])].map((p) => [p.lng, p.lat]);

    const running = window.__image({ maxSize: 512 });
    let second = "";
    await print.renderMap(() => {}).catch((e) => (second = e.message));
    const image = await running;
    const screen = await window.__screen(2);
    const pixels = image.canvas.width * image.canvas.height;
    const differ = window.__differ(image.canvas, screen, 8);
    const whole = await window.__image();
    const split = window.__differ(image.canvas, whole.canvas, 2);

    print.setPage({ paper: "A4", margin: 10, dpi: 96, scaleBar: {} });
    print.setScale(25000);
    const scaled = { layout: print.state.layout, zoom: print.state.zoom, scale: print.state.scale, frame: print.state.frame, bar: print.state.bar };
    const small = await window.__image();
    let refused = "";
    try {
      print.setPage({ paper: "A2", dpi: 1200 });
    } catch (e) {
      refused = e.message;
    }
    return {
      first, bounds, second, size: image.size, parts: image.parts.length, printingInParts: image.progress.every(Boolean), pixels, differ, split, wholeParts: whole.parts.length,
      scaled, smallSize: small.size, refused, kept: print.state.page.paper,
      after: { printing: print.state.printing, progress: print.state.progress, canvases: document.querySelectorAll("canvas").length },
    };
  });
  const near = (a, b, e) => Math.abs(a - b) <= e;
  // The frame's top edge on the ground, in meters on the mercator plane at the center's scale.
  const [a, b] = r.scaled.frame;
  const meters = Math.hypot((b[0] - a[0]) * Math.cos((35.6812 * Math.PI) / 180), b[1] - a[1]) * 111319.49;
  const ok =
    r.first.layout.pixels.width === 1600 && r.first.layout.pixels.height === 1200 && near(r.first.zoom, 14.5, 1e-12) &&
    r.first.frame.slice(0, 4).every((p, i) => near(p[0], r.bounds[i][0], 1e-9) && near(p[1], r.bounds[i][1], 1e-9)) &&
    /under way/.test(r.second) && r.size.width === 1600 && r.size.height === 1200 && r.parts === 12 && r.printingInParts && r.wholeParts === 1 &&
    r.differ >= 0 && r.differ < 200 && r.split >= 0 && r.split < 200 &&
    r.scaled.scale === 25000 && near(r.scaled.zoom, 13.2306, 1e-3) && near(meters / (r.scaled.layout.frame.width / 1000) / 25000, 1, 0.01) &&
    r.scaled.bar.meters === 1000 && near(r.scaled.bar.width, 40, 1e-9) &&
    r.smallSize.width === r.scaled.layout.pixels.width && r.smallSize.height === r.scaled.layout.pixels.height &&
    /over 80000000 pixels/.test(r.refused) && r.kept === "A4" &&
    r.after.printing === false && r.after.progress === 1 && r.after.canvases === 1;
  const { first, scaled, bounds, ...rest } = r;
  return [ok, { ...rest, firstZoom: first.zoom, firstPixels: first.layout.pixels, scaledZoom: scaled.zoom, scaledPixels: scaled.layout.pixels, frameMeters: meters, bar: scaled.bar }];
}
