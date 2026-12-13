---
name: diagram-geometry
description: Measure SVG labels against the viewBox before delivering a diagram. Migrated out of the bundled `architecture-diagram` skill.
author: Higgs
version: '1.0.0'
updated: '2026-12-13'
---

# Diagram geometry

Geometry defects are invisible in the markup: an SVG viewport clips silently at the viewBox edge, so
an annotation that overruns it looks correct in the file and is cut off in the browser. Render and
measure before handing the diagram over. Companion to the bundled `architecture-diagram` skill, which
covers the drawing itself.

The snippet below runs **in the browser tool**, not in the page — the "no JavaScript" output
requirement is about the artefact you ship:

```javascript
// browser tool, page loaded — returns [] when every label fits its viewBox
(() => {
  const bad = [];
  document.querySelectorAll('svg').forEach(svg => {
    const [,,W,H] = svg.getAttribute('viewBox').split(' ').map(Number);
    svg.querySelectorAll('text').forEach(t => {
      const b = t.getBBox();
      if (b.x + b.width > W - 1 || b.y + b.height > H - 1)
        bad.push({svg: svg.id, txt: t.textContent.slice(0,40),
                  right: Math.round(b.x + b.width), bottom: Math.round(b.y + b.height)});
    });
  });
  return JSON.stringify(bad);
})()
```

## The four rules that fix what it finds

- **Estimate at ~0.6em per glyph, then measure.** A 120-character annotation at 11.5px is ~850px wide
  — wider than a 720-unit viewBox, and hand-estimation under-counts it every time.
- **Fix overflow by growing the viewBox**, not by shrinking the font: the type scale is part of the
  design, and a smaller label reads as a mistake.
- **Keep a path's label clear of the path and of the boxes it passes.** A label 6px above a dashed
  segment collides once descenders are counted; put it below with ~14px of clearance, or shorten it to
  fit between the legs of a return loop.
- **Capture crops at 1.5–2× and look at them.** A defect at the edge of a crop may be the crop itself
  — re-capture with the element's full height before editing anything.

---

*Migrated 13 December 2026 out of the bundled `architecture-diagram` skill so that skill could be
returned to stock and resume receiving upstream updates.*
