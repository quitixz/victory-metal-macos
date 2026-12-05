//! In-game F1 Debug Overlay HUD (`VICTORY_HUD=1` or toggled at runtime via
//! `F1` -> `VictoryPresentHud`): rasterizes a double-buffered shared `MTLBuffer`
//! RGBA8 bitmap with crisp 5x7 text, 60-frame sparkline, VRAM bar, and status
//! badges, and blends it into the presented drawable via `overlay_hud`.

use super::*;
use victory_metal::external::{
    HUD_FLAG_ASYNC_COMPUTE, HUD_FLAG_ASYNC_PRESENT, HUD_FLAG_CHAIN, HUD_FLAG_FRAMEGEN,
    HUD_FLAG_METALFX, HudStats,
};
use victory_metal::present::{COMPUTE_DISPATCH_THREADS, COMPUTE_SET_TEXTURE, CmdDispatchThreads, CmdSetTexture};
use victory_metal::{CmdBase, CmdSetBuffer, CmdSetPso, Size, compute};

pub(crate) const HUD_X: u32 = 16;
pub(crate) const HUD_Y: u32 = 16;
pub(crate) const HUD_W: u32 = 352;
pub(crate) const HUD_H: u32 = 224;
const HEADER_WORDS: usize = 4;
const PIXEL_WORDS: usize = (HUD_W as usize) * (HUD_H as usize);
const BUFFER_BYTES: usize = (HEADER_WORDS + PIXEL_WORDS) * 4;

pub(crate) struct HudState {
    stats: HudStats,
    dirty: bool,
    buffers: [(Handle, *mut u8); 2],
    slot: usize,
}

// SAFETY: `SwapChain::state` mutex serializes access to the mapped buffer pointers.
unsafe impl Send for HudState {}

impl Default for HudState {
    fn default() -> Self {
        Self {
            stats: HudStats::default(),
            dirty: false,
            buffers: [(0, std::ptr::null_mut()); 2],
            slot: 0,
        }
    }
}

impl HudState {
    pub(crate) fn update(&mut self, stats: HudStats) {
        self.stats = stats;
        self.dirty = true;
    }

    pub(crate) fn is_visible(&self) -> bool {
        self.stats.visible != 0
    }

    pub(crate) fn release(&mut self, wm: &Winemetal) {
        for (buf, cpu) in &mut self.buffers {
            if *buf != 0 {
                // SAFETY: our shared `MTLBuffer`, released once on drop.
                unsafe { (wm.NSObject_release)(*buf) };
                *buf = 0;
            }
            *cpu = std::ptr::null_mut();
        }
    }

    fn ensure_buffers(&mut self, gpu: &Gpu) -> bool {
        for (buf, cpu) in &mut self.buffers {
            if *buf == 0 {
                let Some((b, _, p)) = gpu.wm.new_buffer(
                    gpu.device,
                    BUFFER_BYTES as u64,
                    victory_metal::STORAGE_SHARED,
                ) else {
                    return false;
                };
                if p.is_null() {
                    // SAFETY: unusable null-mapped buffer; release immediately.
                    unsafe { (gpu.wm.NSObject_release)(b) };
                    return false;
                }
                *buf = b;
                *cpu = p;
            }
        }
        true
    }
}

fn hud_pipeline(gpu: &Gpu) -> Option<Handle> {
    static PSO: OnceLock<Option<Handle>> = OnceLock::new();
    *PSO.get_or_init(|| kernels::pipeline(gpu, c"overlay_hud"))
}

