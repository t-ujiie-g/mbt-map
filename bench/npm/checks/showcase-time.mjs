// The showcase's Time & print tab: the stations by the year they opened (the source's stations follow the
// slider), a bookmark's round trip, the photos swiped in (the divider only on this tab) and the overview map,
// and a small page as a PDF (as paths, refused once tilted).
import { openTab } from "./step.mjs";

export async function showcaseTimeChecks(page) {
  await openTab(page, "time");
  const r = await page.evaluate(async () => {
    const map = window.__map;
    const c = window.__timePrint;
    const count = async () => (await map.getSource("stations").getData()).features.length;
    const all = await count();
    const frameShown = document.querySelector(".print-frame")?.classList.contains("shown");
    // 1890: Shinagawa, Ueno, Meguro, Shibuya, Shinjuku, Mejiro and Akihabara.
    c.years.setIndex(2);
    const in1890 = await count();
    const year = document.getElementById("time-year").textContent;
    c.years.setIndex(c.years.state.lastIndex);
    const back = await count();

    const before = c.bookmarks.state.bookmarks.length;
    c.bookmarks.add();
    const added = c.bookmarks.state.bookmarks.at(-1);
    map.jumpTo({ center: [139.7, 35.69], zoom: 13 });
    await new Promise((resolve) => setTimeout(resolve, 100));
    const away = c.bookmarks.state.active;
    c.bookmarks.goTo(added.id);
    // The flight ends where the bookmark was taken.
    while (c.bookmarks.state.active !== added.id) await map.once("moveend");
    const returned = away === null && Math.abs(map.getCenter().lng - added.center[0]) < 1e-6;
    c.bookmarks.remove(added.id);

    c.compare.toggle();
    await window.__compare.once("idle");
    const clipped = window.__compare.getContainer().style.clipPath;
    const shownDivider = () => {
      const d = document.querySelector(".compare-divider");
      return !!d && !d.hidden && d.getClientRects().length > 0;
    };
    const divider = shownDivider();
    const tab = async (id) => {
      document.querySelector(`.tabs button[data-tab=${id}]`).click();
      await new Promise((resolve) => setTimeout(resolve, 50));
    };
    await tab("explore");
    const dividerAway = shownDivider();
    const frameAway = document.querySelector(".print-frame")?.classList.contains("shown");
    await tab("time");
    c.compare.toggle();
    c.overview.toggle();
    await new Promise((resolve) => (window.__overview.state.footprint.length ? resolve() : window.__overview.subscribe(resolve)));
    const footprint = window.__overview.state.footprint.length;
    c.overview.toggle();
    const left = document.querySelectorAll(".compare-map, .overview-map").length;

    // As an image (the showcase may be in 3D by now), then as paths, which a tilted map or terrain refuses.
    c.page.change((p) => p.setPage({ paper: "A4", dpi: 96 }));
    c.page.setVector(false);
    await c.page.make();
    const printed = { ...window.__printed, error: c.page.state.error, status: document.getElementById("print-status").textContent };
    map.jumpTo({ pitch: 40 });
    c.page.setVector(true);
    await c.page.make();
    const tilted = c.page.state.error;
    c.page.change((p) => p.setPage({ paper: "A3", dpi: 300 }));
    return { all, in1890, year, back, frameShown, before, returned, after: c.bookmarks.state.bookmarks.length, clipped, divider, dividerAway, frameAway, footprint, left, printed, tilted };
  });
  const ok =
    r.all === 30 && r.in1890 === 7 && r.year === "Opened by 1890" && r.back === 30 && r.frameShown && r.returned && r.after === r.before &&
    /^inset/.test(r.clipped) && r.divider && !r.dividerAway && !r.frameAway && r.footprint > 3 && r.left === 0 &&
    r.printed.type === "application/pdf" && r.printed.size > 1000 && !r.printed.error && / MB in /.test(r.printed.status) &&
    /^mbt-map: a vector page needs a flat map: the map (is tilted|has terrain)$/.test(r.tilted);
  return { ok, ...r };
}
