// HTML of the individual / team report (used for the PDF in the desktop app and for printing in the web build). No Node or Electron APIs here.
"use strict";
const esc = (s) => String(s == null ? "" : s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
const list = (arr) => (arr && arr.length ? `<ul>${arr.map((x) => `<li>${esc(x)}</li>`).join("")}</ul>` : "");

const sec = (h, arr) => (arr && arr.length ? `<h4>${esc(h)}</h4>${list(arr)}` : "");

function bars(rows) {
  return `<div class="bars">${(rows || []).map((r) => `<div class="bar"><span class="bl">${esc(r.label)}</span><span class="bt"><i style="width:${Math.max(0, Math.min(100, +r.value || 0))}%;background:${esc(r.color || "#2bbf6a")}"></i></span><b>${Math.round(+r.value || 0)}%</b></div>`).join("")}</div>`;
}

function radar(rows) {
  const n = (rows || []).length;
  if (n < 3) return "";
  const cx = 150, cy = 130, R = 90;
  const pt = (i, f) => { const a = -Math.PI / 2 + (2 * Math.PI * i) / n; return [cx + Math.cos(a) * R * f, cy + Math.sin(a) * R * f]; };
  let g = "";
  for (const f of [0.25, 0.5, 0.75, 1]) g += `<polygon points="${rows.map((_, i) => pt(i, f).join(",")).join(" ")}" fill="none" stroke="#ccd" stroke-width="0.6"/>`;
  rows.forEach((r, i) => {
    const [x, y] = pt(i, 1), [lx, ly] = pt(i, 1.22);
    g += `<line x1="${cx}" y1="${cy}" x2="${x}" y2="${y}" stroke="#dde" stroke-width="0.6"/>`;
    g += `<text x="${lx}" y="${ly}" font-size="8" text-anchor="middle" fill="#334">${esc(r.label)} ${Math.round(r.value)}</text>`;
  });
  g += `<polygon points="${rows.map((r, i) => pt(i, Math.max(0.02, (+r.value || 0) / 100)).join(",")).join(" ")}" fill="rgba(43,191,106,.25)" stroke="#1e9e55" stroke-width="1.5"/>`;
  return `<svg viewBox="0 0 300 260" width="300" height="260">${g}</svg>`;
}

function memberHtml(m, L) {
  const imgs = [m.cardFront, m.cardBack].filter(Boolean).map((b) => `<img class="card" src="data:image/png;base64,${b}">`).join("");
  return `<section class="member">
  <div class="mhead">
    <div class="cards">${imgs}</div>
    <div class="minfo">
      <h2>${esc(m.name)} <small>${esc(m.character || "")}</small></h2>
      <div class="role" style="border-color:${esc(m.roleColor)};color:${esc(m.roleColor)}">${esc(m.roleTitle)}</div>
      <p class="muted">${esc(m.slotNote || "")}</p>
      <div class="kpis">
        <div><b>${Math.round(m.match)}%</b><span>${esc(L.match)}</span></div>
        <div><b>${esc(m.rating)}</b><span>${esc(L.rating)}</span></div>
        <div><b class="rar ${esc(m.rarity)}">${esc(m.rarity)}</b><span>${esc(L.rarity)}</span></div>
        ${m.mbti ? `<div><b>${esc(m.mbti)}</b><span>MBTI · ${esc(L.mbtiFit || "fit")} ${Math.round(m.mbtiFit || 0)}%</span></div>` : ""}
      </div>
      ${bars([{ label: L.fit, value: m.fit, color: m.roleColor }, { label: L.time, value: m.time, color: "#3fb6c8" }, { label: L.order, value: m.order, color: "#e0a92e" }, ...(m.mbti ? [{ label: "MBTI " + m.mbti, value: m.mbtiFit || 0, color: "#ff3ea5" }] : [])])}
    </div>
  </div>
  <div class="cols"><div>${radar(m.radar)}</div><div><h4>${esc(L.top)}</h4>${bars(m.top)}</div></div>
  <h3>${esc(L.reasons)}</h3>${(m.reasons || []).map((p) => `<p>${esc(p)}</p>`).join("")}
  <h3>${esc(L.tasks)}</h3>${list(m.tasks)}
  <h4>${esc(L.deliverables)}</h4>${list(m.deliverables)}
  ${m.prompts && m.prompts.length ? `<h4>${esc(L.prompts)}</h4>${list(m.prompts.map((p) => "“" + p + "”"))}` : ""}
  <h4>${esc(L.research)}</h4><ul class="refs">${(m.refs || []).map((r) => `<li>[${esc(r.id)}] ${esc(r.title)} — ${esc(r.who)} (${esc(r.year)}) <a href="${esc(r.url)}">${esc(r.url)}</a></li>`).join("")}</ul>
</section>`;
}

function html(p) {
  const L = p.L || {};
  const b = (p.project && p.project.brief) || {};
  const team = p.kind === "team";
  const members = p.members || [];
  const summary = team ? `
  <section>
    <h2>${esc(L.overview)}</h2>
    <p>${esc(b.summary || p.project.details || "")}</p>
    ${b.solution ? `<h4>${esc(L.solution)}</h4><p>${esc(b.solution)}</p>` : ""}
    <div class="cols"><div>${sec(L.requirements, b.requirements)}</div><div>${sec(L.designs, b.designs)}${sec(L.stack, b.tech_stack)}</div></div>
    <h2>${esc(L.team)}</h2>
    <table><tr><th>#</th><th>${esc(L.name)}</th><th>${esc(L.position)}</th><th>${esc(L.match)}</th><th>${esc(L.rating)}</th><th>${esc(L.rarity)}</th><th>MBTI</th></tr>
    ${members.map((m, i) => `<tr><td>${i + 1}</td><td>${esc(m.name)}</td><td style="color:${esc(m.roleColor)}">${esc(m.roleTitle)}</td><td>${Math.round(m.match)}%</td><td>${esc(m.rating)}</td><td class="rar ${esc(m.rarity)}">${esc(m.rarity)}</td><td>${esc(m.mbti || "")}${m.mbti ? ` <span class="muted">${Math.round(m.mbtiFit || 0)}%</span>` : ""}</td></tr>`).join("")}
    </table>
    <h4>${esc(L.composition)}</h4>${bars((p.composition || []).map((c) => ({ label: `${c.label} (${c.have}/${c.min}-${c.max})`, value: c.max ? (100 * c.have) / c.max : 0, color: c.color })))}
  </section>` : "";
  return `<!DOCTYPE html><html lang="${esc(p.lang)}" dir="${p.rtl ? "rtl" : "ltr"}"><head><meta charset="utf-8"><title>${esc(p.title)}</title>
<style>
@page { size: A4; margin: 14mm 12mm; }
body { font-family: "Segoe UI", "Leelawadee UI", "Noto Sans", "Noto Sans Thai", "Yu Gothic UI", "Microsoft YaHei UI", "Microsoft JhengHei UI", "Malgun Gothic", "Nirmala UI", "Segoe UI Historic", Arial, sans-serif; color: #1b2330; font-size: 10.5pt; line-height: 1.5; }
h1 { font-size: 20pt; margin: 0; color: #0b6b3a; } h2 { font-size: 15pt; margin: 14px 0 6px; } h3 { font-size: 12pt; margin: 12px 0 4px; color: #0b6b3a; } h4 { font-size: 10.5pt; margin: 10px 0 2px; }
.muted, small { color: #667; font-weight: normal; } header { border-bottom: 3px solid #1e9e55; padding-bottom: 6px; margin-bottom: 8px; }
section { margin-bottom: 10px; } .member { page-break-before: ${team ? "always" : "auto"}; }
.mhead { display: flex; gap: 14px; align-items: flex-start; } .cards { display: flex; gap: 6px; } .card { width: 120px; border-radius: 8px; box-shadow: 0 2px 6px rgba(0,0,0,.3); }
.minfo { flex: 1; } .role { display: inline-block; border: 2px solid; border-radius: 12px; padding: 2px 10px; font-weight: 600; }
.kpis { display: flex; gap: 16px; margin: 8px 0; } .kpis div { display: flex; flex-direction: column; } .kpis b { font-size: 16pt; } .kpis span { font-size: 8.5pt; color: #667; }
.bars .bar { display: flex; align-items: center; gap: 6px; margin: 2px 0; } .bl { width: 160px; font-size: 9pt; } .bt { flex: 1; height: 9px; background: #e8edf2; border-radius: 5px; overflow: hidden; } .bt i { display: block; height: 100%; } .bar b { width: 38px; text-align: end; font-size: 9pt; }
.cols { display: flex; gap: 16px; } .cols > div { flex: 1; } ul { margin: 2px 0 6px; padding-inline-start: 18px; } .refs { font-size: 8.5pt; } a { color: #1a5fb4; word-break: break-all; }
table { width: 100%; border-collapse: collapse; font-size: 9.5pt; } th, td { border-bottom: 1px solid #dde3ea; padding: 4px 6px; text-align: start; } th { background: #eef6f1; }
.rar { font-weight: 700; } .rar.SSR { color: #c8102e; } .rar.SR { color: #b8860b; } .rar.R { color: #1a5fb4; } .rar.U { color: #3a8f5a; }
footer { margin-top: 16px; font-size: 8pt; color: #889; border-top: 1px solid #dde; padding-top: 4px; }
</style></head><body>
<header><h1>${esc(p.title)}</h1><div class="muted">${esc(L.project)}: <b>${esc(p.project && p.project.name)}</b> · ${esc(L.date)}: ${esc(p.date)}</div></header>
${summary}
${members.map((m) => memberHtml(m, L)).join("")}
<footer>${esc(L.footer || "")}</footer>
</body></html>`;
}


module.exports = { html, esc };