pub(crate) fn encode(
    gpu: &Gpu,
    cmdbuf: Handle,
    source: Handle,
    target: Handle,
    hud: &mut HudState,
) {
    if !hud.is_visible() {
        return;
    }
    let Some(pso) = hud_pipeline(gpu) else {
        return;
    };
    if !hud.ensure_buffers(gpu) {
        return;
    }

    if hud.dirty {
        hud.slot ^= 1;
        let ptr = hud.buffers[hud.slot].1;
        // SAFETY: `ensure_buffers` allocated and verified at least `BUFFER_BYTES`.
        let words = unsafe {
            std::slice::from_raw_parts_mut(ptr.cast::<u32>(), HEADER_WORDS + PIXEL_WORDS)
        };
        rasterize(&hud.stats, words);
        hud.dirty = false;
    }

    let buffer = hud.buffers[hud.slot].0;
    let dispatch = CmdDispatchThreads {
        base: CmdBase::new(COMPUTE_DISPATCH_THREADS),
        size: Size {
            width: u64::from(HUD_W),
            height: u64::from(HUD_H),
            depth: 1,
        },
    };
    let mut dst = CmdSetTexture {
        base: CmdBase::new(COMPUTE_SET_TEXTURE),
        texture: target,
        index: 1,
    };
    dst.base.next.ptr = (&raw const dispatch).cast();
    let mut src = CmdSetTexture {
        base: CmdBase::new(COMPUTE_SET_TEXTURE),
        texture: source,
        index: 0,
    };
    src.base.next.ptr = (&raw const dst).cast();
    let mut set_buf = CmdSetBuffer {
        base: CmdBase::new(compute::SET_BUFFER),
        buffer,
        offset: 0,
        index: 0,
    };
    set_buf.base.next.ptr = (&raw const src).cast();
    let mut set_pso = CmdSetPso {
        base: CmdBase::new(compute::SET_PSO),
        pso,
        threadgroup_size: Size {
            width: 16,
            height: 16,
            depth: 1,
        },
    };
    set_pso.base.next.ptr = (&raw const set_buf).cast();

    // SAFETY: winemetal calls inside an active autorelease pool; commands live
    // on this stack until `encodeCommands` returns.
    unsafe {
        let encoder = (gpu.wm.MTLCommandBuffer_computeCommandEncoder)(cmdbuf, false);
        (gpu.wm.MTLComputeCommandEncoder_encodeCommands)(encoder, &set_pso.base);
        (gpu.wm.MTLCommandEncoder_endEncoding)(encoder);
    }
}

const fn rgba(r: u8, g: u8, b: u8, a: u8) -> u32 {
    (r as u32) | ((g as u32) << 8) | ((b as u32) << 16) | ((a as u32) << 24)
}

fn clean_f32(v: f32) -> f32 {
    if v.is_finite() && v >= 0.0 { v } else { 0.0 }
}

