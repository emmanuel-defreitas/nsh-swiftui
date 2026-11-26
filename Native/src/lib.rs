use nsh_platform_macos::{
    AppOptions, AppView, AssetBase, Bundle,
    objc2::{MainThreadMarker, rc::Retained},
};
use serde_json::{Value, json};
use std::{
    ffi::{CStr, CString, c_char, c_void},
    path::PathBuf,
    rc::Rc,
};

type Callback = extern "C" fn(u64, *const c_char, *const c_char);

// Pointers come from the Swift bridge and are valid only for this invocation.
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
unsafe extern "C" fn nsh_mount(
    source: *const c_char,
    capabilities: *const c_char,
    arguments: *const c_char,
    directory: *const c_char,
    app_id: *const c_char,
    instance: u64,
    callback: Callback,
) -> *const AppView {
    let create = || -> Option<Rc<AppView>> {
        let mtm = MainThreadMarker::new()?;
        let source = unsafe { string(source)? };
        let caps = unsafe { string(capabilities)? };
        let declared = nsh_engine::parse_capabilities(&caps).ok()?;
        let names: Value = serde_json::from_str(&caps).ok()?;
        let params: serde_json::Map<String, Value> =
            serde_json::from_str(&unsafe { string(arguments)? }).ok()?;
        let directory = PathBuf::from(unsafe { string(directory)? });
        let host_names = names.get("host").cloned().unwrap_or_else(|| json!([]));
        // This embedding product exposes named host messages as its only capability.
        let granted =
            nsh_engine::parse_capabilities(&json!({"host":host_names}).to_string()).ok()?;
        static REGISTER: std::sync::Once = std::sync::Once::new();
        REGISTER.call_once(|| nsh_platform_macos::set_ui_sets(vec![nsh_base::registry()]));
        let app = AppView::new(
            mtm,
            AppOptions {
                asset_base: Some(AssetBase::Directory(directory.join("assets"))),
                chunks: Some(directory),
                app_id: unsafe { string(app_id)? },
                ..Default::default()
            },
        );
        app.host().set_params(params);
        for name in host_names.as_array()? {
            let name = CString::new(name.as_str()?).ok()?;
            let event = name.clone();
            app.host().handle(name.to_str().ok()?, move |call| {
                if let Ok(payload) = CString::new(call.data().to_string()) {
                    callback(instance, event.as_ptr(), payload.as_ptr());
                }
            });
        }
        app.load(
            Bundle::source(source)
                .with_policy(nsh_engine::Policy {
                    declared: Some(declared),
                    granted: Some(granted),
                    ..Default::default()
                })
                .into(),
        );
        Some(app)
    };
    create().map_or(std::ptr::null(), Rc::into_raw)
}

#[unsafe(no_mangle)]
unsafe extern "C" fn nsh_native_view(instance: *const AppView) -> *mut c_void {
    Retained::as_ptr(&unsafe { &*instance }.view())
        .cast_mut()
        .cast()
}
#[unsafe(no_mangle)]
unsafe extern "C" fn nsh_send(
    instance: *const AppView,
    command: *const c_char,
    payload: *const c_char,
) -> bool {
    let Some(name) = (unsafe { string(command) }) else {
        return false;
    };
    let Some(payload) = (unsafe { string(payload) }).and_then(|s| serde_json::from_str(&s).ok())
    else {
        return false;
    };
    unsafe { &*instance }.host().send(name, payload).is_ok()
}
#[unsafe(no_mangle)]
unsafe extern "C" fn nsh_unmount(instance: *const AppView) {
    unsafe { Rc::from_raw(instance) }.stop();
}

#[unsafe(no_mangle)]
extern "C" fn nsh_swift_abi() -> u32 {
    1
}
