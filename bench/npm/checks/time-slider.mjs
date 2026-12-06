// The time slider sample, driven through its own controls: the stations the map draws at each stop, in
// each mode, and after playing to the end.
export async function timeSliderChecks(page) {
  const shown = () => page.textContent("#shown");
  const count = async (act, expected) => {
    await act();
    await page.waitForFunction((e) => document.querySelector("#shown").textContent.startsWith(e), expected, { timeout: 30_000 });
    return shown();
  };
  const first = await count(async () => {}, "1870: 0 of 12");
  const next = await count(() => page.click("#next"), "1870–1880: 1 of 12");
  const dragged = await count(() => page.fill("#slider", "5"), "1870–1920: 9 of 12");
  const windowed = await count(() => page.selectOption("#mode", "window"), "1920–1950: 1 of 12");
  const instant = await count(() => page.selectOption("#mode", "instant"), "1920: 0 of 12");
  await page.selectOption("#mode", "cumulative-from-start");
  await page.fill("#slider", "13");
  const played = await count(() => page.click("#play"), "1870–2020: 12 of 12");
  await page.waitForFunction(() => document.querySelector("#play").textContent === "Play");
  const ended = await page.evaluate(() => [document.querySelector("#next").disabled, document.querySelector("#slider").value]);
  const ok = next.includes("Shinagawa") && windowed.includes("Okachimachi") && ended[0] === true && ended[1] === "15";
  return [ok, { first, next, dragged, windowed, instant, played, ended }];
}