pub(crate) fn rasterize(stats: &HudStats, out: &mut [u32]) {
    if out.len() < HEADER_WORDS + PIXEL_WORDS {
        return;
    }
    out[0] = HUD_X;
    out[1] = HUD_Y;
    out[2] = HUD_W;
    out[3] = HUD_H;
    let pixels = &mut out[HEADER_WORDS..HEADER_WORDS + PIXEL_WORDS];
    let w = HUD_W as usize;
    let h = HUD_H as usize;

    // Background gradient + 1 px Vice City coral border.
    for y in 0..h {
        let top_bg = rgba(12, 14, 22, 218);
        let bot_bg = rgba(8, 10, 16, 226);
        let row_bg = if y < h / 2 { top_bg } else { bot_bg };
        let row = &mut pixels[y * w..(y + 1) * w];
        row.fill(row_bg);
        if y == 0 || y + 1 == h {
            row.fill(rgba(255, 92, 148, 225));
        } else {
            row[0] = rgba(255, 92, 148, 225);
            row[w - 1] = rgba(255, 92, 148, 225);
        }
    }

    // Header
    draw_text(pixels, 12, 8, 1, "VICTORY METAL DEBUG", rgba(242, 244, 250, 255));
    draw_text(pixels, 312, 8, 1, "[F1]", rgba(255, 112, 166, 255));
    fill_rect(pixels, 12, 20, HUD_W - 24, 1, rgba(255, 92, 148, 110));

    // Big FPS readout
    let fps = clean_f32(stats.fps);
    let pres_fps = clean_f32(stats.presented_fps);
    let fps_color = if fps >= 30.0 {
        rgba(86, 238, 144, 255)
    } else if fps >= 15.0 {
        rgba(255, 204, 72, 255)
    } else {
        rgba(255, 122, 92, 255)
    };
    let fg_on = (stats.flags & HUD_FLAG_FRAMEGEN) != 0 && stats.framegen_mult_x100 > 105;
    let fps_str = if fg_on {
        format!("{fps:.1}>{pres_fps:.1} FG")
    } else {
        format!("{fps:.1} FPS")
    };
    draw_text(pixels, 12, 27, 2, &fps_str, fps_color);

    let low1 = clean_f32(stats.low_1pct_fps);
    let low_str = format!("1%L {low1:.1}");
    draw_text(pixels, 252, 33, 1, &low_str, rgba(190, 200, 220, 255));

    // Frame timing
    let fms = clean_f32(stats.frame_ms);
    let p95 = clean_f32(stats.frame_ms_p95);
    let timing_str = format!("FRAME {fms:>5.1} MS   P95 {p95:>5.1} MS");
    draw_text(pixels, 12, 50, 1, &timing_str, rgba(215, 224, 240, 255));

    // 60-frame sparkline chart (328 x 36)
    let gx = 12u32;
    let gy = 63u32;
    let gw = 328u32;
    let gh = 36u32;
    fill_rect(pixels, gx, gy, gw, gh, rgba(6, 8, 13, 235));
    stroke_rect(pixels, gx, gy, gw, gh, rgba(68, 76, 98, 220));

    let count = (stats.history_len as usize).min(60);
    let mut peak_ms = 120.0f32;
    for &x10 in &stats.history_ms_x10[..count] {
        peak_ms = peak_ms.max(f32::from(x10) / 10.0);
    }
    peak_ms = peak_ms.min(350.0);

    // 33 ms & 100 ms guides
    for (ref_ms, col) in [(33.3f32, rgba(70, 185, 115, 90)), (100.0f32, rgba(235, 175, 60, 90))] {
        let ratio = (ref_ms / peak_ms).clamp(0.0, 1.0);
        let ly = gy + gh - 2 - ((gh - 4) as f32 * ratio).round() as u32;
        fill_rect(pixels, gx + 1, ly, gw - 2, 1, col);
    }

    let slot_w = 5u32;
    let start_x = gx + 14;
    for (i, &x10) in stats.history_ms_x10[..count].iter().enumerate() {
        let ms = f32::from(x10) / 10.0;
        let frac = (ms / peak_ms).clamp(0.05, 1.0);
        let bh = (((gh - 4) as f32) * frac).round().max(1.0) as u32;
        let bx = start_x + (i as u32) * slot_w;
        if bx + 4 >= gx + gw {
            break;
        }
        let by = gy + gh - 2 - bh;
        let bcol = if ms <= 33.5 {
            rgba(86, 238, 144, 240)
        } else if ms <= 100.0 {
            rgba(255, 204, 72, 240)
        } else {
            rgba(255, 92, 128, 240)
        };
        fill_rect(pixels, bx, by, 4, bh, bcol);
    }

    // GPU / CPU / Draws
    let gpu_ms = clean_f32(stats.gpu_ms);
    let prep_ms = clean_f32(stats.cpu_prep_ms);
    let gpu_line = format!("GPU  {gpu_ms:>5.1} MS   PREP  {prep_ms:>5.1} MS");
    draw_text(pixels, 12, 108, 1, &gpu_line, rgba(162, 224, 255, 255));

    let cpu_pct = clean_f32(stats.cpu_load_pct);
    let draws = stats.draws;
    let cpu_line = format!("CPU  {cpu_pct:>4.0}%      DRAWS {draws:>5}");
    draw_text(pixels, 12, 122, 1, &cpu_line, rgba(215, 224, 240, 255));

    // VRAM + Bar
    let vram_used_gb = clean_f32(stats.vram_used_mb) / 1024.0;
    let vram_budget_gb = clean_f32(stats.vram_budget_mb) / 1024.0;
    let vram_line = format!("VRAM {vram_used_gb:>4.2} / {vram_budget_gb:>4.2} GB");
    draw_text(pixels, 12, 136, 1, &vram_line, rgba(236, 240, 248, 255));

    let bx = 12u32;
    let by = 148u32;
    let bw = 328u32;
    let bh = 8u32;
    fill_rect(pixels, bx, by, bw, bh, rgba(18, 22, 34, 240));
    stroke_rect(pixels, bx, by, bw, bh, rgba(72, 82, 108, 220));
    let vram_frac = if stats.vram_budget_mb > 1.0 {
        (clean_f32(stats.vram_used_mb) / stats.vram_budget_mb).clamp(0.0, 1.0)
    } else {
        0.0
    };
    let fill_w = (((bw - 2) as f32) * vram_frac).round() as u32;
    let bar_col = if vram_frac > 0.85 {
        rgba(255, 92, 128, 245)
    } else if vram_frac > 0.70 {
        rgba(255, 196, 70, 245)
    } else {
        rgba(96, 212, 255, 245)
    };
    if fill_w > 0 {
        fill_rect(pixels, bx + 1, by + 1, fill_w, bh - 2, bar_col);
    }

    // RAM + Render scale
    let ram_gb = clean_f32(stats.ram_used_mb) / 1024.0;
    let scale = (stats.render_scale_x100.max(10) as f32) / 100.0;
    let ram_line = format!("RAM  {ram_gb:>4.2} GB   SCALE {scale:>4.2}X");
    draw_text(pixels, 12, 165, 1, &ram_line, rgba(196, 206, 224, 255));

    // Bottom status badges
    let mut px = 12u32;
    let badges = [
        ("METAL", true, rgba(96, 212, 255, 235)),
        ("CHAIN", (stats.flags & HUD_FLAG_CHAIN) != 0, rgba(120, 236, 170, 235)),
        ("AP", (stats.flags & HUD_FLAG_ASYNC_PRESENT) != 0, rgba(120, 236, 170, 235)),
        ("AC", (stats.flags & HUD_FLAG_ASYNC_COMPUTE) != 0, rgba(255, 204, 72, 235)),
        ("MFX", (stats.flags & HUD_FLAG_METALFX) != 0, rgba(255, 112, 166, 235)),
        ("FG", (stats.flags & HUD_FLAG_FRAMEGEN) != 0, rgba(255, 112, 166, 235)),
    ];
    for (label, active, fg) in badges {
        let bw = (label.len() as u32) * 6 + 10;
        let bg = if active {
            rgba(38, 44, 62, 240)
        } else {
            rgba(18, 20, 28, 190)
        };
        let border = if active { fg } else { rgba(64, 70, 88, 160) };
        let tcol = if active { fg } else { rgba(110, 118, 136, 180) };
        fill_rect(pixels, px, 192, bw, 16, bg);
        stroke_rect(pixels, px, 192, bw, 16, border);
        draw_text(pixels, px + 5, 196, 1, label, tcol);
        px += bw + 6;
    }
}

