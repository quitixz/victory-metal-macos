//! In-game F1 debug telemetry collector (`VICTORY_HUD=1` at launch or `F1`
//! toggle at runtime). Sends compact rolling metrics to `victory-d3d12` via
//! `VictoryPresentHud` so the Metal compute overlay renders without Touching
//! Cocoa UI threads or stealing `Meter` / `framegen` log counters.

use std::collections::VecDeque;
use std::sync::atomic::Ordering;
use std::time::{Duration, Instant};

use victory_metal::external::{
    HUD_FLAG_ASYNC_COMPUTE, HUD_FLAG_ASYNC_PRESENT, HUD_FLAG_CHAIN, HUD_FLAG_FRAMEGEN,
    HUD_FLAG_METALFX, HudStats,
};
use windows::Win32::Graphics::Dxgi::IDXGISwapChain3;
use windows_sys::Win32::Foundation::FILETIME;
use windows_sys::Win32::System::SystemInformation::{GetSystemInfo, SYSTEM_INFO};
use windows_sys::Win32::System::Threading::{GetCurrentProcess, GetProcessTimes};
use windows_sys::Win32::UI::Input::KeyboardAndMouse::GetAsyncKeyState;

const VK_F1: i32 = 0x70;
const SAMPLE_INTERVAL: Duration = Duration::from_millis(250);
const WINDOW_CAP: usize = 120;

pub(crate) struct Hud {
    visible: bool,
    synced_once: bool,
    f1_was_down: bool,
    last_frame: Instant,
    last_push: Instant,
    frames_in_tick: u32,
    history_ms: VecDeque<f32>,
    prev_prep_us: u64,
    prev_gpu_us: u64,
    prev_draws: u64,
    prev_fg: (u64, u64),
    prev_cpu_100ns: u64,
    prev_cpu_wall: Instant,
    num_cpus: f64,
    static_flags: u32,
    render_scale_x100: u32,
}

impl Hud {
    pub(crate) fn new() -> Self {
        let now = Instant::now();
        let visible = std::env::var("VICTORY_HUD").is_ok_and(|v| v == "1");
        let [prep, gpu] = crate::host::HUD_SUBMISSION_US
            .each_ref()
            .map(|c| c.load(Ordering::Relaxed));
        let draws = crate::draw::drawn();
        let fg = crate::external::framegen_presented_totals();
        let cpu_100ns = process_cpu_time_100ns();
        let num_cpus = logical_cpu_count();
        let static_flags = read_static_flags();
        let render_scale_x100 = read_render_scale_x100();

        Self {
            visible,
            synced_once: false,
            f1_was_down: false,
            last_frame: now,
            last_push: now - SAMPLE_INTERVAL,
            frames_in_tick: 0,
            history_ms: VecDeque::with_capacity(WINDOW_CAP),
            prev_prep_us: prep,
            prev_gpu_us: gpu,
            prev_draws: draws,
            prev_fg: fg,
            prev_cpu_100ns: cpu_100ns,
            prev_cpu_wall: now,
            num_cpus,
            static_flags,
            render_scale_x100,
        }
    }

