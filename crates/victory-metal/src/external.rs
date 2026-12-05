//! Host work on Metal in the command lists of VIctory's own `d3d12.dll`
//! (`crates/victory-d3d12`, `VICTORY_HOST=metal`): the two private exports
//! through which a host library that needs Metal itself (MetalFX, for the
//! title's FidelityFX upscaler) reaches that D3D12's objects, as
//! `victory_gpu::external` hands out D3D12's.
//!
//! - [`TEXTURE`]: the Metal texture behind one of its `ID3D12Resource`s.
//! - [`RECORD`]: work recorded into one of its command lists, run where it
//!   was recorded when a queue executes the list: on a Metal command buffer
//!   of its own, with no encoder open, between the submission's (committed
//!   after, without waiting). The callback encodes and does not commit.
//!   The submission's encoders are ordered by one `MTLFence`, waited for at
//!   each encoder's start and updated at its end (resources reached through
//!   argument buffers are not tracked by Metal); the callback is given it
//!   and must do the same with every encoder it opens (a MetalFX scaler
//!   does both with the fence it is given), or what it reads may not be
//!   written yet and what comes after may read what it has not written.
//!   The DLL keeps the command buffer's GPU time under the work's label.
//!
//! - [`PRESENT_PACE`]: a swap chain's drawables shown no sooner than a given
//!   time after each other (frame generation's pacing).
//!
//! They return an `HRESULT`: `E_NOINTERFACE` for an object of another
//! D3D12, `E_INVALIDARG` for a buffer.

use std::ffi::{CStr, c_void};

use crate::Handle;

/// `HRESULT VictoryMetalTexture(ID3D12Resource *, VictoryMetalTexture *)`.
pub const TEXTURE: &CStr = c"VictoryMetalTexture";
/// `HRESULT VictoryMetalRecord(ID3D12GraphicsCommandList *, const VictoryMetalWork *)`.
pub const RECORD: &CStr = c"VictoryMetalRecord";

/// `HRESULT VictoryPresentPace(IDXGISwapChain *, double seconds)`: from the
/// next present on, each drawable is shown synced to the display and no
/// sooner than `seconds` after the one before it; 0 turns that off.
pub const PRESENT_PACE: &CStr = c"VictoryPresentPace";

/// `HRESULT VictoryPresentHud(IDXGISwapChain *, const HudStats *)`:
/// updates the in-game F1 debug overlay state for `swapchain`.
pub const PRESENT_HUD: &CStr = c"VictoryPresentHud";

pub const HUD_FLAG_METALFX: u32 = 1 << 0;
pub const HUD_FLAG_FRAMEGEN: u32 = 1 << 1;
pub const HUD_FLAG_ASYNC_PRESENT: u32 = 1 << 2;
pub const HUD_FLAG_ASYNC_COMPUTE: u32 = 1 << 3;
pub const HUD_FLAG_CHAIN: u32 = 1 << 4;

#[repr(C)]
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct HudStats {
    pub visible: u32,
    pub fps: f32,
    pub presented_fps: f32,
    pub frame_ms: f32,
    pub frame_ms_p95: f32,
    pub low_1pct_fps: f32,
    pub gpu_ms: f32,
    pub cpu_prep_ms: f32,
    pub cpu_load_pct: f32,
    pub vram_used_mb: f32,
    pub vram_budget_mb: f32,
    pub ram_used_mb: f32,
    pub draws: u32,
    pub framegen_mult_x100: u32,
    pub render_scale_x100: u32,
    pub flags: u32,
    pub history_len: u32,
    pub history_ms_x10: [u16; 60],
}

impl Default for HudStats {
    fn default() -> Self {
        Self {
            visible: 0,
            fps: 0.0,
            presented_fps: 0.0,
            frame_ms: 0.0,
            frame_ms_p95: 0.0,
            low_1pct_fps: 0.0,
            gpu_ms: 0.0,
            cpu_prep_ms: 0.0,
            cpu_load_pct: 0.0,
            vram_used_mb: 0.0,
            vram_budget_mb: 0.0,
            ram_used_mb: 0.0,
            draws: 0,
            framegen_mult_x100: 100,
            render_scale_x100: 100,
            flags: 0,
            history_len: 0,
            history_ms_x10: [0; 60],
        }
    }
}

/// A resource's Metal texture, valid while the resource lives (not
/// retained for the caller), on `device`.
#[repr(C)]
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct Texture {
    pub device: Handle,
    pub texture: Handle,
    /// `WMTPixelFormat` (`MTLPixelFormat`'s values).
    pub pixel_format: u32,
    pub width: u32,
    pub height: u32,
    /// `WMTTextureUsage` bits ([`crate::texture_usage`]).
    pub usage: u32,
}

/// Work for [`RECORD`]. The list owns it from the call on: it calls `run`
/// each time a queue executes the list (`ctx`, the Metal command buffer,
/// the fence that orders the submission's encoders, 0 where there is none
/// and each piece of work is waited for), and `release` once, when the list
/// is reset or released (or at once if the call fails). `label` (UTF-8,
/// NUL-terminated, or null) names the work in the DLL's log of its GPU
/// time; it is copied during the call.
#[repr(C)]
#[derive(Debug, Clone, Copy)]
pub struct Work {
    pub run: unsafe extern "system" fn(ctx: *mut c_void, command_buffer: Handle, fence: Handle),
    pub release: unsafe extern "system" fn(ctx: *mut c_void),
    pub ctx: *mut c_void,
    pub label: *const std::ffi::c_char,
}

pub type TextureFn = unsafe extern "system" fn(resource: *mut c_void, out: *mut Texture) -> i32;
pub type RecordFn = unsafe extern "system" fn(list: *mut c_void, work: *const Work) -> i32;
pub type PresentPaceFn = unsafe extern "system" fn(swapchain: *mut c_void, seconds: f64) -> i32;
pub type PresentHudFn = unsafe extern "system" fn(swapchain: *mut c_void, stats: *const HudStats) -> i32;

const _: () = {
    assert!(size_of::<Texture>() == 32);
    assert!(size_of::<Work>() == 32);
    assert!(size_of::<HudStats>() == 188);
};
