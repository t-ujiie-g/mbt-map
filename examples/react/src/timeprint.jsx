// The Time & print tab in React, over the controllers the plain-DOM examples draw with the DOM.
import { useEffect, useState } from "react";
import { DPI_CHOICES, PAPER_CHOICES, SCALE_CHOICES, printStatus, timePrintControllers } from "../../shared/timeprint.js";
import { useController } from "./use-controller.js";

/**
 * The tab's controllers made once per map and destroyed with it; `styleOf(basemap)` is the showcase's
 * style over that basemap (read when a map is added, so the first one given serves). `shown` while the tab is open.
 */
export function TimePrint({ map, styleOf, shown }) {
  const [c, setC] = useState(null);
  useEffect(() => {
    const next = timePrintControllers(map, styleOf);
    setC(next);
    return () => next.destroy();
  }, [map]);
  return c && <TimePrintTab c={c} shown={shown} />;
}

function TimePrintTab({ c, shown }) {
  const years = useController(c.years);
  const bookmarks = useController(c.bookmarks);
  const compare = useController(c.compare);
  const overview = useController(c.overview);
  const swipe = useController(c.compare.swipe);
  const page = useController(c.page.print);
  const job = useController(c.page);
  useEffect(() => {
    c.page.showFrame(shown);
  }, [c, shown]);
  const last = years.index === years.lastIndex;
  return (
    <>
      <h2>Yamanote Line stations by the year they opened</h2>
      <div className="time-row">
        <button id="time-play" aria-pressed={years.playing} onClick={() => c.years.toggle()}>{years.playing ? "Pause" : "Play"}</button>
        <input id="time-slider" type="range" min="0" step="1" max={years.lastIndex} value={years.index} aria-label="Opened by" aria-valuetext={`Opened by ${years.extent[1]}`} onChange={(e) => c.years.setIndex(Number(e.target.value))} />
      </div>
      <p id="time-year" className="hint">{last ? "Every station" : `Opened by ${years.extent[1]}`}</p>
      <h2>Bookmarks</h2>
      <ul id="bookmarks" className="bookmarks">
        {bookmarks.bookmarks.map((b) => (
          <li key={b.id}>
            <button className="go" aria-pressed={b.id === bookmarks.active} onClick={() => c.bookmarks.goTo(b.id)}>{b.name}</button>
            <button aria-label={`Remove ${b.name}`} onClick={() => c.bookmarks.remove(b.id)}>×</button>
          </li>
        ))}
      </ul>
      <div className="chips"><button id="bookmark-add" onClick={() => c.bookmarks.add()}>Bookmark the view</button></div>
      <h2>Compare</h2>
      <div className="chips">
        <button id="compare" aria-pressed={compare.on} onClick={() => c.compare.toggle()}>Swipe to the aerial photos</button>
        <button id="overview" aria-pressed={overview.on} onClick={() => c.overview.toggle()}>Overview map</button>
      </div>
      {compare.on && shown && (
        <div
          className="compare-divider"
          role="separator"
          tabIndex={0}
          aria-label="Divider between the map and the photos"
          aria-valuenow={swipe.valueNow}
          style={{ left: `${swipe.position * 100}%` }}
          onKeyDown={(e) => c.compare.swipe.key(e.nativeEvent)}
          onPointerDown={(e) => {
            e.currentTarget.setPointerCapture(e.pointerId);
            c.compare.swipe.dragStart();
          }}
          onPointerMove={(e) => c.compare.swipe.dragTo(e.clientX, e.clientY, document.body.getBoundingClientRect())}
          onPointerUp={() => c.compare.swipe.dragEnd()}
          onPointerCancel={() => c.compare.swipe.dragEnd()}
        />
      )}
      <h2>Print to PDF</h2>
      <div className="print-form">
        <label>Paper <select id="print-paper" value={page.page.paper} onChange={(e) => c.page.change((p) => p.setPage({ paper: e.target.value }))}>{PAPER_CHOICES.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></label>
        <label>Resolution <select id="print-dpi" value={page.page.dpi} onChange={(e) => c.page.change((p) => p.setPage({ dpi: Number(e.target.value) }))}>{DPI_CHOICES.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></label>
        <label>Scale <select id="print-scale" value={page.fixedScale ?? ""} onChange={(e) => c.page.change((p) => p.setScale(e.target.value ? Number(e.target.value) : null))}>{SCALE_CHOICES.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></label>
        <label className="check"><input id="print-vector" type="checkbox" checked={job.vector} onChange={(e) => c.page.setVector(e.target.checked)} /> Lines and areas as paths</label>
      </div>
      <div className="chips">
        <button id="print-make" disabled={page.printing} onClick={() => void c.page.make()}>Make the PDF</button>
        <a id="print-download" download="mbt-map.pdf" hidden={!job.url} href={job.url ?? ""}>Download</a>
      </div>
      <p id="print-status" className="hint">{printStatus(page, job)}</p>
    </>
  );
}