    pub(crate) fn tick(&mut self, swap_chain: &IDXGISwapChain3) {
        let now = Instant::now();
        let dt_ms = (now - self.last_frame).as_secs_f32() * 1000.0;
        self.last_frame = now;
        if dt_ms.is_finite() && dt_ms > 0.0 {
            if self.history_ms.len() >= WINDOW_CAP {
                self.history_ms.pop_front();
            }
            self.history_ms.push_back(dt_ms);
            self.frames_in_tick = self.frames_in_tick.saturating_add(1);
        }

        // SAFETY: plain keyboard state query for virtual key VK_F1.
        let f1_down = unsafe { GetAsyncKeyState(VK_F1) } < 0;
        let toggled = f1_down && !self.f1_was_down;
        self.f1_was_down = f1_down;
        if toggled {
            self.visible = !self.visible;
            if !self.visible {
                let off = HudStats {
                    visible: 0,
                    ..HudStats::default()
                };
                crate::external::update_hud(swap_chain, &off);
                self.synced_once = true;
                return;
            }
        }

        let due = !self.synced_once || toggled || now.duration_since(self.last_push) >= SAMPLE_INTERVAL;
        if !self.visible {
            if !self.synced_once {
                let off = HudStats {
                    visible: 0,
                    ..HudStats::default()
                };
                crate::external::update_hud(swap_chain, &off);
                self.synced_once = true;
            }
            return;
        }
        if !due {
            return;
        }

        self.synced_once = true;
        let wall_s = (now - self.last_push).as_secs_f64().max(0.001);
        self.last_push = now;

        let frames = self.frames_in_tick.max(1) as f64;
        self.frames_in_tick = 0;

        let cur_prep = crate::host::HUD_SUBMISSION_US[0].load(Ordering::Relaxed);
        let cur_gpu = crate::host::HUD_SUBMISSION_US[1].load(Ordering::Relaxed);
        let prep_delta = cur_prep.saturating_sub(self.prev_prep_us);
        let gpu_delta = cur_gpu.saturating_sub(self.prev_gpu_us);
        self.prev_prep_us = cur_prep;
        self.prev_gpu_us = cur_gpu;

        let cur_draws = crate::draw::drawn();
        let draws_delta = cur_draws.saturating_sub(self.prev_draws);
        self.prev_draws = cur_draws;

        let cur_fg = crate::external::framegen_presented_totals();
        let fg_interp = cur_fg.0.saturating_sub(self.prev_fg.0);
        let fg_real = cur_fg.1.saturating_sub(self.prev_fg.1);
        self.prev_fg = cur_fg;

        let cpu_100ns = process_cpu_time_100ns();
        let cpu_delta_100ns = cpu_100ns.saturating_sub(self.prev_cpu_100ns);
        let cpu_wall_100ns = (now - self.prev_cpu_wall).as_secs_f64() * 1e7;
        self.prev_cpu_100ns = cpu_100ns;
        self.prev_cpu_wall = now;
        let cpu_load_pct = if cpu_wall_100ns > 0.0 {
            ((cpu_delta_100ns as f64 / (cpu_wall_100ns * self.num_cpus)) * 100.0).clamp(0.0, 100.0)
                as f32
        } else {
            0.0
        };

        let recent_count = (self.history_ms.len()).min(16).max(1);
        let avg_ms = self
            .history_ms
            .iter()
            .rev()
            .take(recent_count)
            .copied()
            .sum::<f32>()
            / recent_count as f32;
        let fps = if avg_ms > 0.01 { 1000.0 / avg_ms } else { 0.0 };

        let mut p95_buf: Vec<f32> = self.history_ms.iter().rev().take(60).copied().collect();
        let frame_ms_p95 = percentile(&mut p95_buf, 0.95);

        let mut low_buf: Vec<f32> = self.history_ms.iter().copied().collect();
        low_buf.sort_by(|a, b| b.total_cmp(a));
        let worst_n = (low_buf.len() / 100).max(1);
        let low_1pct_fps = if low_buf.is_empty() {
            0.0
        } else {
            let worst_avg = low_buf[..worst_n].iter().copied().sum::<f32>() / worst_n as f32;
            if worst_avg > 0.01 {
                1000.0 / worst_avg
            } else {
                0.0
            }
        };

        let mut history_ms_x10 = [0u16; 60];
        let skip = self.history_ms.len().saturating_sub(60);
        let mut hlen = 0usize;
        for &ms in self.history_ms.iter().skip(skip) {
            if hlen < 60 {
                history_ms_x10[hlen] = (ms * 10.0).round().clamp(0.0, 65535.0) as u16;
                hlen += 1;
            }
        }

        let mult = if fg_real > 0 {
            (fg_interp + fg_real) as f32 / fg_real as f32
        } else {
            1.0
        };
        let presented_fps = if mult > 1.0 && fps > 0.0 {
            fps * mult
        } else if fg_interp > 0 && wall_s > 0.0 {
            (fg_interp + fg_real) as f32 / wall_s as f32
        } else {
            fps
        };

        let (vram_used_mb, vram_budget_mb) = crate::host::video_memory()
            .map(|[(used, budget), _]| (used as f32, budget as f32))
            .unwrap_or((0.0, 0.0));
        let ram_used_mb = (crate::host::process_memory().1 as f64 / 1e6) as f32;

        let stats = HudStats {
            visible: 1,
            fps,
            presented_fps,
            frame_ms: avg_ms,
            frame_ms_p95,
            low_1pct_fps,
            gpu_ms: (gpu_delta as f64 / 1000.0 / frames) as f32,
            cpu_prep_ms: (prep_delta as f64 / 1000.0 / frames) as f32,
            cpu_load_pct,
            vram_used_mb,
            vram_budget_mb,
            ram_used_mb,
            draws: (draws_delta as f64 / frames).round().clamp(0.0, u32::MAX as f64) as u32,
            framegen_mult_x100: (mult * 100.0).round().clamp(100.0, 999.0) as u32,
            render_scale_x100: self.render_scale_x100,
            flags: self.static_flags,
            history_len: hlen as u32,
            history_ms_x10,
        };
        crate::external::update_hud(swap_chain, &stats);
    }
}

