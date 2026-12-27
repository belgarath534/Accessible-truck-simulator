// A simple top-down picture of the road for sighted players. Never needed to play.

export class DriveView {
  constructor(canvas) {
    this.canvas = canvas;
    this.ctx = canvas.getContext('2d');
  }

  resize() {
    const dpr = window.devicePixelRatio || 1;
    const { clientWidth: w, clientHeight: h } = this.canvas;
    if (this.canvas.width !== Math.round(w * dpr) || this.canvas.height !== Math.round(h * dpr)) {
      this.canvas.width = Math.round(w * dpr);
      this.canvas.height = Math.round(h * dpr);
    }
    this.ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    return [w, h];
  }

  /** `v` is the bridge's view state. */
  draw(v) {
    const [w, h] = this.resize();
    if (!w || !h) return;
    const ctx = this.ctx;
    const ppm = Math.min(w / 22, h / 26);
    const cx = w / 2;
    ctx.fillStyle = '#213821';
    ctx.fillRect(0, 0, w, h);
    const laneW = v.laneWidth * ppm;
    const roadLeft = cx - laneW * 1.5;
    const roadRight = cx + laneW * 0.5;
    ctx.fillStyle = '#404040';
    ctx.fillRect(roadLeft, 0, roadRight - roadLeft, h);
    const dash = 4 * ppm, gap = 8 * ppm;
    const offset = (v.position % 12) * ppm;
    ctx.fillStyle = '#fff';
    for (let y = -dash - gap + offset; y < h; y += dash + gap) ctx.fillRect(cx - laneW / 2 - 2, y, 4, dash);
    ctx.fillRect(roadLeft, 0, 3, h);
    ctx.fillRect(roadRight - 3, 0, 3, h);
    ctx.textBaseline = 'top';
    if (Math.abs(v.curve) > 0.0005) {
      ctx.fillStyle = '#ff0';
      ctx.font = '600 22px system-ui, sans-serif';
      ctx.textAlign = 'center';
      ctx.fillText(v.curve > 0 ? 'Curve right ➡' : '⬅ Curve left', cx, 20);
    }
    for (const t of v.traffic) {
      const y = h * 0.7 - t.ahead * ppm;
      if (y < -100 || y > h + 100) continue;
      const len = (t.truck ? 14 : 4.5) * ppm, wid = (t.truck ? 2.5 : 1.9) * ppm;
      ctx.fillStyle = t.oncoming ? '#3b82f6' : '#f59e0b';
      ctx.fillRect(cx + t.lane * ppm - wid / 2, y - len / 2, wid, len);
    }
    ctx.save();
    ctx.translate(cx + v.lateral * ppm, h * 0.7);
    ctx.rotate(v.heading);
    const tw = 2.5 * ppm, tl = 7 * ppm;
    ctx.fillStyle = '#e33';
    ctx.fillRect(-tw / 2, -tl / 2, tw, tl * 0.3);
    ctx.fillStyle = '#d9d9d9';
    ctx.fillRect(-tw / 2, -tl / 2 + tl * 0.33, tw, tl * 0.67);
    ctx.restore();
    const metric = v.units === 'metric';
    ctx.fillStyle = '#fff';
    ctx.textAlign = 'left';
    ctx.font = '600 34px system-ui, sans-serif';
    ctx.fillText(`${Math.round(v.speed * (metric ? 3.6 : 2.23694))} ${metric ? 'km/h' : 'mph'}`, 20, 20);
    const status = [v.vehicle];
    if (v.engine === 'off') status.push('Engine off');
    else if (v.engine === 'starting') status.push('Starting…');
    else status.push(`Gear ${v.gear}  ${Math.round(v.rpm)} rpm`);
    if (v.signal !== 'off') status.push(v.signal === 'left' ? '◀ signal' : 'signal ▶');
    status.push(`Fuel ${Math.round(v.fuel * 100)}%`);
    if (v.remaining >= 0) status.push(`${(v.remaining / (metric ? 1000 : 1609.34)).toFixed(1)} ${metric ? 'km' : 'mi'} to go`);
    ctx.font = '600 17px system-ui, sans-serif';
    ctx.fillText(status.join('   '), 20, 64);
  }
}