fn fill_rect(pixels: &mut [u32], x: u32, y: u32, rw: u32, rh: u32, color: u32) {
    let x0 = x.min(HUD_W) as usize;
    let x1 = x.saturating_add(rw).min(HUD_W) as usize;
    let y0 = y.min(HUD_H) as usize;
    let y1 = y.saturating_add(rh).min(HUD_H) as usize;
    for py in y0..y1 {
        pixels[py * (HUD_W as usize) + x0..py * (HUD_W as usize) + x1].fill(color);
    }
}

fn stroke_rect(pixels: &mut [u32], x: u32, y: u32, rw: u32, rh: u32, color: u32) {
    if rw == 0 || rh == 0 {
        return;
    }
    fill_rect(pixels, x, y, rw, 1, color);
    fill_rect(pixels, x, y + rh - 1, rw, 1, color);
    fill_rect(pixels, x, y, 1, rh, color);
    fill_rect(pixels, x + rw - 1, y, 1, rh, color);
}

fn draw_text(pixels: &mut [u32], mut x: u32, y: u32, scale: u32, text: &str, color: u32) {
    let step = 6 * scale;
    for ch in text.chars() {
        let bits = glyph(ch);
        for (row_idx, &row) in bits.iter().enumerate() {
            for col in 0..5u32 {
                if (row >> (4 - col)) & 1 != 0 {
                    fill_rect(
                        pixels,
                        x + col * scale,
                        y + (row_idx as u32) * scale,
                        scale,
                        scale,
                        color,
                    );
                }
            }
        }
        x += step;
    }
}