fn percentile(vals: &mut [f32], q: f32) -> f32 {
    if vals.is_empty() {
        return 0.0;
    }
    vals.sort_by(|a, b| a.total_cmp(b));
    let idx = ((vals.len() - 1) as f32 * q).round() as usize;
    vals[idx.min(vals.len() - 1)]
}

fn process_cpu_time_100ns() -> u64 {
    let mut creation = FILETIME::default();
    let mut exit = FILETIME::default();
    let mut kernel = FILETIME::default();
    let mut user = FILETIME::default();
    // SAFETY: `GetCurrentProcess()` and valid stack `FILETIME` pointers.
    let ok = unsafe {
        GetProcessTimes(
            GetCurrentProcess(),
            &mut creation,
            &mut exit,
            &mut kernel,
            &mut user,
        )
    };
    if ok == 0 {
        return 0;
    }
    filetime_u64(kernel).saturating_add(filetime_u64(user))
}

fn filetime_u64(ft: FILETIME) -> u64 {
    (u64::from(ft.dwHighDateTime) << 32) | u64::from(ft.dwLowDateTime)
}

fn logical_cpu_count() -> f64 {
    let mut info = SYSTEM_INFO::default();
    // SAFETY: valid stack `SYSTEM_INFO`.
    unsafe { GetSystemInfo(&mut info) };
    f64::from(info.dwNumberOfProcessors.max(1))
}

fn read_static_flags() -> u32 {
    let mut flags = 0u32;
    if crate::switch::on("VICTORY_METALFX") {
        flags |= HUD_FLAG_METALFX;
    }
    if crate::external::framegen_enabled() {
        flags |= HUD_FLAG_FRAMEGEN;
    }
    if std::env::var("VICTORY_D3D12_ASYNC_PRESENT").map_or(true, |v| v != "0") {
        flags |= HUD_FLAG_ASYNC_PRESENT;
    }
    if std::env::var("VICTORY_ASYNC_COMPUTE").map_or(true, |v| v != "0") {
        flags |= HUD_FLAG_ASYNC_COMPUTE;
    }
    if std::env::var("VICTORY_D3D12_ENCODER_ORDER").is_ok_and(|v| v == "chain") {
        flags |= HUD_FLAG_CHAIN;
    }
    flags
}

fn read_render_scale_x100() -> u32 {
    std::env::var("VICTORY_RENDER_SCALE")
        .ok()
        .and_then(|v| v.trim().parse::<f32>().ok())
        .map(|s| (s * 100.0).round().clamp(10.0, 200.0) as u32)
        .unwrap_or(100)
}
