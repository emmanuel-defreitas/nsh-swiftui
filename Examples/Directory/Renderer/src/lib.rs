//! An NSHUI ABI adapter backed by NSH's GPUI renderer, for this macOS example.
use gpui::{AppContext, ApplicationHandle, QuitMode, WindowHandle, WindowOptions};
use nsh_platform_gpui::{AppOptions, AppView, AssetBase, Bundle};
use raw_window_handle::{HasWindowHandle, RawWindowHandle};
use serde_json::{Value, json};
use std::{
    cell::RefCell,
    ffi::{CStr, CString, c_char, c_void},
    path::PathBuf,
    ptr,
};

type Callback = extern "C" fn(u64, *const c_char, *const c_char);
thread_local! { static APP: RefCell<Option<ApplicationHandle>> = const { RefCell::new(None) }; }
struct Pane {
    window: WindowHandle<AppView>,
    view: *mut c_void,
    host: nsh_engine::HostChannel,
}
unsafe fn string(p: *const c_char) -> Option<String> {
    if p.is_null() {
        return None;
    }
    unsafe { CStr::from_ptr(p) }
        .to_str()
        .ok()
        .map(str::to_owned)
}
#[unsafe(no_mangle)]
extern "C" fn nsh_swift_abi() -> u32 {
    1
}
#[unsafe(no_mangle)]
unsafe extern "C" fn nsh_mount(
    source: *const c_char,
    caps: *const c_char,
    args: *const c_char,
    dir: *const c_char,
    app_id: *const c_char,
    id: u64,
    callback: Callback,
) -> *mut Pane {
    let create = || -> Option<Pane> {
        let code = unsafe { string(source)? };
        let caps = unsafe { string(caps)? };
        let directory = PathBuf::from(unsafe { string(dir)? });
        let app_id = unsafe { string(app_id)? };
        let host = nsh_engine::HostChannel::default();
        host.set_params(serde_json::from_str(&unsafe { string(args)? }).ok()?);
        let manifest: Value = serde_json::from_str(&caps).ok()?;
        let names = manifest.get("host").cloned().unwrap_or_else(|| json!([]));
        let policy = nsh_engine::Policy {
            declared: Some(nsh_engine::parse_capabilities(&caps).ok()?),
            granted: Some(nsh_engine::parse_capabilities(&json!({"host":names}).to_string()).ok()?),
            ..Default::default()
        };
        for name in names.as_array()? {
            let name = CString::new(name.as_str()?).ok()?;
            let event = name.clone();
            host.handle(name.to_str().ok()?, move |call| {
                if let Ok(data) = CString::new(call.data().to_string()) {
                    callback(id, event.as_ptr(), data.as_ptr());
                }
            });
        }
        let mut view = ptr::null_mut();
        let window = APP
            .with_borrow_mut(|app| {
                let app = app.get_or_insert_with(|| {
                    gpui_platform::application()
                        .with_quit_mode(QuitMode::Explicit)
                        .into_hosted()
                });
                app.update(|cx| {
                    cx.open_window(
                        WindowOptions {
                            show: false,
                            focus: false,
                            ..Default::default()
                        },
                        |window, cx| {
                            if let Ok(raw) = window.window_handle()
                                && let RawWindowHandle::AppKit(handle) = raw.as_raw()
                            {
                                view = handle.ns_view.as_ptr();
                            }
                            cx.new(|cx| {
                                let pane = AppView::new(
                                    AppOptions {
                                        inline_root: true,
                                        app_id,
                                        asset_base: Some(AssetBase::Directory(
                                            directory.join("assets"),
                                        )),
                                        host: host.clone(),
                                        ..Default::default()
                                    },
                                    window,
                                    cx,
                                );
                                pane.load(Bundle::source(code).with_policy(policy).into());
                                pane
                            })
                        },
                    )
                })
            })
            .ok()?;
        Some(Pane { window, view, host })
    };
    create().map_or(ptr::null_mut(), |pane| Box::into_raw(Box::new(pane)))
}
#[unsafe(no_mangle)]
unsafe extern "C" fn nsh_native_view(pane: *const Pane) -> *mut c_void {
    unsafe { (*pane).view }
}
#[unsafe(no_mangle)]
unsafe extern "C" fn nsh_send(
    pane: *const Pane,
    key: *const c_char,
    payload: *const c_char,
) -> bool {
    let Some(key) = (unsafe { string(key) }) else {
        return false;
    };
    let Some(value) = (unsafe { string(payload) }).and_then(|s| serde_json::from_str(&s).ok())
    else {
        return false;
    };
    unsafe { &*pane }.host.send(key, value).is_ok()
}
#[unsafe(no_mangle)]
unsafe extern "C" fn nsh_unmount(pane: *mut Pane) {
    let pane = unsafe { Box::from_raw(pane) };
    APP.with_borrow(|app| {
        if let Some(app) = app {
            app.update(|cx| {
                let _ = pane.window.update(cx, |view, window, _| {
                    view.stop();
                    window.remove_window();
                });
            });
        }
    });
}

// The demo checks this marker before identifying its renderer in the SwiftUI inspector.
#[unsafe(no_mangle)]
extern "C" fn nsh_fieldguide_gpui_renderer() {}