fn glyph(ch: char) -> [u8; 7] {
    match ch.to_ascii_uppercase() {
        'A' => [0b01110, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001],
        'B' => [0b11110, 0b10001, 0b10001, 0b11110, 0b10001, 0b10001, 0b11110],
        'C' => [0b01110, 0b10001, 0b10000, 0b10000, 0b10000, 0b10001, 0b01110],
        'D' => [0b11110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b11110],
        'E' => [0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b11111],
        'F' => [0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b10000],
        'G' => [0b01110, 0b10001, 0b10000, 0b10111, 0b10001, 0b10001, 0b01110],
        'H' => [0b10001, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001],
        'I' => [0b01110, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        'J' => [0b00111, 0b00010, 0b00010, 0b00010, 0b10010, 0b10010, 0b01100],
        'K' => [0b10001, 0b10010, 0b10100, 0b11000, 0b10100, 0b10010, 0b10001],
        'L' => [0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b11111],
        'M' => [0b10001, 0b11011, 0b10101, 0b10101, 0b10001, 0b10001, 0b10001],
        'N' => [0b10001, 0b11001, 0b10101, 0b10011, 0b10001, 0b10001, 0b10001],
        'O' => [0b01110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110],
        'P' => [0b11110, 0b10001, 0b10001, 0b11110, 0b10000, 0b10000, 0b10000],
        'Q' => [0b01110, 0b10001, 0b10001, 0b10001, 0b10101, 0b10010, 0b01101],
        'R' => [0b11110, 0b10001, 0b10001, 0b11110, 0b10100, 0b10010, 0b10001],
        'S' => [0b01111, 0b10000, 0b10000, 0b01110, 0b00001, 0b00001, 0b11110],
        'T' => [0b11111, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100],
        'U' => [0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110],
        'V' => [0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01010, 0b00100],
        'W' => [0b10001, 0b10001, 0b10001, 0b10101, 0b10101, 0b11011, 0b10001],
        'X' => [0b10001, 0b10001, 0b01010, 0b00100, 0b01010, 0b10001, 0b10001],
        'Y' => [0b10001, 0b10001, 0b01010, 0b00100, 0b00100, 0b00100, 0b00100],
        'Z' => [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b10000, 0b11111],
        '0' => [0b01110, 0b10001, 0b10011, 0b10101, 0b11001, 0b10001, 0b01110],
        '1' => [0b00100, 0b01100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        '2' => [0b01110, 0b10001, 0b00001, 0b00110, 0b01000, 0b10000, 0b11111],
        '3' => [0b11110, 0b00001, 0b00001, 0b01110, 0b00001, 0b00001, 0b11110],
        '4' => [0b00010, 0b00110, 0b01010, 0b10010, 0b11111, 0b00010, 0b00010],
        '5' => [0b11111, 0b10000, 0b11110, 0b00001, 0b00001, 0b10001, 0b01110],
        '6' => [0b01110, 0b10000, 0b11110, 0b10001, 0b10001, 0b10001, 0b01110],
        '7' => [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b01000, 0b01000],
        '8' => [0b01110, 0b10001, 0b10001, 0b01110, 0b10001, 0b10001, 0b01110],
        '9' => [0b01110, 0b10001, 0b10001, 0b01111, 0b00001, 0b00001, 0b01110],
        '.' => [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b01100, 0b01100],
        ',' => [0b00000, 0b00000, 0b00000, 0b00000, 0b00100, 0b00100, 0b01000],
        ':' => [0b00000, 0b01100, 0b01100, 0b00000, 0b01100, 0b01100, 0b00000],
        '/' => [0b00001, 0b00010, 0b00010, 0b00100, 0b01000, 0b01000, 0b10000],
        '%' => [0b11001, 0b11010, 0b00010, 0b00100, 0b01000, 0b01011, 0b10011],
        '+' => [0b00000, 0b00100, 0b00100, 0b11111, 0b00100, 0b00100, 0b00000],
        '-' => [0b00000, 0b00000, 0b00000, 0b11111, 0b00000, 0b00000, 0b00000],
        '>' => [0b10000, 0b01000, 0b00100, 0b00010, 0b00100, 0b01000, 0b10000],
        '[' => [0b01110, 0b01000, 0b01000, 0b01000, 0b01000, 0b01000, 0b01110],
        ']' => [0b01110, 0b00010, 0b00010, 0b00010, 0b00010, 0b00010, 0b01110],
        '(' => [0b00100, 0b01000, 0b10000, 0b10000, 0b10000, 0b01000, 0b00100],
        ')' => [0b00100, 0b00010, 0b00001, 0b00001, 0b00001, 0b00010, 0b00100],
        '_' => [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b11111],
        _ => [0; 7],
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rasterize_writes_header_and_handles_edge_values() {
        let mut buf = vec![0u32; HEADER_WORDS + PIXEL_WORDS];
        let stats = HudStats {
            visible: 1,
            fps: f32::NAN,
            presented_fps: f32::INFINITY,
            frame_ms: 98.5,
            frame_ms_p95: 152.0,
            low_1pct_fps: -1.0,
            gpu_ms: 76.2,
            cpu_prep_ms: 14.1,
            cpu_load_pct: 48.0,
            vram_used_mb: 7400.0,
            vram_budget_mb: 0.0,
            ram_used_mb: 4900.0,
            draws: 780,
            framegen_mult_x100: 100,
            render_scale_x100: 100,
            flags: HUD_FLAG_METALFX | HUD_FLAG_CHAIN | HUD_FLAG_ASYNC_PRESENT,
            history_len: 3,
            history_ms_x10: [300, 980, 1500, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        };
        rasterize(&stats, &mut buf);
        assert_eq!(&buf[0..4], &[HUD_X, HUD_Y, HUD_W, HUD_H]);
        assert!(buf[HEADER_WORDS..].iter().all(|&p| (p >> 24) > 0));
    }
}
